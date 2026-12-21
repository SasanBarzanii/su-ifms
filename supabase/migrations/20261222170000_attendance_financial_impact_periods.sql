-- Period-level Attendance financial impact consolidation and explicit monetary rounding.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','aggregate_financial_impact_periods','Aggregate approved Attendance financial impacts for an employee period'),
 ('attendance','approve_financial_impact_periods','Approve or reject employee-period Attendance financial impact summaries')
ON CONFLICT(module,action) DO NOTHING;

-- Monetary rounding is an explicit part of each configured event rule; no rounding defaults are seeded.
ALTER TABLE public.attendance_financial_impacts
 ALTER COLUMN proposed_amount TYPE numeric(24,8);

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_rule(p_rule jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE k text; v_method text; v_currency text; v_scale numeric; v_rounding text;
BEGIN
 IF jsonb_typeof(p_rule) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Each financial event rule must be an object.'; END IF;
 FOREACH k IN ARRAY ARRAY['method','fixed_amount','currency_code','percentage','base_reference','rate','rate_unit','formula','rounding_scale','rounding_method'] LOOP
  IF NOT(p_rule ? k) THEN RAISE EXCEPTION 'Financial event rule requires an explicit % field; use null until configured.',k; END IF;
 END LOOP;
 IF jsonb_typeof(p_rule->'method') NOT IN('string','null') OR jsonb_typeof(p_rule->'fixed_amount') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'currency_code') NOT IN('string','null') OR jsonb_typeof(p_rule->'percentage') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'base_reference') NOT IN('string','null') OR jsonb_typeof(p_rule->'rate') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'rate_unit') NOT IN('string','null') OR jsonb_typeof(p_rule->'formula') NOT IN('object','null')
  OR jsonb_typeof(p_rule->'rounding_scale') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'rounding_method') NOT IN('string','null') THEN
  RAISE EXCEPTION 'Financial event rule fields have invalid types.';
 END IF;
 v_method:=p_rule->>'method';v_currency:=p_rule->>'currency_code';
 IF v_method IS NULL THEN RETURN; END IF;
 IF v_method NOT IN('fixed_amount','percentage','rate_based','formula_based') THEN RAISE EXCEPTION 'Financial calculation method is unsupported.'; END IF;
 IF v_currency IS NULL OR NOT EXISTS(SELECT 1 FROM public.currencies WHERE currency_code=v_currency) THEN RAISE EXCEPTION 'Select a registered currency for the financial rule.'; END IF;
 v_scale:=(p_rule->>'rounding_scale')::numeric;v_rounding:=p_rule->>'rounding_method';
 IF v_scale IS NULL OR v_scale<>trunc(v_scale) OR v_scale NOT BETWEEN 0 AND 8 OR v_rounding IS NULL OR v_rounding NOT IN('half_up','truncate','ceiling','floor') THEN
  RAISE EXCEPTION 'An explicit rounding scale and rounding method are required for every configured financial rule.';
 END IF;
 IF v_method='fixed_amount' AND (jsonb_typeof(p_rule->'fixed_amount')<>'number' OR (p_rule->>'fixed_amount')::numeric<0
  OR NULLIF(btrim(p_rule->>'rate_unit'),'') IS NULL) THEN RAISE EXCEPTION 'Fixed amount rules require a nonnegative amount and an explicit quantity unit.'; END IF;
 IF v_method='percentage' AND (jsonb_typeof(p_rule->'percentage')<>'number' OR (p_rule->>'percentage')::numeric<0
  OR NULLIF(btrim(p_rule->>'base_reference'),'') IS NULL) THEN RAISE EXCEPTION 'Percentage rules require a nonnegative percentage and a configured base reference.'; END IF;
 IF v_method='rate_based' AND (jsonb_typeof(p_rule->'rate')<>'number' OR (p_rule->>'rate')::numeric<0
  OR NULLIF(btrim(p_rule->>'rate_unit'),'') IS NULL) THEN RAISE EXCEPTION 'Rate-based rules require a nonnegative rate and an explicit quantity unit.'; END IF;
 IF v_method='formula_based' THEN
  IF jsonb_typeof(p_rule->'formula') IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Formula-based rules require a structured formula.'; END IF;
  PERFORM private.validate_attendance_formula_node(p_rule->'formula',0);
  IF private.attendance_formula_uses_variable(p_rule->'formula','base_amount') AND NULLIF(btrim(p_rule->>'base_reference'),'') IS NULL THEN
   RAISE EXCEPTION 'A formula using base_amount requires an explicit base reference.';
  END IF;
 END IF;
END $$;
ALTER FUNCTION private.validate_attendance_financial_rule(jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_rule(jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.round_attendance_financial_impact()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_scale integer; v_method text; v_factor numeric; v_unrounded numeric;
BEGIN
 IF NEW.impact_status='calculated' AND NEW.proposed_amount IS NOT NULL THEN
  IF jsonb_typeof(NEW.rule_snapshot->'rounding_scale') IS DISTINCT FROM 'number'
   OR jsonb_typeof(NEW.rule_snapshot->'rounding_method') IS DISTINCT FROM 'string' THEN
   RAISE EXCEPTION 'A calculated financial impact requires its approved rounding settings.';
  END IF;
  v_scale:=(NEW.rule_snapshot->>'rounding_scale')::integer;
  v_method:=NEW.rule_snapshot->>'rounding_method';
  IF v_scale NOT BETWEEN 0 AND 8 OR v_method NOT IN('half_up','truncate','ceiling','floor') THEN
   RAISE EXCEPTION 'The financial impact rounding settings are invalid.';
  END IF;
  v_unrounded:=NEW.proposed_amount;
  v_factor:=power(10::numeric,v_scale);
  CASE v_method
   WHEN 'half_up' THEN NEW.proposed_amount:=round(v_unrounded,v_scale);
   WHEN 'truncate' THEN NEW.proposed_amount:=trunc(v_unrounded,v_scale);
   WHEN 'ceiling' THEN NEW.proposed_amount:=ceil(v_unrounded*v_factor)/v_factor;
   WHEN 'floor' THEN NEW.proposed_amount:=floor(v_unrounded*v_factor)/v_factor;
  END CASE;
  NEW.breakdown:=COALESCE(NEW.breakdown,'{}'::jsonb)||jsonb_build_object(
   'unrounded_amount',v_unrounded,
   'rounding',jsonb_build_object('scale',v_scale,'method',v_method,'rounded_amount',NEW.proposed_amount)
  );
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.round_attendance_financial_impact() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.round_attendance_financial_impact() FROM PUBLIC,anon,authenticated,service_role;
CREATE TABLE public.attendance_financial_impact_periods(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start),
 version integer NOT NULL CHECK(version>0),
 supersedes_id uuid REFERENCES public.attendance_financial_impact_periods(id) ON DELETE RESTRICT,
 period_status text NOT NULL CHECK(period_status IN('calculated','needs_configuration','needs_review','no_impact')),
 total_amount numeric(24,8),
 currency_code varchar(3) REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 impact_ids uuid[] NOT NULL DEFAULT ARRAY[]::uuid[],
 calculation_run_ids uuid[] NOT NULL DEFAULT ARRAY[]::uuid[],
 breakdown jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(breakdown)='object'),
 reason text CHECK(reason IS NULL OR length(reason)<=4000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(employee_id,period_start,period_end,version)
);
CREATE INDEX attendance_financial_impact_periods_employee_idx ON public.attendance_financial_impact_periods(employee_id,period_start DESC,period_end DESC,version DESC);

CREATE TABLE public.attendance_financial_impact_period_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 period_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_impact_periods(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.attendance_financial_impact_periods ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_financial_impact_periods FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_financial_impact_period_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_financial_impact_period_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.attendance_financial_impact_periods,public.attendance_financial_impact_period_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.attendance_financial_impact_periods TO authenticated;
GRANT SELECT,INSERT ON public.attendance_financial_impact_period_decisions TO authenticated;
CREATE POLICY attendance_financial_impact_periods_select ON public.attendance_financial_impact_periods
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_impact_period_decisions_select ON public.attendance_financial_impact_period_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_impact_period_decisions_insert ON public.attendance_financial_impact_period_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_impact_periods') AND public.has_permission('attendance','view') AND public.has_permission('hr','view') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_impact_period_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_period public.attendance_financial_impact_periods%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_impact_periods')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial impact period approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_period FROM public.attendance_financial_impact_periods WHERE id=NEW.period_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial impact period was not found.'; END IF;
 IF v_period.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial impact period creator cannot approve their own period.'; END IF;
 IF NEW.decision='approved' AND v_period.period_status<>'calculated' THEN
  RAISE EXCEPTION 'Only a fully calculated financial impact period can be approved.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_impact_period_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_impact_period_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_impact_period_decision_validate BEFORE INSERT ON public.attendance_financial_impact_period_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_impact_period_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_financial_period_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance financial impact period history is append-only; create a new period version.'; END $$;
ALTER FUNCTION private.prevent_attendance_financial_period_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_financial_period_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_impact_periods_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_impact_periods
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_period_mutation();
CREATE TRIGGER attendance_financial_impact_period_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_impact_period_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_period_mutation();
CREATE TRIGGER attendance_financial_impact_periods_audit AFTER INSERT ON public.attendance_financial_impact_periods
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_impact_period_decisions_audit AFTER INSERT ON public.attendance_financial_impact_period_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE OR REPLACE FUNCTION public.attendance_resolved_schedule(p_employee_id uuid,p_attendance_date date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_result jsonb; v_count integer; v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_attendance_date IS NULL THEN RAISE EXCEPTION 'Employee and attendance date are required.'; END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=p_employee_id;
 IF NOT FOUND OR v_employee.appointment_date>p_attendance_date
  OR (v_employee.separation_date IS NOT NULL AND v_employee.separation_date<p_attendance_date)
  OR (v_employee.archived_at IS NOT NULL AND v_employee.separation_date IS NULL) THEN
  RETURN jsonb_build_object('status','not_assigned','reason','Employee is not employed on the requested date.');
 END IF;
 WITH latest_employee_org AS (
  SELECT DISTINCT ON (a.employee_id) a.organisational_unit_id
  FROM public.hr_employee_assignments a
  WHERE a.employee_id=p_employee_id AND a.effective_from<=p_attendance_date
  ORDER BY a.employee_id,a.effective_from DESC,a.created_at DESC
 ), employee_org AS (
  SELECT l.organisational_unit_id FROM latest_employee_org l
  JOIN public.hr_organisational_units u ON u.id=l.organisational_unit_id
  WHERE u.is_active AND u.effective_from<=p_attendance_date
   AND (u.effective_to IS NULL OR u.effective_to>=p_attendance_date)
 ), candidates AS (
  SELECT 1 AS priority,'individual'::text AS scope,a.id AS assignment_id,a.schedule_id
  FROM public.attendance_schedule_assignments a
  JOIN public.attendance_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  WHERE a.employee_id=p_employee_id AND a.effective_from<=p_attendance_date AND (a.effective_to IS NULL OR a.effective_to>=p_attendance_date)
  UNION ALL
  SELECT 2,'group',a.id,a.schedule_id
  FROM public.attendance_shared_schedule_assignments a
  JOIN public.attendance_shared_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  JOIN public.attendance_schedule_group_members gm ON gm.group_id=a.group_id
  JOIN public.attendance_schedule_group_member_decisions md ON md.membership_id=gm.id AND md.decision='approved'
  WHERE a.assignment_scope='group' AND gm.employee_id=p_employee_id
   AND gm.effective_from<=p_attendance_date AND (gm.effective_to IS NULL OR gm.effective_to>=p_attendance_date)
   AND a.effective_from<=p_attendance_date AND (a.effective_to IS NULL OR a.effective_to>=p_attendance_date)
  UNION ALL
  SELECT 3,'department',a.id,a.schedule_id
  FROM public.attendance_shared_schedule_assignments a
  JOIN public.attendance_shared_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  JOIN employee_org eo ON eo.organisational_unit_id=a.organisational_unit_id
  WHERE a.assignment_scope='department' AND a.effective_from<=p_attendance_date
   AND (a.effective_to IS NULL OR a.effective_to>=p_attendance_date)
 ), best AS (SELECT * FROM candidates WHERE priority=(SELECT min(priority) FROM candidates))
 SELECT count(*),CASE WHEN count(*)=1 THEN jsonb_build_object(
  'status','assigned','scope',(array_agg(scope))[1],
  'assignment_id',(array_agg(assignment_id))[1]::text,'schedule_id',(array_agg(schedule_id))[1]::text
 ) ELSE NULL END INTO v_count,v_result FROM best;
 IF v_count=0 THEN RETURN jsonb_build_object('status','not_assigned','reason','No approved effective schedule assignment resolves for this employee and date.'); END IF;
 IF v_count>1 THEN RETURN jsonb_build_object('status','ambiguous','reason','More than one approved schedule assignment matches at the same precedence.'); END IF;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_resolved_schedule(uuid,date) OWNER TO postgres;
CREATE OR REPLACE FUNCTION public.attendance_effective_operating_mode(p_employee_id uuid,p_effective_date date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE; v_result jsonb; v_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_effective_date IS NULL THEN RAISE EXCEPTION 'Employee and effective date are required.'; END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=p_employee_id;
 IF NOT FOUND OR v_employee.appointment_date>p_effective_date
  OR (v_employee.separation_date IS NOT NULL AND v_employee.separation_date<p_effective_date)
  OR (v_employee.archived_at IS NOT NULL AND v_employee.separation_date IS NULL) THEN
  RETURN jsonb_build_object('status','employee_not_active','reason','Employee is not employed on the requested date.');
 END IF;
 WITH latest_employee_org AS (
  SELECT DISTINCT ON (a.employee_id) a.organisational_unit_id
  FROM public.hr_employee_assignments a
  WHERE a.employee_id=p_employee_id AND a.effective_from<=p_effective_date
  ORDER BY a.employee_id,a.effective_from DESC,a.created_at DESC
 ), employee_org AS (
  SELECT l.organisational_unit_id FROM latest_employee_org l
  JOIN public.hr_organisational_units u ON u.id=l.organisational_unit_id
  WHERE u.is_active AND u.effective_from<=p_effective_date AND (u.effective_to IS NULL OR u.effective_to>=p_effective_date)
 ), candidates AS (
  SELECT 1 AS priority,'employee'::text AS scope,a.id AS assignment_id,a.operating_mode
  FROM public.attendance_operating_mode_assignments a
  JOIN public.attendance_operating_mode_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  WHERE a.assignment_scope='employee' AND a.employee_id=p_employee_id
   AND a.effective_from<=p_effective_date AND (a.effective_to IS NULL OR a.effective_to>=p_effective_date)
  UNION ALL
  SELECT 2,'group',a.id,a.operating_mode
  FROM public.attendance_operating_mode_assignments a
  JOIN public.attendance_operating_mode_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  JOIN public.attendance_schedule_group_members gm ON gm.group_id=a.group_id
  JOIN public.attendance_schedule_group_member_decisions md ON md.membership_id=gm.id AND md.decision='approved'
  WHERE a.assignment_scope='group' AND gm.employee_id=p_employee_id
   AND gm.effective_from<=p_effective_date AND (gm.effective_to IS NULL OR gm.effective_to>=p_effective_date)
   AND a.effective_from<=p_effective_date AND (a.effective_to IS NULL OR a.effective_to>=p_effective_date)
  UNION ALL
  SELECT 3,'department',a.id,a.operating_mode
  FROM public.attendance_operating_mode_assignments a
  JOIN public.attendance_operating_mode_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  JOIN employee_org eo ON eo.organisational_unit_id=a.organisational_unit_id
  WHERE a.assignment_scope='department' AND a.effective_from<=p_effective_date
   AND (a.effective_to IS NULL OR a.effective_to>=p_effective_date)
  UNION ALL
  SELECT 4,'university',a.id,a.operating_mode
  FROM public.attendance_operating_mode_assignments a
  JOIN public.attendance_operating_mode_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  WHERE a.assignment_scope='university' AND a.effective_from<=p_effective_date
   AND (a.effective_to IS NULL OR a.effective_to>=p_effective_date)
 ), best AS (SELECT * FROM candidates WHERE priority=(SELECT min(priority) FROM candidates))
 SELECT count(*),CASE WHEN count(*)=1 THEN jsonb_build_object(
  'status','configured','scope',(array_agg(scope))[1],
  'assignment_id',(array_agg(assignment_id))[1]::text,'operating_mode',(array_agg(operating_mode))[1]
 ) ELSE NULL END INTO v_count,v_result FROM best;
 IF v_count=0 THEN RETURN jsonb_build_object('status','not_configured','reason','No approved operating mode is configured for this employee and date.'); END IF;
 IF v_count>1 THEN RETURN jsonb_build_object('status','ambiguous','reason','More than one approved operating mode matches at the same precedence.'); END IF;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_effective_operating_mode(uuid,date) OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.attendance_aggregate_financial_impact_period(p_employee_id uuid,p_period_start date,p_period_end date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_employee public.hr_employees%ROWTYPE; v_day date; v_schedule jsonb; v_mode jsonb; v_schedule_id uuid; v_shifts integer;
 v_run public.attendance_calculation_runs%ROWTYPE; v_decision text; v_expected_events integer; v_custom_events integer; v_pending_custom_events integer; v_actual_impacts integer;
 v_status text:='calculated'; v_reasons text[]:=ARRAY[]::text[]; v_impact_count integer; v_bad_impacts integer; v_unapproved_impacts integer;
 v_currency_count integer; v_currency varchar(3); v_total numeric; v_impact_ids uuid[]:=ARRAY[]::uuid[]; v_run_ids uuid[]:=ARRAY[]::uuid[];
 v_breakdown jsonb:='{}'::jsonb; v_version integer; v_supersedes uuid; v_period_id uuid; v_period_days integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','aggregate_financial_impact_periods')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial period aggregation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start THEN
  RAISE EXCEPTION 'A valid employee and pay-period date range are required.';
 END IF;
 v_period_days:=p_period_end-p_period_start+1;
 IF v_period_days>366 THEN RAISE EXCEPTION 'A financial impact period cannot exceed 366 days.'; END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=p_employee_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'The employee is not available in the HR register.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||p_employee_id::text,0));
 IF EXISTS(
  SELECT 1 FROM public.attendance_financial_impact_periods p
  WHERE p.employee_id=p_employee_id AND daterange(p.period_start,p.period_end,'[]')&&daterange(p_period_start,p_period_end,'[]')
   AND (p.period_start<>p_period_start OR p.period_end<>p_period_end)
 ) THEN RAISE EXCEPTION 'This employee already has an overlapping financial impact period.'; END IF;
 FOR v_day IN SELECT generate_series(p_period_start,p_period_end,interval '1 day')::date LOOP
  IF v_day<v_employee.appointment_date OR (v_employee.separation_date IS NOT NULL AND v_day>v_employee.separation_date) THEN CONTINUE; END IF;
  v_schedule:=public.attendance_resolved_schedule(p_employee_id,v_day);
  IF v_schedule->>'status'<>'assigned' THEN
   v_status:='needs_configuration';v_reasons:=array_append(v_reasons,'No unambiguous approved schedule is assigned on '||v_day::text||'.');CONTINUE;
  END IF;
  v_schedule_id:=(v_schedule->>'schedule_id')::uuid;
  SELECT count(*) INTO v_shifts FROM public.attendance_work_schedules s
  CROSS JOIN LATERAL jsonb_array_elements(s.weekly_pattern) wd(value)
  CROSS JOIN LATERAL jsonb_array_elements(wd.value->'shifts') sh(value)
  WHERE s.id=v_schedule_id AND (wd.value->>'weekday')::integer=extract(isodow FROM v_day)::integer;
  IF v_shifts=0 THEN CONTINUE; END IF;
  v_mode:=public.attendance_effective_operating_mode(p_employee_id,v_day);
  IF v_mode->>'status'<>'configured' THEN
   v_status:='needs_configuration';v_reasons:=array_append(v_reasons,'No unambiguous approved operating mode is configured on '||v_day::text||'.');CONTINUE;
  END IF;
  SELECT r.* INTO v_run FROM public.attendance_calculation_runs r
  WHERE r.employee_id=p_employee_id AND r.attendance_date=v_day
  ORDER BY r.created_at DESC,r.id DESC LIMIT 1;
  IF NOT FOUND THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'No daily Attendance calculation exists for scheduled work date '||v_day::text||'; absence is not inferred.');CONTINUE;
  END IF;
  SELECT d.decision INTO v_decision FROM public.attendance_calculation_decisions d WHERE d.calculation_run_id=v_run.id;
  IF v_decision IS DISTINCT FROM 'approved' THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'The latest daily Attendance calculation is not approved for '||v_day::text||'.');CONTINUE;
  END IF;
  IF v_run.schedule_id IS DISTINCT FROM v_schedule_id
   OR v_run.schedule_assignment_id IS DISTINCT FROM (v_schedule->>'assignment_id')::uuid
   OR v_run.operating_mode_assignment_id IS DISTINCT FROM (v_mode->>'assignment_id')::uuid
   OR v_run.source_mode IS DISTINCT FROM v_mode->>'operating_mode' THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'The approved daily calculation no longer matches the effective schedule or operating mode on '||v_day::text||'.');CONTINUE;
  END IF;
  v_run_ids:=array_append(v_run_ids,v_run.id);
  IF v_run.classification IN('needs_review','needs_configuration','not_assigned','ambiguous_schedule','mode_not_configured','mode_mismatch','rules_not_configured','ambiguous_calendar','partial_leave_requires_review') THEN
   v_status:=CASE WHEN v_run.classification='needs_configuration' OR v_run.classification='not_assigned' OR v_run.classification='ambiguous_schedule' OR v_run.classification='mode_not_configured' OR v_run.classification='rules_not_configured' OR v_run.classification='ambiguous_calendar' THEN 'needs_configuration' ELSE CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END END;
   v_reasons:=array_append(v_reasons,'The daily Attendance calculation requires review or configuration on '||v_day::text||'.');CONTINUE;
  END IF;
  v_expected_events:=CASE v_run.classification WHEN 'full_day_absence' THEN 1 WHEN 'partial_absence' THEN 1 WHEN 'late' THEN 1 WHEN 'early_departure' THEN 1 WHEN 'late_and_early_departure' THEN 2 ELSE 0 END;
  SELECT count(*) FILTER(WHERE d.decision='approved'),count(*) FILTER(WHERE d.decision IS NULL)
  INTO v_custom_events,v_pending_custom_events
  FROM public.attendance_financial_other_events e
  LEFT JOIN public.attendance_financial_other_event_decisions d ON d.other_event_id=e.id
  WHERE e.calculation_run_id=v_run.id;
  IF v_pending_custom_events>0 THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'One or more additional attendance events are awaiting independent approval on '||v_day::text||'.');
  END IF;
  v_expected_events:=v_expected_events+v_custom_events;
  SELECT count(*) INTO v_actual_impacts FROM public.attendance_financial_impacts i WHERE i.calculation_run_id=v_run.id;
  IF v_actual_impacts<v_expected_events THEN
   v_status:='needs_configuration';
   v_reasons:=array_append(v_reasons,'One or more attendance financial events have no calculated policy impact for '||v_day::text||'.');
  ELSIF v_actual_impacts>v_expected_events THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'Unexpected or superseded financial impacts exist for '||v_day::text||'; the period cannot include them automatically.');
  END IF;
 END LOOP;
 SELECT count(*),count(*) FILTER(WHERE i.impact_status<>'calculated' OR i.proposed_amount IS NULL OR i.currency_code IS NULL),
  count(*) FILTER(WHERE d.decision IS DISTINCT FROM 'approved'),
  count(DISTINCT i.currency_code),min(i.currency_code),sum(i.proposed_amount),
  COALESCE(array_agg(i.id ORDER BY i.attendance_date,i.event_type),'{}'::uuid[]),
  COALESCE(jsonb_agg(jsonb_build_object('impact_id',i.id,'calculation_run_id',i.calculation_run_id,'attendance_date',i.attendance_date,'event_type',i.event_type,'quantity',i.quantity,'quantity_unit',i.quantity_unit,'proposed_amount',i.proposed_amount,'currency_code',i.currency_code,'impact_status',i.impact_status,'policy_version_id',i.policy_version_id,'rule_snapshot',i.rule_snapshot,'decision',d.decision) ORDER BY i.attendance_date,i.event_type),'[]'::jsonb)
 INTO v_impact_count,v_bad_impacts,v_unapproved_impacts,v_currency_count,v_currency,v_total,v_impact_ids,v_breakdown
 FROM public.attendance_financial_impacts i
 LEFT JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id
 WHERE i.calculation_run_id=ANY(v_run_ids);
 IF v_bad_impacts>0 THEN
  v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_configuration' END;
  v_reasons:=array_append(v_reasons,'One or more financial event impacts are incomplete or awaiting policy configuration.');
 END IF;
 IF v_unapproved_impacts>0 THEN
  v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
  v_reasons:=array_append(v_reasons,'Every daily financial impact must be independently approved before period aggregation.');
 END IF;
 IF v_currency_count>1 THEN
  v_status:='needs_review';v_reasons:=array_append(v_reasons,'Financial impacts use more than one currency; conversion must be explicitly configured before aggregation.');
 END IF;
 IF v_impact_count=0 AND v_status='calculated' THEN v_status:='no_impact'; END IF;
 IF v_status<>'calculated' THEN v_total:=NULL; END IF;
 IF v_currency_count<>1 THEN v_currency:=NULL; END IF;
 SELECT COALESCE(max(version),0)+1 INTO v_version FROM public.attendance_financial_impact_periods
 WHERE employee_id=p_employee_id AND period_start=p_period_start AND period_end=p_period_end;
 SELECT id INTO v_supersedes FROM public.attendance_financial_impact_periods
 WHERE employee_id=p_employee_id AND period_start=p_period_start AND period_end=p_period_end ORDER BY version DESC LIMIT 1;
 INSERT INTO public.attendance_financial_impact_periods(employee_id,period_start,period_end,version,supersedes_id,period_status,total_amount,currency_code,impact_ids,calculation_run_ids,breakdown,reason,created_by)
 VALUES(p_employee_id,p_period_start,p_period_end,v_version,v_supersedes,v_status,v_total,v_currency,v_impact_ids,v_run_ids,jsonb_build_object('items',v_breakdown),
  CASE WHEN cardinality(v_reasons)=0 THEN 'All scheduled work dates and approved financial impacts are complete.' ELSE array_to_string(v_reasons,' ') END,auth.uid())
 RETURNING id INTO v_period_id;
 RETURN jsonb_build_object('id',v_period_id,'period_status',v_status,'total_amount',v_total,'currency_code',v_currency,'version',v_version,'reason',CASE WHEN cardinality(v_reasons)=0 THEN 'All scheduled work dates and approved financial impacts are complete.' ELSE array_to_string(v_reasons,' ') END);
END $$;
ALTER FUNCTION public.attendance_aggregate_financial_impact_period(uuid,date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_aggregate_financial_impact_period(uuid,date,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_aggregate_financial_impact_period(uuid,date,date) TO authenticated;
