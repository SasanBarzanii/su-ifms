-- Human Resources foundation. Attendance & Scheduling and Payroll remain separate.
-- All institutional rules/options are blank until configured and approved.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','view','View employee and employment records'),
 ('hr','create','Create employee records'),
 ('hr','edit','Edit employee records'),
 ('hr','manage_employment','Manage employment contracts'),
 ('hr','archive','Archive employee records'),
 ('hr','view_sensitive','View restricted HR document references'),
 ('hr','manage_sensitive','Manage restricted HR document references'),
 ('hr','view_audit','View HR audit history')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.hr_employees(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_number text NOT NULL UNIQUE CHECK(length(btrim(employee_number)) BETWEEN 1 AND 50),
 full_name text NOT NULL CHECK(length(btrim(full_name)) BETWEEN 1 AND 200),
 full_name_ku text CHECK(full_name_ku IS NULL OR length(full_name_ku)<=200),
 full_name_ar text CHECK(full_name_ar IS NULL OR length(full_name_ar)<=200),
 work_email text CHECK(work_email IS NULL OR length(work_email)<=254),
 work_phone text CHECK(work_phone IS NULL OR length(work_phone)<=50),
 job_title text CHECK(job_title IS NULL OR length(job_title)<=200),
 employment_type text NOT NULL,
 employment_status text NOT NULL,
 appointment_date date NOT NULL,
 separation_date date CHECK(separation_date IS NULL OR separation_date>=appointment_date),
 source_reference text CHECK(source_reference IS NULL OR length(source_reference)<=200),
 notes text CHECK(notes IS NULL OR length(notes)<=4000),
 archived_at timestamptz, archived_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 updated_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX hr_employees_name_idx ON public.hr_employees(lower(full_name));
CREATE INDEX hr_employees_status_idx ON public.hr_employees(employment_status,archived_at);

CREATE TABLE public.hr_employment_contracts(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 contract_type text NOT NULL,contract_reference text NOT NULL CHECK(length(btrim(contract_reference)) BETWEEN 1 AND 200),
 start_date date NOT NULL,end_date date CHECK(end_date IS NULL OR end_date>=start_date),
 contract_status text NOT NULL,
 supporting_document_reference text CHECK(supporting_document_reference IS NULL OR length(btrim(supporting_document_reference)) BETWEEN 1 AND 500),
 notes text CHECK(notes IS NULL OR length(notes)<=4000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX hr_contracts_employee_idx ON public.hr_employment_contracts(employee_id,start_date DESC);

ALTER TABLE public.hr_employees ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_employees FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_employment_contracts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_employment_contracts FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_employees,public.hr_employment_contracts FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT,UPDATE ON public.hr_employees TO authenticated;
GRANT SELECT,INSERT ON public.hr_employment_contracts TO authenticated;
CREATE POLICY hr_employees_select ON public.hr_employees FOR SELECT TO authenticated USING(public.has_permission('hr','view'));
CREATE POLICY hr_employees_insert ON public.hr_employees FOR INSERT TO authenticated WITH CHECK(public.has_permission('hr','create') AND created_by=auth.uid() AND updated_by=auth.uid());
CREATE POLICY hr_employees_update ON public.hr_employees FOR UPDATE TO authenticated USING(public.has_permission('hr','edit') AND archived_at IS NULL) WITH CHECK(public.has_permission('hr','edit') AND archived_at IS NULL AND updated_by=auth.uid());
CREATE POLICY hr_contracts_select ON public.hr_employment_contracts FOR SELECT TO authenticated USING(public.has_permission('hr','view'));
CREATE POLICY hr_contracts_insert ON public.hr_employment_contracts FOR INSERT TO authenticated WITH CHECK(public.has_permission('hr','manage_employment') AND created_by=auth.uid());

CREATE OR REPLACE FUNCTION private.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$
 SELECT COALESCE((SELECT s.value_text::jsonb FROM public.institutional_policy_settings s
 WHERE s.setting_key='hr.options' AND s.status IN('active','superseded') AND s.value_type='json'
 AND s.effective_from<=p_on_date AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1),'{}'::jsonb)
$$;
ALTER FUNCTION private.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT(
 public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit') OR public.has_permission('hr','manage_employment')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;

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
CREATE TRIGGER institutional_policy_validate_hr_options BEFORE INSERT OR UPDATE OF status,value_text,value_type
 ON public.institutional_policy_settings FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_policy_setting();

CREATE OR REPLACE FUNCTION private.hr_option_allowed(p_group text,p_value text,p_date date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$
 SELECT p_value IS NOT NULL AND EXISTS(SELECT 1 FROM jsonb_array_elements(
 CASE WHEN jsonb_typeof(private.hr_policy_options(p_date)->p_group)='array' THEN private.hr_policy_options(p_date)->p_group ELSE '[]'::jsonb END
 ) x WHERE x->>'value'=p_value)
$$;
ALTER FUNCTION private.hr_option_allowed(text,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.hr_option_allowed(text,text,date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_hr_employee_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF NOT private.hr_option_allowed('employment_types',NEW.employment_type,NEW.appointment_date)
 OR NOT private.hr_option_allowed('employment_statuses',NEW.employment_status,NEW.appointment_date) THEN
 RAISE EXCEPTION 'Employment type and status must match approved HR policy effective on the appointment date.';
 END IF;
 IF TG_OP='UPDATE' AND NEW.archived_at IS DISTINCT FROM OLD.archived_at AND NEW.archived_at IS NOT NULL
 AND NOT public.has_permission('hr','archive') THEN RAISE EXCEPTION 'HR archive permission is required.' USING ERRCODE='42501'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_employee_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_employee_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_employee_policy_validate BEFORE INSERT OR UPDATE OF employment_type,employment_status,appointment_date,archived_at
 ON public.hr_employees FOR EACH ROW EXECUTE FUNCTION private.validate_hr_employee_policy();

CREATE OR REPLACE FUNCTION private.validate_hr_contract_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF NOT private.hr_option_allowed('contract_types',NEW.contract_type,NEW.start_date)
 OR NOT private.hr_option_allowed('contract_statuses',NEW.contract_status,NEW.start_date) THEN
 RAISE EXCEPTION 'Contract type and status must match approved HR policy effective on the contract start date.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_contract_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_contract_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_contract_policy_validate BEFORE INSERT ON public.hr_employment_contracts
 FOR EACH ROW EXECUTE FUNCTION private.validate_hr_contract_policy();

CREATE OR REPLACE FUNCTION private.audit_hr_record()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE rid uuid;
BEGIN
 rid:=CASE WHEN TG_OP='DELETE' THEN OLD.id ELSE NEW.id END;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description)
 VALUES(auth.uid(),TG_OP,'hr',TG_TABLE_NAME,rid,TG_OP||' operation on '||TG_TABLE_NAME);
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.audit_hr_record() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.audit_hr_record() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_employees_audit AFTER INSERT OR UPDATE ON public.hr_employees FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_contracts_audit AFTER INSERT ON public.hr_employment_contracts FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

CREATE OR REPLACE FUNCTION private.prevent_hr_contract_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'HR contracts are append-only; create a new record to preserve history.'; END $$;
ALTER FUNCTION private.prevent_hr_contract_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_hr_contract_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_contracts_append_only BEFORE UPDATE OR DELETE ON public.hr_employment_contracts
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_contract_mutation();
