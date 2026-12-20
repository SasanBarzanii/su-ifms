-- Professional qualifications and training records within Human Resources.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','view_professional_records','View employee qualifications and training history'),
 ('hr','manage_professional_records','Record employee qualifications and training history')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.hr_professional_records(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 record_type text NOT NULL CHECK(record_type IN ('qualification','training')),
 record_category text NOT NULL CHECK(length(btrim(record_category)) BETWEEN 1 AND 100),
 title text NOT NULL CHECK(length(btrim(title)) BETWEEN 1 AND 200),
 institution_or_provider text CHECK(institution_or_provider IS NULL OR length(institution_or_provider)<=200),
 field_of_study text CHECK(field_of_study IS NULL OR length(field_of_study)<=200),
 completed_on date NOT NULL,
 valid_until date CHECK(valid_until IS NULL OR valid_until>=completed_on),
 hours numeric(8,2) CHECK(hours IS NULL OR hours>0),
 result_or_grade text CHECK(result_or_grade IS NULL OR length(result_or_grade)<=100),
 document_reference text CHECK(document_reference IS NULL OR length(btrim(document_reference)) BETWEEN 1 AND 500),
 notes text CHECK(notes IS NULL OR length(notes)<=3000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX hr_professional_employee_history_idx ON public.hr_professional_records(employee_id,completed_on DESC);
CREATE INDEX hr_professional_type_idx ON public.hr_professional_records(record_type,record_category,completed_on DESC);

ALTER TABLE public.hr_professional_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_professional_records FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_professional_records FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.hr_professional_records TO authenticated;
CREATE POLICY hr_professional_select ON public.hr_professional_records FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND public.has_permission('hr','view_professional_records'));
CREATE POLICY hr_professional_insert ON public.hr_professional_records FOR INSERT TO authenticated
 WITH CHECK(public.has_permission('hr','manage_professional_records') AND created_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_hr_professional_record()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE g text;
BEGIN
 g:=CASE WHEN NEW.record_type='qualification' THEN 'qualification_types' ELSE 'training_types' END;
 IF NOT private.hr_option_allowed(g,NEW.record_category,NEW.completed_on) THEN
  RAISE EXCEPTION 'Professional record category must match approved HR policy effective on completion date.';
 END IF;
 IF NEW.valid_until IS NOT NULL AND NEW.valid_until<NEW.completed_on THEN
  RAISE EXCEPTION 'Validity date cannot precede completion date.';
 END IF;
 IF NEW.hours IS NOT NULL AND NEW.hours<=0 THEN
  RAISE EXCEPTION 'Training hours must be positive.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_professional_record() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_professional_record() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_professional_validate BEFORE INSERT ON public.hr_professional_records
 FOR EACH ROW EXECUTE FUNCTION private.validate_hr_professional_record();

CREATE OR REPLACE FUNCTION private.prevent_hr_professional_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Professional record history is append-only; add a corrected record to preserve history.'; END $$;
ALTER FUNCTION private.prevent_hr_professional_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_hr_professional_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_professional_append_only BEFORE UPDATE OR DELETE ON public.hr_professional_records
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_professional_mutation();
CREATE TRIGGER hr_professional_audit AFTER INSERT ON public.hr_professional_records
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

-- Extend the existing HR options validator while keeping legacy approved snapshots valid.
CREATE OR REPLACE FUNCTION private.validate_hr_policy_setting()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v jsonb; k text; item jsonb;
BEGIN
 IF NEW.setting_key<>'hr.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v)<>'object' THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 FOREACH k IN ARRAY ARRAY['employment_types','employment_statuses','job_titles','contract_types','contract_statuses','organisational_unit_types','assignment_types','assignment_reasons','qualification_types','training_types'] LOOP
  IF k IN ('organisational_unit_types','assignment_types','assignment_reasons','qualification_types','training_types') AND NOT (v ? k) THEN CONTINUE; END IF;
  IF jsonb_typeof(v->k) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'HR policy requires an array for %.',k; END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(v->k) LOOP
   IF jsonb_typeof(item)<>'object' OR NULLIF(btrim(item->>'value'),'') IS NULL OR length(item->>'value')>100 THEN
    RAISE EXCEPTION 'Each option in % requires a nonblank value of at most 100 characters.',k;
   END IF;
  END LOOP;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_policy_setting() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_policy_setting() FROM PUBLIC,anon,authenticated,service_role;
