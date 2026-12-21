-- Board-designated, effective-dated Attendance financial impact policies.
-- All monetary values, percentages, rates, formulas, currencies and rounding settings remain unset until configured and approved.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','manage_financial_policies','Create Attendance financial policy drafts'),
 ('attendance','approve_financial_policies','Approve or reject Attendance financial policies'),
 ('attendance','calculate_financial_impact','Calculate proposed Attendance financial impact'),
 ('attendance','review_financial_impact','Review proposed Attendance financial impact')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.attendance_financial_policies(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 scope_type text NOT NULL CHECK(scope_type IN('employee','group','department','employee_rank','employee_category','university')),
 employee_id uuid REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 group_id uuid REFERENCES public.attendance_schedule_groups(id) ON DELETE RESTRICT,
 organisational_unit_id uuid REFERENCES public.hr_organisational_units(id) ON DELETE RESTRICT,
 selector_value text CHECK(selector_value IS NULL OR length(btrim(selector_value)) BETWEEN 1 AND 200),
 event_type text NOT NULL CHECK(event_type IN('full_day_absence','partial_absence','late_arrival','early_departure')),
 calculation_method text CHECK(calculation_method IS NULL OR calculation_method IN('fixed_amount','percentage','rate_based','formula_based')),
 fixed_amount numeric(24,8) CHECK(fixed_amount IS NULL OR fixed_amount>=0),
 percentage numeric(18,8) CHECK(percentage IS NULL OR percentage>=0),
 base_amount numeric(24,8) CHECK(base_amount IS NULL OR base_amount>=0),
 rate_amount numeric(24,8) CHECK(rate_amount IS NULL OR rate_amount>=0),
 rate_unit text CHECK(rate_unit IS NULL OR rate_unit IN('minute','hour','session','day')),
 formula jsonb,
 currency_code text CHECK(currency_code IS NULL OR currency_code ~ '^[A-Z]{3}$'),
 rounding_scale smallint CHECK(rounding_scale IS NULL OR rounding_scale BETWEEN 0 AND 8),
 rounding_method text CHECK(rounding_method IS NULL OR rounding_method IN('half_up','truncate','ceiling','floor')),
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 policy_note text CHECK(policy_note IS NULL OR length(policy_note)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(
  (scope_type='employee' AND employee_id IS NOT NULL AND group_id IS NULL AND organisational_unit_id IS NULL AND selector_value IS NULL)
  OR (scope_type='group' AND employee_id IS NULL AND group_id IS NOT NULL AND organisational_unit_id IS NULL AND selector_value IS NULL)
  OR (scope_type='department' AND employee_id IS NULL AND group_id IS NULL AND organisational_unit_id IS NOT NULL AND selector_value IS NULL)
  OR (scope_type IN('employee_rank','employee_category') AND employee_id IS NULL AND group_id IS NULL AND organisational_unit_id IS NULL AND selector_value IS NOT NULL)
  OR (scope_type='university' AND employee_id IS NULL AND group_id IS NULL AND organisational_unit_id IS NULL AND selector_value IS NULL)
 )
);
CREATE INDEX attendance_financial_policies_scope_idx ON public.attendance_financial_policies(event_type,scope_type,employee_id,group_id,organisational_unit_id,selector_value,effective_from,effective_to);

CREATE TABLE public.attendance_financial_policy_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 policy_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_policies(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 approval_reference text CHECK(approval_reference IS NULL OR length(approval_reference)<=300),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

DO $$
BEGIN
 ALTER TABLE public.attendance_financial_policies ENABLE ROW LEVEL SECURITY;
 ALTER TABLE public.attendance_financial_policies FORCE ROW LEVEL SECURITY;
 ALTER TABLE public.attendance_financial_policy_decisions ENABLE ROW LEVEL SECURITY;
 ALTER TABLE public.attendance_financial_policy_decisions FORCE ROW LEVEL SECURITY;
END $$;
REVOKE ALL ON public.attendance_financial_policies,public.attendance_financial_policy_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.attendance_financial_policies,public.attendance_financial_policy_decisions TO authenticated;
CREATE POLICY attendance_financial_policies_select ON public.attendance_financial_policies
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_policies_insert ON public.attendance_financial_policies
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_policies') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_financial_policy_decisions_select ON public.attendance_financial_policy_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_policy_decisions_insert ON public.attendance_financial_policy_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_policies') AND public.has_permission('attendance','view') AND public.has_permission('hr','view') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.attendance_formula_is_valid(p_node jsonb,p_depth integer DEFAULT 0)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_type text; v_operator text; v_arg jsonb;
BEGIN
 IF p_node IS NULL OR jsonb_typeof(p_node)<>'object' OR p_depth>8 THEN RETURN false; END IF;
 v_type:=p_node->>'type';
 IF v_type='number' THEN
  RETURN (p_node ? 'value') AND jsonb_typeof(p_node->'value')='number'
   AND (p_node-ARRAY['type','value'])='{}'::jsonb;
 ELSIF v_type='variable' THEN
  RETURN (p_node->>'name') IN('event_minutes','event_count','base_amount','rate_amount','percentage','fixed_amount')
   AND (p_node-ARRAY['type','name'])='{}'::jsonb;
 ELSIF v_type='operation' THEN
  v_operator:=p_node->>'operator';
  IF v_operator IS NULL OR v_operator NOT IN('add','subtract','multiply','divide','min','max')
   OR jsonb_typeof(p_node->'args') IS DISTINCT FROM 'array' OR jsonb_array_length(p_node->'args')<>2
   OR (p_node-ARRAY['type','operator','args'])<>'{}'::jsonb THEN RETURN false; END IF;
  FOR v_arg IN SELECT value FROM jsonb_array_elements(p_node->'args') LOOP
   IF NOT private.attendance_formula_is_valid(v_arg,p_depth+1) THEN RETURN false; END IF;
  END LOOP;
  RETURN true;
 END IF;
 RETURN false;
END $$;
ALTER FUNCTION private.attendance_formula_is_valid(jsonb,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.attendance_formula_is_valid(jsonb,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.attendance_formula_evaluate(p_node jsonb,p_context jsonb,p_depth integer DEFAULT 0)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_type text; v_operator text; v_left numeric; v_right numeric; v_args jsonb;
BEGIN
 IF p_depth>8 OR NOT private.attendance_formula_is_valid(p_node,p_depth) THEN
  RAISE EXCEPTION 'The configured financial formula is invalid.';
 END IF;
 v_type:=p_node->>'type';
 IF v_type='number' THEN RETURN (p_node->>'value')::numeric; END IF;
 IF v_type='variable' THEN
  IF NULLIF(p_context->>(p_node->>'name'),'') IS NULL THEN RETURN NULL; END IF;
  RETURN (p_context->>(p_node->>'name'))::numeric;
 END IF;
 v_operator:=p_node->>'operator';v_args:=p_node->'args';
 v_left:=private.attendance_formula_evaluate(v_args->0,p_context,p_depth+1);
 v_right:=private.attendance_formula_evaluate(v_args->1,p_context,p_depth+1);
 IF v_left IS NULL OR v_right IS NULL THEN RETURN NULL; END IF;
 CASE v_operator
  WHEN 'add' THEN RETURN v_left+v_right;
  WHEN 'subtract' THEN RETURN v_left-v_right;
  WHEN 'multiply' THEN RETURN v_left*v_right;
  WHEN 'divide' THEN IF v_right=0 THEN RAISE EXCEPTION 'A financial formula cannot divide by zero.'; END IF; RETURN v_left/v_right;
  WHEN 'min' THEN RETURN least(v_left,v_right);
  WHEN 'max' THEN RETURN greatest(v_left,v_right);
 END CASE;
 RETURN NULL;
END $$;
ALTER FUNCTION private.attendance_formula_evaluate(jsonb,jsonb,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.attendance_formula_evaluate(jsonb,jsonb,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE; v_unit public.hr_organisational_units%ROWTYPE; v_group public.attendance_schedule_groups%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_policies')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial policy management and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF NEW.formula IS NOT NULL AND NOT private.attendance_formula_is_valid(NEW.formula,0) THEN
  RAISE EXCEPTION 'Financial formula must use the supported, bounded expression format.';
 END IF;
 IF NEW.scope_type='employee' THEN
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL;
  IF NOT FOUND OR NEW.effective_from<v_employee.appointment_date OR
   (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
   RAISE EXCEPTION 'Employee financial policy dates must fall within the employment period.';
  END IF;
 ELSIF NEW.scope_type='department' THEN
  SELECT * INTO v_unit FROM public.hr_organisational_units WHERE id=NEW.organisational_unit_id AND is_active;
  IF NOT FOUND OR NEW.effective_from<v_unit.effective_from OR
   (v_unit.effective_to IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_unit.effective_to)) THEN
   RAISE EXCEPTION 'Department must be active throughout the financial policy period.';
  END IF;
 ELSIF NEW.scope_type='group' THEN
  SELECT * INTO v_group FROM public.attendance_schedule_groups WHERE id=NEW.group_id AND is_active;
  IF NOT FOUND THEN RAISE EXCEPTION 'An active Attendance group is required.'; END IF;
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
  NEW.scope_type||':'||NEW.event_type||':'||COALESCE(NEW.employee_id::text,NEW.group_id::text,NEW.organisational_unit_id::text,NEW.selector_value,'university'),0));
 IF EXISTS(
  SELECT 1 FROM public.attendance_financial_policies p
  WHERE p.scope_type=NEW.scope_type AND p.event_type=NEW.event_type
   AND p.employee_id IS NOT DISTINCT FROM NEW.employee_id AND p.group_id IS NOT DISTINCT FROM NEW.group_id
   AND p.organisational_unit_id IS NOT DISTINCT FROM NEW.organisational_unit_id
   AND p.selector_value IS NOT DISTINCT FROM NEW.selector_value
   AND daterange(p.effective_from,COALESCE(p.effective_to,'infinity'::date),'[]')
    && daterange(NEW.effective_from,COALESCE(NEW.effective_to,'infinity'::date),'[]')
   AND NOT EXISTS(SELECT 1 FROM public.attendance_financial_policy_decisions d WHERE d.policy_id=p.id AND d.decision='rejected')
 ) THEN RAISE EXCEPTION 'An overlapping financial policy already exists for this scope and event type.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_validate BEFORE INSERT ON public.attendance_financial_policies
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE p public.attendance_financial_policies%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_policies') OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial policy approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO p FROM public.attendance_financial_policies WHERE id=NEW.policy_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Attendance financial policy not found.'; END IF;
 IF p.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial policy creator cannot approve or reject their own policy.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_financial_policy_decisions WHERE policy_id=NEW.policy_id) THEN
  RAISE EXCEPTION 'This financial policy has already been decided.'; END IF;
 IF NEW.decision='approved' THEN
  IF NULLIF(btrim(NEW.approval_reference),'') IS NULL THEN RAISE EXCEPTION 'An approval reference is required for Board financial policy approval.'; END IF;
  IF p.calculation_method IS NULL OR p.currency_code IS NULL OR p.rounding_scale IS NULL OR p.rounding_method IS NULL THEN
   RAISE EXCEPTION 'Calculation method, currency and rounding configuration must be explicitly completed before approval.';
  END IF;
  IF p.calculation_method='fixed_amount' AND p.fixed_amount IS NULL THEN RAISE EXCEPTION 'Fixed amount is required for this method.'; END IF;
  IF p.calculation_method='percentage' AND (p.percentage IS NULL OR p.base_amount IS NULL) THEN RAISE EXCEPTION 'Percentage and base amount are required for this method.'; END IF;
  IF p.calculation_method='rate_based' AND (p.rate_amount IS NULL OR p.rate_unit IS NULL) THEN RAISE EXCEPTION 'Rate amount and rate unit are required for this method.'; END IF;
  IF p.calculation_method='formula_based' AND (p.formula IS NULL OR NOT private.attendance_formula_is_valid(p.formula,0)) THEN RAISE EXCEPTION 'A valid configured formula is required for this method.'; END IF;
  IF p.calculation_method='fixed_amount' AND (p.percentage IS NOT NULL OR p.base_amount IS NOT NULL OR p.rate_amount IS NOT NULL OR p.rate_unit IS NOT NULL OR p.formula IS NOT NULL) THEN
   RAISE EXCEPTION 'Fixed-amount policies cannot contain fields for another calculation method.';
  ELSIF p.calculation_method='percentage' AND (p.fixed_amount IS NOT NULL OR p.rate_amount IS NOT NULL OR p.rate_unit IS NOT NULL OR p.formula IS NOT NULL) THEN
   RAISE EXCEPTION 'Percentage policies cannot contain fields for another calculation method.';
  ELSIF p.calculation_method='rate_based' AND (p.fixed_amount IS NOT NULL OR p.percentage IS NOT NULL OR p.base_amount IS NOT NULL OR p.formula IS NOT NULL) THEN
   RAISE EXCEPTION 'Rate-based policies cannot contain fields for another calculation method.';
  ELSIF p.calculation_method='formula_based' AND (p.fixed_amount IS NOT NULL OR p.percentage IS NOT NULL OR p.base_amount IS NOT NULL OR p.rate_amount IS NOT NULL OR p.rate_unit IS NOT NULL) THEN
   RAISE EXCEPTION 'Formula-based policies cannot contain fields for another calculation method.';
  END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_decision_validate BEFORE INSERT ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_financial_policy_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance financial policy history is append-only; create a new effective-dated version.'; END $$;
ALTER FUNCTION private.prevent_attendance_financial_policy_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_financial_policy_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policies_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_policies
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_policy_mutation();
CREATE TRIGGER attendance_financial_policy_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_policy_mutation();
CREATE TRIGGER attendance_financial_policies_audit AFTER INSERT ON public.attendance_financial_policies
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_financial_policy_decisions_audit AFTER INSERT ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

CREATE OR REPLACE FUNCTION public.attendance_resolved_financial_policy(p_employee_id uuid,p_event_type text,p_effective_date date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_count integer; v_result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_event_type IS NULL OR p_event_type NOT IN('full_day_absence','partial_absence','late_arrival','early_departure') OR p_effective_date IS NULL THEN
  RAISE EXCEPTION 'A valid financial event type and effective date are required.';
 END IF;
 WITH latest_employee_assignment AS(
  SELECT DISTINCT ON (a.employee_id) a.organisational_unit_id,a.assignment_type,a.position_title
  FROM public.hr_employee_assignments a WHERE a.employee_id=p_employee_id AND a.effective_from<=p_effective_date
  ORDER BY a.employee_id,a.effective_from DESC,a.created_at DESC
 ), employee_group AS(
  SELECT DISTINCT gm.group_id FROM public.attendance_schedule_group_members gm
  JOIN public.attendance_schedule_group_member_decisions md ON md.membership_id=gm.id AND md.decision='approved'
  JOIN public.attendance_schedule_groups g ON g.id=gm.group_id AND g.is_active
  WHERE gm.employee_id=p_employee_id AND gm.effective_from<=p_effective_date AND (gm.effective_to IS NULL OR gm.effective_to>=p_effective_date)
 ), candidates AS(
  SELECT 1 priority,'employee'::text scope,p.* FROM public.attendance_financial_policies p
  JOIN public.attendance_financial_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  WHERE p.event_type=p_event_type AND p.scope_type='employee' AND p.employee_id=p_employee_id
   AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
  UNION ALL
  SELECT 2,'group',p.* FROM public.attendance_financial_policies p
  JOIN public.attendance_financial_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  JOIN employee_group eg ON eg.group_id=p.group_id
  WHERE p.event_type=p_event_type AND p.scope_type='group'
   AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
  UNION ALL
  SELECT 3,'department',p.* FROM public.attendance_financial_policies p
  JOIN public.attendance_financial_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  JOIN latest_employee_assignment a ON a.organisational_unit_id=p.organisational_unit_id
  WHERE p.event_type=p_event_type AND p.scope_type='department'
   AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
  UNION ALL
  SELECT 4,'employee_rank',p.* FROM public.attendance_financial_policies p
  JOIN public.attendance_financial_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  JOIN latest_employee_assignment a ON a.position_title=p.selector_value
  WHERE p.event_type=p_event_type AND p.scope_type='employee_rank'
   AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
  UNION ALL
  SELECT 5,'employee_category',p.* FROM public.attendance_financial_policies p
  JOIN public.attendance_financial_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  JOIN latest_employee_assignment a ON a.assignment_type=p.selector_value
  WHERE p.event_type=p_event_type AND p.scope_type='employee_category'
   AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
  UNION ALL
  SELECT 6,'university',p.* FROM public.attendance_financial_policies p
  JOIN public.attendance_financial_policy_decisions d ON d.policy_id=p.id AND d.decision='approved'
  WHERE p.event_type=p_event_type AND p.scope_type='university'
   AND p.effective_from<=p_effective_date AND (p.effective_to IS NULL OR p.effective_to>=p_effective_date)
 ), best AS(SELECT * FROM candidates WHERE priority=(SELECT min(priority) FROM candidates))
 SELECT count(*),CASE WHEN count(*)=1 THEN jsonb_build_object('status','configured','scope',min(scope),
  'policy_id',min(id::text),'policy',min(to_jsonb(best)::text)::jsonb) END
 INTO v_count,v_result FROM best;
 IF v_count=0 THEN RETURN jsonb_build_object('status','not_configured','reason','No approved financial policy matches this event, employee and date.'); END IF;
 IF v_count>1 THEN RETURN jsonb_build_object('status','ambiguous','reason','Multiple approved financial policies match at the same precedence.'); END IF;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_resolved_financial_policy(uuid,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_resolved_financial_policy(uuid,text,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_resolved_financial_policy(uuid,text,date) TO authenticated;
