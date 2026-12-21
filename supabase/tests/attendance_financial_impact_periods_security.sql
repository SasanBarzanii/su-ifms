\set ON_ERROR_STOP on
BEGIN;
DO $attendance_financial_impact_periods$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_financial_impact_periods'::regclass AND tgname='attendance_financial_impact_periods_audit' AND tgfoid='private.audit_attendance_record()'::regprocedure)
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_financial_impact_period_decisions'::regclass AND tgname='attendance_financial_impact_period_decisions_audit' AND tgfoid='private.audit_attendance_record()'::regprocedure) THEN
  RAISE EXCEPTION 'Financial impact period records and decisions must use the Attendance audit recorder';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_financial_impact_periods'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_financial_impact_period_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'Financial impact period records and decisions must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_financial_impact_periods','INSERT')
  OR has_table_privilege('authenticated','public.attendance_financial_impact_periods','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_financial_impact_periods','DELETE')
  OR has_table_privilege('authenticated','public.attendance_financial_impact_period_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_financial_impact_period_decisions','DELETE') THEN
  RAISE EXCEPTION 'Period summaries and decisions must be append-only and written through controlled workflows';
 END IF;
 IF NOT has_function_privilege('authenticated','public.attendance_aggregate_financial_impact_period(uuid,date,date)','EXECUTE')
  OR has_function_privilege('anon','public.attendance_aggregate_financial_impact_period(uuid,date,date)','EXECUTE') THEN
  RAISE EXCEPTION 'Period aggregation must be restricted to authenticated authorized users';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_impact_period_decision()'::regprocedure) INTO def;
 IF position('no_impact' in def)=0 OR position('cardinality(v_period.impact_ids)<>0' in def)=0 THEN
  RAISE EXCEPTION 'A reviewed no-impact period must be independently approvable with no monetary total';
 END IF;
 SELECT pg_get_functiondef('public.attendance_aggregate_financial_impact_period(uuid,date,date)'::regprocedure) INTO def;
 IF position('aggregate_financial_impact_periods' in def)=0
  OR position('attendance_resolved_schedule' in def)=0
  OR position('attendance_effective_operating_mode' in def)=0
  OR position('schedule_assignment_id' in def)=0
  OR position('operating_mode_assignment_id' in def)=0
  OR position('v_run_ids' in def)=0
  OR position('additional attendance events are awaiting' in def)=0
  OR position('Unexpected or superseded financial impacts' in def)=0
  OR position('No daily Attendance calculation exists' in def)=0
  OR position('absence is not inferred' in def)=0
  OR position('attendance_calculation_decisions' in def)=0
  OR position('attendance_financial_impact_decisions' in def)=0
  OR position('decision IS DISTINCT FROM' in def)=0
  OR position('more than one currency' in def)=0
  OR position('jsonb_build_object(''items'',v_breakdown)' in def)=0
  OR position('overlapping financial impact period' in def)=0
  OR position('attendance-financial-period:' in def)=0 THEN
  RAISE EXCEPTION 'Period aggregation must require approved daily evidence, approved financial impacts, non-overlapping periods and one currency';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_impact_period_decision()'::regprocedure) INTO def;
 IF position('approve_financial_impact_periods' in def)=0 OR position('created_by=NEW.decided_by' in def)=0
  OR position('period_status' in def)=0 THEN
  RAISE EXCEPTION 'Pay-period approval must require a separate authorized approver and a complete calculated period';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_rule(jsonb)'::regprocedure) INTO def;
 IF position('rounding_scale' in def)=0 OR position('rounding_method' in def)=0 THEN
  RAISE EXCEPTION 'Every configured financial event rule must define its rounding settings';
 END IF;
 SELECT pg_get_functiondef('private.round_attendance_financial_impact()'::regprocedure) INTO def;
 IF position('rounding_scale' in def)=0 OR position('half_up' in def)=0 OR position('ceiling' in def)=0 OR position('unrounded_amount' in def)=0 OR position('NEW.breakdown' in def)=0 THEN
  RAISE EXCEPTION 'Calculated financial impacts must apply their configured rounding rule';
 END IF;
 SELECT pg_get_functiondef('public.attendance_resolved_schedule(uuid,date)'::regprocedure) INTO def;
 IF position('archived_at IS NOT NULL AND v_employee.separation_date IS NULL' in def)=0 THEN
  RAISE EXCEPTION 'Archived employee history must require a recorded separation date when no current employment record is active';
 END IF;
 SELECT pg_get_functiondef('public.attendance_effective_operating_mode(uuid,date)'::regprocedure) INTO def;
 IF position('archived_at IS NOT NULL AND v_employee.separation_date IS NULL' in def)=0 THEN
  RAISE EXCEPTION 'Archived operating-mode history must require a recorded separation date';
 END IF;
 SELECT pg_get_functiondef('public.attendance_resolved_schedule(uuid,date)'::regprocedure) INTO def;
 IF position('attendance_schedule_group_member_decisions' in def)=0
  OR position('md.decision=''approved''' in def)=0
  OR position('u.is_active' in def)=0
  OR position('u.effective_from' in def)=0
  OR position('u.effective_to' in def)=0 THEN
  RAISE EXCEPTION 'Historical schedule resolution must require approved group membership and an effective HR organisational unit';
 END IF;
END
$attendance_financial_impact_periods$;
ROLLBACK;
