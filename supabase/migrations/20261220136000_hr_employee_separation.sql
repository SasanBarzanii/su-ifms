-- HR employee separation workflow. No separation policy values or clearance rules are seeded.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','view_separations','View employee separation requests and decisions'),
 ('hr','manage_separations','Create employee separation requests'),
 ('hr','approve_separations','Approve or reject employee separation requests')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.hr_employee_separations(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 separation_type text NOT NULL CHECK(length(btrim(separation_type)) BETWEEN 1 AND 100),
 separation_reason text NOT NULL CHECK(length(btrim(separation_reason)) BETWEEN 1 AND 100),
 notice_date date,
 proposed_separation_date date NOT NULL,
 resulting_employment_status text NOT NULL CHECK(length(btrim(resulting_employment_status)) BETWEEN 1 AND 100),
 notes text CHECK(notes IS NULL OR length(notes)<=3000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(notice_date IS NULL OR notice_date<=proposed_separation_date)
);
CREATE INDEX hr_employee_separations_employee_idx ON public.hr_employee_separations(employee_id,created_at DESC);
CREATE TABLE public.hr_employee_separation_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 separation_id uuid NOT NULL UNIQUE REFERENCES public.hr_employee_separations(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.hr_employee_separations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_employee_separations FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_employee_separation_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_employee_separation_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_employee_separations,public.hr_employee_separation_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.hr_employee_separations,public.hr_employee_separation_decisions TO authenticated;
CREATE POLICY hr_employee_separations_select ON public.hr_employee_separations FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND public.has_permission('hr','view_separations'));
CREATE POLICY hr_employee_separations_insert ON public.hr_employee_separations FOR INSERT TO authenticated
 WITH CHECK(public.has_permission('hr','manage_separations') AND created_by=auth.uid());
CREATE POLICY hr_employee_separation_decisions_select ON public.hr_employee_separation_decisions FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND public.has_permission('hr','view_separations'));
CREATE POLICY hr_employee_separation_decisions_insert ON public.hr_employee_separation_decisions FOR INSERT TO authenticated
 WITH CHECK(public.has_permission('hr','approve_separations') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_hr_separation_policy_options()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v jsonb; k text; item jsonb;
BEGIN
 IF NEW.setting_key<>'hr.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 v:=NEW.value_text::jsonb;
 FOREACH k IN ARRAY ARRAY['separation_types','separation_reasons'] LOOP
  IF NOT (v ? k) THEN CONTINUE; END IF;
  IF jsonb_typeof(v->k) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'HR policy requires an array for %.',k; END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(v->k) LOOP
   IF jsonb_typeof(item)<>'object' OR NULLIF(btrim(item->>'value'),'') IS NULL OR length(item->>'value')>100 THEN
    RAISE EXCEPTION 'Each option in % requires a nonblank value of at most 100 characters.',k;
   END IF;
  END LOOP;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_separation_policy_options() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_separation_policy_options() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_separation_options
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_separation_policy_options();

CREATE OR REPLACE FUNCTION private.validate_hr_employee_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF TG_OP='UPDATE' AND NEW.separation_date IS DISTINCT FROM OLD.separation_date
  AND current_setting('app.hr_separation_approval',true) IS DISTINCT FROM 'on' THEN
  RAISE EXCEPTION 'Employee separation dates may only be changed by an approved separation decision.' USING ERRCODE='42501';
 END IF;
 IF NOT private.hr_option_allowed('employment_types',NEW.employment_type,NEW.appointment_date)
  OR NOT private.hr_option_allowed('employment_statuses',NEW.employment_status,COALESCE(NEW.separation_date,NEW.appointment_date)) THEN
  RAISE EXCEPTION 'Employment type must match policy at appointment and employment status must match policy at its effective employment date.';
 END IF;
 IF TG_OP='UPDATE' AND NEW.archived_at IS DISTINCT FROM OLD.archived_at AND NEW.archived_at IS NOT NULL
  AND NOT public.has_permission('hr','archive') THEN RAISE EXCEPTION 'HR archive permission is required.' USING ERRCODE='42501'; END IF;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.validate_hr_employee_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_employee_policy() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_hr_employee_separation()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE emp public.hr_employees%ROWTYPE;
BEGIN
 SELECT * INTO emp FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR emp.separation_date IS NOT NULL THEN
  RAISE EXCEPTION 'Separation requests require an active employee who has not already separated.';
 END IF;
 IF NEW.proposed_separation_date<emp.appointment_date
  OR (NEW.notice_date IS NOT NULL AND NEW.notice_date<emp.appointment_date) THEN
  RAISE EXCEPTION 'Separation dates cannot precede the employee appointment date.';
 END IF;
 IF NOT private.hr_option_allowed('separation_types',NEW.separation_type,NEW.proposed_separation_date)
  OR NOT private.hr_option_allowed('separation_reasons',NEW.separation_reason,NEW.proposed_separation_date)
  OR NOT private.hr_option_allowed('employment_statuses',NEW.resulting_employment_status,NEW.proposed_separation_date) THEN
  RAISE EXCEPTION 'Separation type, reason and resulting employment status must match approved HR policy effective on the separation date.';
 END IF;
 IF EXISTS(
  SELECT 1 FROM public.hr_employee_separations s
  WHERE s.employee_id=NEW.employee_id
   AND NOT EXISTS(SELECT 1 FROM public.hr_employee_separation_decisions d WHERE d.separation_id=s.id AND d.decision='rejected')
 ) THEN RAISE EXCEPTION 'This employee already has a pending or approved separation request.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_employee_separation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_employee_separation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_employee_separation_validate BEFORE INSERT ON public.hr_employee_separations
 FOR EACH ROW EXECUTE FUNCTION private.validate_hr_employee_separation();

CREATE OR REPLACE FUNCTION private.validate_hr_employee_separation_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE req public.hr_employee_separations%ROWTYPE; emp public.hr_employees%ROWTYPE;
BEGIN
 SELECT * INTO req FROM public.hr_employee_separations WHERE id=NEW.separation_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Separation request not found.'; END IF;
 IF EXISTS(SELECT 1 FROM public.hr_employee_separation_decisions d WHERE d.separation_id=NEW.separation_id) THEN
  RAISE EXCEPTION 'This separation request already has a final decision.';
 END IF;
 IF req.created_by=NEW.decided_by THEN
  RAISE EXCEPTION 'The separation request creator cannot approve or reject their own request.' USING ERRCODE='42501';
 END IF;
 IF NOT public.has_permission('hr','approve_separations') THEN
  RAISE EXCEPTION 'Separation approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO emp FROM public.hr_employees WHERE id=req.employee_id FOR UPDATE;
 IF NOT FOUND OR emp.archived_at IS NOT NULL OR emp.separation_date IS NOT NULL THEN
  RAISE EXCEPTION 'The employee is no longer eligible for separation approval.';
 END IF;
 IF NOT private.hr_option_allowed('employment_statuses',req.resulting_employment_status,req.proposed_separation_date) THEN
  RAISE EXCEPTION 'The resulting employment status is not valid under the policy effective on the separation date.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_employee_separation_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_employee_separation_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_employee_separation_decision_validate BEFORE INSERT ON public.hr_employee_separation_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_hr_employee_separation_decision();

CREATE OR REPLACE FUNCTION private.apply_hr_employee_separation()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE req public.hr_employee_separations%ROWTYPE;
BEGIN
 IF NEW.decision<>'approved' THEN RETURN NEW; END IF;
 SELECT * INTO req FROM public.hr_employee_separations WHERE id=NEW.separation_id;
 PERFORM set_config('app.hr_separation_approval','on',true);
 UPDATE public.hr_employees
 SET separation_date=req.proposed_separation_date,employment_status=req.resulting_employment_status,updated_by=NEW.decided_by,updated_at=now()
 WHERE id=req.employee_id AND archived_at IS NULL AND separation_date IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Employee separation could not be applied because the employee record changed.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.apply_hr_employee_separation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.apply_hr_employee_separation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_employee_separation_apply AFTER INSERT ON public.hr_employee_separation_decisions
 FOR EACH ROW EXECUTE FUNCTION private.apply_hr_employee_separation();

CREATE OR REPLACE FUNCTION private.prevent_hr_employee_separation_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Employee separation request and decision history is append-only.'; END $$;
ALTER FUNCTION private.prevent_hr_employee_separation_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_hr_employee_separation_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_employee_separation_append_only BEFORE UPDATE OR DELETE ON public.hr_employee_separations
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_employee_separation_mutation();
CREATE TRIGGER hr_employee_separation_decision_append_only BEFORE UPDATE OR DELETE ON public.hr_employee_separation_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_employee_separation_mutation();
CREATE TRIGGER hr_employee_separation_audit AFTER INSERT ON public.hr_employee_separations
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_employee_separation_decision_audit AFTER INSERT ON public.hr_employee_separation_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit')
  OR public.has_permission('hr','manage_employment') OR public.has_permission('hr','view_leave_requests')
  OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests')
  OR public.has_permission('hr','cancel_leave_requests') OR public.has_permission('hr','view_leave_balances')
  OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
