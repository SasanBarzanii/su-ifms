-- HR leave entitlement rule enforcement and immutable balance ledger.
-- No entitlement values or employee balances are seeded.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','view_leave_balances','View employee leave balance ledgers'),
 ('hr','manage_leave_balances','Request employee leave balance adjustments'),
 ('hr','approve_leave_balance_adjustments','Approve or reject leave balance adjustments')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.hr_leave_balance_entries(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 leave_type text NOT NULL CHECK(length(btrim(leave_type)) BETWEEN 1 AND 100),
 measurement_unit text NOT NULL CHECK(length(btrim(measurement_unit)) BETWEEN 1 AND 100),
 units_delta numeric(12,2) NOT NULL CHECK(units_delta<>0),
 entry_type text NOT NULL CHECK(entry_type IN('manual_credit','manual_debit','leave_usage')),
 effective_date date NOT NULL,
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 leave_request_id uuid UNIQUE REFERENCES public.hr_leave_requests(id) ON DELETE RESTRICT,
 adjustment_id uuid UNIQUE,
 description text,
 created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK((entry_type='leave_usage' AND leave_request_id IS NOT NULL AND units_delta<0 AND adjustment_id IS NULL)
    OR (entry_type<>'leave_usage' AND leave_request_id IS NULL AND adjustment_id IS NOT NULL))
);
CREATE INDEX hr_leave_balance_employee_idx ON public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,effective_date,id);

CREATE TABLE public.hr_leave_balance_adjustments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 leave_type text NOT NULL CHECK(length(btrim(leave_type)) BETWEEN 1 AND 100),
 measurement_unit text NOT NULL CHECK(length(btrim(measurement_unit)) BETWEEN 1 AND 100),
 adjustment_type text NOT NULL CHECK(adjustment_type IN('manual_credit','manual_debit')),
 units numeric(12,2) NOT NULL CHECK(units>0),
 effective_date date NOT NULL,
 reason text NOT NULL CHECK(length(btrim(reason)) BETWEEN 1 AND 2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.hr_leave_balance_adjustment_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 adjustment_id uuid NOT NULL UNIQUE REFERENCES public.hr_leave_balance_adjustments(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.hr_leave_balance_entries ADD CONSTRAINT hr_leave_balance_adjustment_fk FOREIGN KEY(adjustment_id) REFERENCES public.hr_leave_balance_adjustments(id) DEFERRABLE INITIALLY DEFERRED;
CREATE INDEX hr_leave_balance_adjustment_employee_idx ON public.hr_leave_balance_adjustments(employee_id,effective_date DESC);

ALTER TABLE public.hr_leave_balance_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_balance_entries FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_balance_adjustments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_balance_adjustments FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_balance_adjustment_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_leave_balance_adjustment_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_leave_balance_entries,public.hr_leave_balance_adjustments,public.hr_leave_balance_adjustment_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.hr_leave_balance_entries,public.hr_leave_balance_adjustments,public.hr_leave_balance_adjustment_decisions TO authenticated;
GRANT INSERT ON public.hr_leave_balance_adjustments,public.hr_leave_balance_adjustment_decisions TO authenticated;

CREATE POLICY hr_leave_balance_entries_select ON public.hr_leave_balance_entries FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND public.has_permission('hr','view_leave_balances'));
CREATE POLICY hr_leave_balance_adjustments_select ON public.hr_leave_balance_adjustments FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND public.has_permission('hr','view_leave_balances'));
CREATE POLICY hr_leave_balance_adjustments_insert ON public.hr_leave_balance_adjustments FOR INSERT TO authenticated
 WITH CHECK(public.has_permission('hr','manage_leave_balances') AND created_by=auth.uid());
CREATE POLICY hr_leave_balance_adjustment_decisions_select ON public.hr_leave_balance_adjustment_decisions FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND public.has_permission('hr','view_leave_balances'));
CREATE POLICY hr_leave_balance_adjustment_decisions_insert ON public.hr_leave_balance_adjustment_decisions FOR INSERT TO authenticated
 WITH CHECK(decided_by=auth.uid() AND public.has_permission('hr','approve_leave_balance_adjustments'));

CREATE OR REPLACE FUNCTION private.hr_leave_entitlement_rule(p_on_date date,p_leave_type text,p_unit text)
RETURNS TABLE(policy_id uuid,allow_manual_adjustments boolean,allow_leave_deduction boolean,allow_negative_balance boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$
 SELECT s.id,
        COALESCE((r->>'allow_manual_adjustments')::boolean,false),
        COALESCE((r->>'allow_leave_deduction')::boolean,false),
        COALESCE((r->>'allow_negative_balance')::boolean,false)
 FROM public.institutional_policy_settings s
 CROSS JOIN LATERAL jsonb_array_elements(
   CASE WHEN s.setting_key='hr.options' AND s.value_type='json' AND s.value_text IS NOT NULL
        THEN CASE WHEN jsonb_typeof((s.value_text::jsonb)->'leave_entitlement_rules')='array'
                  THEN (s.value_text::jsonb)->'leave_entitlement_rules' ELSE '[]'::jsonb END
        ELSE '[]'::jsonb END
 ) r
 WHERE s.setting_key='hr.options' AND s.status IN('active','superseded')
   AND s.value_type='json' AND s.effective_from<=p_on_date
   AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
   AND r->>'leave_type'=p_leave_type AND r->>'measurement_unit'=p_unit
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;
ALTER FUNCTION private.hr_leave_entitlement_rule(date,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.hr_leave_entitlement_rule(date,text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.hr_leave_balance_total(p_employee uuid,p_type text,p_unit text,p_as_of date)
RETURNS numeric LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$
 SELECT COALESCE(sum(units_delta),0)
 FROM public.hr_leave_balance_entries
 WHERE employee_id=p_employee AND leave_type=p_type AND measurement_unit=p_unit AND effective_date<=p_as_of
$$;
ALTER FUNCTION private.hr_leave_balance_total(uuid,text,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.hr_leave_balance_total(uuid,text,text,date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.post_hr_leave_usage()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE req public.hr_leave_requests%ROWTYPE; rule record; balance numeric;
BEGIN
 IF NEW.decision<>'approved' THEN RETURN NEW; END IF;
 SELECT * INTO req FROM public.hr_leave_requests WHERE id=NEW.leave_request_id;
 SELECT * INTO rule FROM private.hr_leave_entitlement_rule(req.start_date,req.leave_type,req.measurement_unit);
 IF NOT FOUND OR NOT rule.allow_leave_deduction THEN
  RAISE EXCEPTION 'An approved leave entitlement rule must explicitly enable leave deduction for this type and unit.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(req.employee_id::text||':'||req.leave_type||':'||req.measurement_unit,0));
 balance:=private.hr_leave_balance_total(req.employee_id,req.leave_type,req.measurement_unit,req.start_date);
 IF NOT rule.allow_negative_balance AND balance<req.requested_units THEN
  RAISE EXCEPTION 'Insufficient leave balance for this request.';
 END IF;
 INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,leave_request_id,description,created_by)
 VALUES(req.employee_id,req.leave_type,req.measurement_unit,-req.requested_units,'leave_usage',req.start_date,rule.policy_id,req.id,'Approved leave request usage',NEW.decided_by);
 RETURN NEW;
END $$;
ALTER FUNCTION private.post_hr_leave_usage() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_usage() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_approved_balance_usage AFTER INSERT ON public.hr_leave_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_usage();

CREATE OR REPLACE FUNCTION private.validate_hr_leave_balance_adjustment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE rule record;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL) THEN
  RAISE EXCEPTION 'Balance adjustments require an active employee.';
 END IF;
 SELECT * INTO rule FROM private.hr_leave_entitlement_rule(NEW.effective_date,NEW.leave_type,NEW.measurement_unit);
 IF NOT FOUND OR NOT rule.allow_manual_adjustments THEN
  RAISE EXCEPTION 'An approved leave entitlement rule must explicitly enable manual balance adjustments.';
 END IF;
 IF NOT private.hr_option_allowed('leave_types',NEW.leave_type,NEW.effective_date)
 OR NOT private.hr_option_allowed('leave_measurement_units',NEW.measurement_unit,NEW.effective_date) THEN
  RAISE EXCEPTION 'Leave type and measurement unit must match approved HR policy.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_leave_balance_adjustment() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_leave_balance_adjustment() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_balance_adjustment_validate BEFORE INSERT ON public.hr_leave_balance_adjustments
 FOR EACH ROW EXECUTE FUNCTION private.validate_hr_leave_balance_adjustment();

CREATE OR REPLACE FUNCTION private.post_hr_leave_balance_adjustment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE adj public.hr_leave_balance_adjustments%ROWTYPE; rule record; balance numeric; delta numeric;
BEGIN
 SELECT * INTO adj FROM public.hr_leave_balance_adjustments WHERE id=NEW.adjustment_id;
 IF adj.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The adjustment creator cannot approve their own adjustment.' USING ERRCODE='42501'; END IF;
 IF NEW.decision='rejected' THEN RETURN NEW; END IF;
 SELECT * INTO rule FROM private.hr_leave_entitlement_rule(adj.effective_date,adj.leave_type,adj.measurement_unit);
 IF NOT FOUND OR NOT rule.allow_manual_adjustments THEN RAISE EXCEPTION 'The approved entitlement rule does not allow manual adjustments.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(adj.employee_id::text||':'||adj.leave_type||':'||adj.measurement_unit,0));
 delta:=CASE WHEN adj.adjustment_type='manual_credit' THEN adj.units ELSE -adj.units END;
 balance:=private.hr_leave_balance_total(adj.employee_id,adj.leave_type,adj.measurement_unit,adj.effective_date);
 IF delta<0 AND NOT rule.allow_negative_balance AND balance+delta<0 THEN
  RAISE EXCEPTION 'This adjustment would create a negative leave balance.';
 END IF;
 INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,adjustment_id,description,created_by)
 VALUES(adj.employee_id,adj.leave_type,adj.measurement_unit,delta,adj.adjustment_type,adj.effective_date,rule.policy_id,adj.id,adj.reason,NEW.decided_by);
 RETURN NEW;
END $$;
ALTER FUNCTION private.post_hr_leave_balance_adjustment() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.post_hr_leave_balance_adjustment() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_balance_adjustment_post AFTER INSERT ON public.hr_leave_balance_adjustment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.post_hr_leave_balance_adjustment();

CREATE OR REPLACE FUNCTION private.prevent_hr_leave_balance_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Leave balance history is append-only; corrections require a new adjustment.'; END $$;
ALTER FUNCTION private.prevent_hr_leave_balance_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_hr_leave_balance_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_leave_balance_entries_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_balance_entries
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_balance_adjustments_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_balance_adjustments
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();
CREATE TRIGGER hr_leave_balance_adjustment_decisions_append_only BEFORE UPDATE OR DELETE ON public.hr_leave_balance_adjustment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_leave_balance_mutation();

CREATE TRIGGER hr_leave_balance_entries_audit AFTER INSERT ON public.hr_leave_balance_entries
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_balance_adjustments_audit AFTER INSERT ON public.hr_leave_balance_adjustments
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_leave_balance_adjustment_decisions_audit AFTER INSERT ON public.hr_leave_balance_adjustment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

CREATE OR REPLACE FUNCTION private.validate_hr_policy_setting()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v jsonb; k text; item jsonb;
BEGIN
 IF NEW.setting_key<>'hr.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v)<>'object' THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 FOREACH k IN ARRAY ARRAY['employment_types','employment_statuses','job_titles','contract_types','contract_statuses','organisational_unit_types','assignment_types','assignment_reasons','qualification_types','training_types','leave_types','leave_measurement_units','leave_entitlement_rules'] LOOP
  IF k IN ('organisational_unit_types','assignment_types','assignment_reasons','qualification_types','training_types','leave_types','leave_measurement_units','leave_entitlement_rules') AND NOT (v ? k) THEN CONTINUE; END IF;
  IF jsonb_typeof(v->k) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'HR policy requires an array for %.',k; END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(v->k) LOOP
   IF jsonb_typeof(item)<>'object' OR NULLIF(btrim(item->>'value'),'') IS NULL OR length(item->>'value')>100 THEN
    RAISE EXCEPTION 'Each option in % requires a nonblank value of at most 100 characters.',k;
   END IF;
   IF k='leave_entitlement_rules' AND (
      NULLIF(btrim(item->>'leave_type'),'') IS NULL
      OR NULLIF(btrim(item->>'measurement_unit'),'') IS NULL
      OR jsonb_typeof(item->'allow_manual_adjustments') IS DISTINCT FROM 'boolean'
      OR jsonb_typeof(item->'allow_leave_deduction') IS DISTINCT FROM 'boolean'
      OR jsonb_typeof(item->'allow_negative_balance') IS DISTINCT FROM 'boolean'
   ) THEN
    RAISE EXCEPTION 'Each leave entitlement rule must specify leave_type, measurement_unit and explicit manual-adjustment, leave-deduction and negative-balance flags.';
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
  OR public.has_permission('hr','view_leave_balances') OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
