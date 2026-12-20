-- Configurable organisational units and immutable employee assignment events.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','manage_org_structure','Create and maintain organisational units'),
 ('hr','manage_assignments','Record employee assignments, transfers and promotions')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.hr_organisational_units(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 unit_code text NOT NULL UNIQUE CHECK(length(btrim(unit_code)) BETWEEN 1 AND 50),
 unit_type text NOT NULL CHECK(length(btrim(unit_type)) BETWEEN 1 AND 100),
 name text NOT NULL CHECK(length(btrim(name)) BETWEEN 1 AND 200),
 name_ku text CHECK(name_ku IS NULL OR length(name_ku)<=200),
 name_ar text CHECK(name_ar IS NULL OR length(name_ar)<=200),
 parent_unit_id uuid REFERENCES public.hr_organisational_units(id) ON DELETE RESTRICT,
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 is_active boolean NOT NULL DEFAULT true,
 notes text CHECK(notes IS NULL OR length(notes)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 updated_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now(),
 CHECK(parent_unit_id IS NULL OR parent_unit_id<>id)
);
CREATE INDEX hr_org_units_parent_idx ON public.hr_organisational_units(parent_unit_id);
CREATE TABLE public.hr_employee_assignments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 organisational_unit_id uuid NOT NULL REFERENCES public.hr_organisational_units(id) ON DELETE RESTRICT,
 assignment_type text NOT NULL CHECK(length(btrim(assignment_type)) BETWEEN 1 AND 100),
 assignment_reason text CHECK(assignment_reason IS NULL OR length(assignment_reason)<=200),
 position_title text CHECK(position_title IS NULL OR length(position_title)<=200),
 effective_from date NOT NULL,
 source_reference text CHECK(source_reference IS NULL OR length(source_reference)<=200),
 notes text CHECK(notes IS NULL OR length(notes)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(employee_id,effective_from)
);
CREATE INDEX hr_employee_assignments_history_idx ON public.hr_employee_assignments(employee_id,effective_from DESC);
CREATE INDEX hr_employee_assignments_unit_idx ON public.hr_employee_assignments(organisational_unit_id,effective_from DESC);

ALTER TABLE public.hr_organisational_units ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_organisational_units FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_employee_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_employee_assignments FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_organisational_units,public.hr_employee_assignments FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT,UPDATE ON public.hr_organisational_units TO authenticated;
GRANT SELECT,INSERT ON public.hr_employee_assignments TO authenticated;
CREATE POLICY hr_org_units_select ON public.hr_organisational_units FOR SELECT TO authenticated USING(public.has_permission('hr','view'));
CREATE POLICY hr_org_units_insert ON public.hr_organisational_units FOR INSERT TO authenticated WITH CHECK(public.has_permission('hr','manage_org_structure') AND created_by=auth.uid() AND updated_by=auth.uid());
CREATE POLICY hr_org_units_update ON public.hr_organisational_units FOR UPDATE TO authenticated USING(public.has_permission('hr','manage_org_structure')) WITH CHECK(public.has_permission('hr','manage_org_structure') AND updated_by=auth.uid());
CREATE POLICY hr_assignments_select ON public.hr_employee_assignments FOR SELECT TO authenticated USING(public.has_permission('hr','view'));
CREATE POLICY hr_assignments_insert ON public.hr_employee_assignments FOR INSERT TO authenticated WITH CHECK(public.has_permission('hr','manage_assignments') AND created_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_hr_organisational_unit()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE p public.hr_organisational_units%ROWTYPE;
BEGIN
 IF NOT private.hr_option_allowed('organisational_unit_types',NEW.unit_type,NEW.effective_from) THEN
  RAISE EXCEPTION 'Organisational unit type must match approved HR policy effective on the unit start date.';
 END IF;
 IF NEW.parent_unit_id IS NOT NULL THEN
  SELECT * INTO p FROM public.hr_organisational_units WHERE id=NEW.parent_unit_id;
  IF NOT FOUND OR NOT p.is_active OR p.effective_from>NEW.effective_from OR (p.effective_to IS NOT NULL AND p.effective_to<NEW.effective_from) THEN
   RAISE EXCEPTION 'Parent unit must be active on the child unit effective date.';
  END IF;
  IF TG_OP='UPDATE' AND NEW.parent_unit_id IS DISTINCT FROM OLD.parent_unit_id AND EXISTS(
   WITH RECURSIVE descendants(id) AS (
    SELECT id FROM public.hr_organisational_units WHERE parent_unit_id=NEW.id
    UNION ALL SELECT u.id FROM public.hr_organisational_units u JOIN descendants d ON u.parent_unit_id=d.id
   ) SELECT 1 FROM descendants WHERE id=NEW.parent_unit_id
  ) THEN RAISE EXCEPTION 'Organisational unit hierarchy cannot contain a cycle.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_organisational_unit() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_organisational_unit() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_org_unit_validate BEFORE INSERT OR UPDATE ON public.hr_organisational_units FOR EACH ROW EXECUTE FUNCTION private.validate_hr_organisational_unit();

CREATE OR REPLACE FUNCTION private.validate_hr_employee_assignment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE archived timestamptz; u public.hr_organisational_units%ROWTYPE;
BEGIN
 SELECT archived_at INTO archived FROM public.hr_employees WHERE id=NEW.employee_id;
 IF NOT FOUND OR archived IS NOT NULL THEN RAISE EXCEPTION 'Assignments require an active employee.'; END IF;
 SELECT * INTO u FROM public.hr_organisational_units WHERE id=NEW.organisational_unit_id;
 IF NOT FOUND OR NOT u.is_active OR u.effective_from>NEW.effective_from OR (u.effective_to IS NOT NULL AND u.effective_to<NEW.effective_from) THEN
  RAISE EXCEPTION 'Organisational unit must be active on the assignment effective date.';
 END IF;
 IF NOT private.hr_option_allowed('assignment_types',NEW.assignment_type,NEW.effective_from) THEN
  RAISE EXCEPTION 'Assignment type must match approved HR policy effective on the assignment date.';
 END IF;
 IF NEW.assignment_reason IS NOT NULL AND NOT private.hr_option_allowed('assignment_reasons',NEW.assignment_reason,NEW.effective_from) THEN
  RAISE EXCEPTION 'Assignment reason must match approved HR policy effective on the assignment date.';
 END IF;
 IF NEW.position_title IS NOT NULL AND NOT private.hr_option_allowed('job_titles',NEW.position_title,NEW.effective_from) THEN
  RAISE EXCEPTION 'Position title must match approved HR policy effective on the assignment date.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_employee_assignment() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_employee_assignment() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_assignment_validate BEFORE INSERT ON public.hr_employee_assignments FOR EACH ROW EXECUTE FUNCTION private.validate_hr_employee_assignment();

CREATE OR REPLACE FUNCTION private.prevent_hr_assignment_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Employee assignment history is immutable; record a new effective-dated event.'; END $$;
ALTER FUNCTION private.prevent_hr_assignment_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_hr_assignment_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_assignment_append_only BEFORE UPDATE OR DELETE ON public.hr_employee_assignments FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_assignment_mutation();

CREATE TRIGGER hr_org_units_audit AFTER INSERT OR UPDATE ON public.hr_organisational_units FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_assignments_audit AFTER INSERT ON public.hr_employee_assignments FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();


-- Validate the newly introduced optional HR option groups when present.
CREATE OR REPLACE FUNCTION private.validate_hr_policy_setting()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v jsonb; k text; item jsonb;
BEGIN
 IF NEW.setting_key<>'hr.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v)<>'object' THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 FOREACH k IN ARRAY ARRAY['employment_types','employment_statuses','job_titles','contract_types','contract_statuses'] LOOP
  IF jsonb_typeof(v->k) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'HR policy requires an array for %.',k; END IF;
 END LOOP;
 FOREACH k IN ARRAY ARRAY['organisational_unit_types','assignment_types','assignment_reasons'] LOOP
  IF v ? k THEN
   IF jsonb_typeof(v->k) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'HR policy requires an array for %.',k; END IF;
   FOR item IN SELECT value FROM jsonb_array_elements(v->k) LOOP
    IF jsonb_typeof(item)<>'object' OR NULLIF(btrim(item->>'value'),'') IS NULL OR length(item->>'value')>100 THEN
     RAISE EXCEPTION 'Each option in % requires a nonblank value of at most 100 characters.',k;
    END IF;
   END LOOP;
  END IF;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_policy_setting() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_policy_setting() FROM PUBLIC,anon,authenticated,service_role;
