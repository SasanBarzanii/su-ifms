-- A reviewed no-impact period is a valid, independently approvable result.
-- This is needed when a corrected period must replace an earlier Payroll handoff with zero impact.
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
 IF NEW.decision='approved' THEN
  IF v_period.period_status='calculated' AND (
   cardinality(v_period.impact_ids)<1 OR cardinality(v_period.impact_ids)<>v_period.impact_count
   OR v_period.total_amount IS NULL OR v_period.currency_code IS NULL
  ) THEN RAISE EXCEPTION 'A calculated period must contain fully resolved impacts, a total and one currency.'; END IF;
  IF v_period.period_status='no_impact' AND (
   cardinality(v_period.impact_ids)<>0 OR cardinality(v_period.impact_ids)<>0
   OR v_period.total_amount IS NOT NULL OR v_period.currency_code IS NOT NULL
  ) THEN RAISE EXCEPTION 'A no-impact period must contain no financial impacts, total or currency.'; END IF;
  IF v_period.period_status NOT IN('calculated','no_impact') THEN
   RAISE EXCEPTION 'Only a fully calculated or reviewed no-impact period can be approved.';
  END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_impact_period_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_impact_period_decision() FROM PUBLIC,anon,authenticated,service_role;
