-- Leave request administration for HR. Entitlement calculations remain unset until institution policy is approved.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','view_leave_requests','View employee leave requests and decisions'),
 ('hr','manage_leave_requests','Create employee leave requests'),
 ('hr','approve_leave_requests','Approve or reject employee leave requests'),
 ('hr','cancel_leave_requests','Cancel an employee leave request')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.hr_leave_requests(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 leave_type text NOT NULL CHECK(length(btrim(leave_type)) BETWEEN 1 AND 100),
 start_date date NOT NULL,
 end_date date NOT NULL CHECK(end_date>=start_date),
 requested_units numeric(10,2) NOT NULL CHECK(requested_units>0),
 measurement_unit text NOT NULL CHECK(length(btrim(measurement_unit)) BETWEEN 1 AND 100),
 reason text CHECK(reason IS NULL OR length(reason)<=2000),
 notes text CHECK(notes IS NULL OR length(notes)<=3000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX hr_leave_requests_employee_date_idx ON public.hr_leave_requests(employee_id,start_date DESC);
CREATE INDEX hr_leave_requests_created_idx ON public.hr_leave_requests(created_at DESC);

CREATE TABLE public.hr_leave_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 leave_request_id uuid NOT NULL REFERENCES public.hr_leave_requests(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN ('approved','rejected','cancelled')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX hr_leave_decisions_request_idx ON public.hr_leave_decisions(leave_request_id,decided_at DESC);

ALTER TABLE public.hr_leave_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_requests FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_leave_requests,public.hr_leave_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.hr_leave_requests TO authenticated;
GRANT SELECT,INSERT ON public.hr_leave_decisions TO authenticated;
CREATE POLICY hr_leave_requests_select ON public.hr_leave_requests FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND public.has_permission('hr','view_leave_requests'));
CREATE POLICY hr_leave_requests_insert ON public.hr_leave_requests FOR INSERT TO authenticated
 WITH CHECK(public.has_permission('hr','manage_leave_requests') AND created_by=auth.uid());
CREATE POLICY hr_leave_decisions_select ON public.hr_leave_decisions FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND public.has_permission('hr','view_leave_requests'));
CREATE POLICY hr_leave_decisions_insert ON public.hr_leave_decisions FOR INSERT TO authenticated
 WITH CHECK(decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_hr_leave_request()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 PERFORM 1 FROM public.hr_employees e WHERE e.id=NEW.employee_id AND e.archived_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN
  RAISE EXCEPTION 'Leave requests require an active employee.';
 END IF;
 IF NOT private.hr_option_allowed('leave_types',NEW.leave_type,NEW.start_date)
 OR NOT private.hr_option_allowed('leave_measurement_units',NEW.measurement_unit,NEW.start_date) THEN
  RAISE EXCEPTION 'Leave type and measurement unit must match approved HR policy effective on the start date.';
 END IF;
 IF NEW.end_date<NEW.start_date OR NEW.requested_units<=0 THEN
  RAISE EXCEPTION 'Leave dates and requested units are invalid.';
 END IF;
 IF EXISTS(SELECT 1 FROM public.hr_leave_requests r WHERE r.employee_id=NEW.employee_id AND daterange(r.start_date,r.end_date,'[]') && daterange(NEW.start_date,NEW.end_date,'[]') AND NOT EXISTS(SELECT 1 FROM public.hr_leave_decisions d WHERE d.leave_request_id=r.id AND d.decision IN ('rejected','cancelled'))) THEN
  RAISE EXCEPTION 'This employee already has a pending or approved request overlapping these dates.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_leave_request() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_request() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_request_validate BEFORE INSERT ON public.hr_leave_requests
 FOR EACH ROW EXECUTE FUNCTION private.validate_hr_leave_request();

CREATE OR REPLACE FUNCTION private.validate_hr_leave_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE req public.hr_leave_requests%ROWTYPE;
BEGIN
 SELECT * INTO req FROM public.hr_leave_requests WHERE id=NEW.leave_request_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Leave request not found.'; END IF;
 IF EXISTS(SELECT 1 FROM public.hr_leave_decisions d WHERE d.leave_request_id=NEW.leave_request_id) THEN
  RAISE EXCEPTION 'This leave request already has a final decision.';
 END IF;
 IF NEW.decision IN ('approved','rejected') AND req.created_by=auth.uid() THEN
  RAISE EXCEPTION 'The request creator cannot approve or reject their own leave request.' USING ERRCODE='42501';
 END IF;
 IF NEW.decision IN ('approved','rejected') AND NOT public.has_permission('hr','approve_leave_requests') THEN
  RAISE EXCEPTION 'Leave approval permission is required.' USING ERRCODE='42501';
 END IF;
 IF NEW.decision='cancelled' AND (req.created_by<>auth.uid() OR NOT public.has_permission('hr','cancel_leave_requests')) THEN
  RAISE EXCEPTION 'Only the request creator with cancellation permission may cancel a pending request.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_leave_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_decision_validate BEFORE INSERT ON public.hr_leave_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_hr_leave_decision();

CREATE OR REPLACE FUNCTION private.prevent_hr_leave_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Leave request and decision history is append-only.'; END $$;
ALTER FUNCTION private.prevent_hr_leave_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_hr_leave_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_request_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_requests
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_mutation();
CREATE TRIGGER hr_leave_decision_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_mutation();
CREATE TRIGGER hr_leave_request_audit AFTER INSERT ON public.hr_leave_requests
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_decision_audit AFTER INSERT ON public.hr_leave_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

-- New policy arrays are optional for compatibility with already-approved HR policy snapshots.
CREATE OR REPLACE FUNCTION private.validate_hr_policy_setting()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v jsonb; k text; item jsonb;
BEGIN
 IF NEW.setting_key<>'hr.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v)<>'object' THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 FOREACH k IN ARRAY ARRAY['employment_types','employment_statuses','job_titles','contract_types','contract_statuses','organisational_unit_types','assignment_types','assignment_reasons','qualification_types','training_types','leave_types','leave_measurement_units'] LOOP
  IF k IN ('organisational_unit_types','assignment_types','assignment_reasons','qualification_types','training_types','leave_types','leave_measurement_units','leave_entitlement_rules') AND NOT (v ? k) THEN CONTINUE; END IF;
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

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT(
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit') OR public.has_permission('hr','manage_employment')
  OR public.has_permission('hr','view_leave_requests') OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests') OR public.has_permission('hr','cancel_leave_requests')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
