-- Require explicit Attendance visibility and, for employee-linked workflows, HR visibility.
CREATE OR REPLACE FUNCTION private.require_attendance_financial_workflow_access()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') THEN
  RAISE EXCEPTION 'Attendance view permission is required for financial policy workflows.' USING ERRCODE='42501';
 END IF;
 IF TG_TABLE_NAME IN(
  'attendance_employee_financial_classifications',
  'attendance_employee_financial_classification_decisions',
  'attendance_financial_other_events',
  'attendance_financial_other_event_decisions',
  'attendance_financial_impact_decisions'
 ) AND NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'HR employee view permission is required for this Attendance financial workflow.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.require_attendance_financial_workflow_access() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.require_attendance_financial_workflow_access() FROM PUBLIC,anon,authenticated,service_role;

CREATE TRIGGER attendance_financial_access_guard BEFORE INSERT ON public.attendance_financial_classification_values
 FOR EACH ROW EXECUTE FUNCTION private.require_attendance_financial_workflow_access();
CREATE TRIGGER attendance_financial_access_guard BEFORE INSERT ON public.attendance_financial_classification_value_decisions
 FOR EACH ROW EXECUTE FUNCTION private.require_attendance_financial_workflow_access();
CREATE TRIGGER attendance_financial_access_guard BEFORE INSERT ON public.attendance_employee_financial_classifications
 FOR EACH ROW EXECUTE FUNCTION private.require_attendance_financial_workflow_access();
CREATE TRIGGER attendance_financial_access_guard BEFORE INSERT ON public.attendance_employee_financial_classification_decisions
 FOR EACH ROW EXECUTE FUNCTION private.require_attendance_financial_workflow_access();
CREATE TRIGGER attendance_financial_access_guard BEFORE INSERT ON public.attendance_financial_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.require_attendance_financial_workflow_access();
CREATE TRIGGER attendance_financial_access_guard BEFORE INSERT ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.require_attendance_financial_workflow_access();
CREATE TRIGGER attendance_financial_access_guard BEFORE INSERT ON public.attendance_financial_other_events
 FOR EACH ROW EXECUTE FUNCTION private.require_attendance_financial_workflow_access();
CREATE TRIGGER attendance_financial_access_guard BEFORE INSERT ON public.attendance_financial_other_event_decisions
 FOR EACH ROW EXECUTE FUNCTION private.require_attendance_financial_workflow_access();
CREATE TRIGGER attendance_financial_access_guard BEFORE INSERT ON public.attendance_financial_impact_decisions
 FOR EACH ROW EXECUTE FUNCTION private.require_attendance_financial_workflow_access();

DROP POLICY attendance_financial_classification_values_insert ON public.attendance_financial_classification_values;
CREATE POLICY attendance_financial_classification_values_insert ON public.attendance_financial_classification_values
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','view') AND public.has_permission('attendance','manage_financial_classifications') AND public.has_permission('hr','view') AND created_by=auth.uid());

DROP POLICY attendance_financial_classification_value_decisions_insert ON public.attendance_financial_classification_value_decisions;
CREATE POLICY attendance_financial_classification_value_decisions_insert ON public.attendance_financial_classification_value_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','view') AND public.has_permission('attendance','approve_financial_classifications') AND decided_by=auth.uid());

DROP POLICY attendance_employee_financial_classifications_insert ON public.attendance_employee_financial_classifications;
CREATE POLICY attendance_employee_financial_classifications_insert ON public.attendance_employee_financial_classifications
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','view') AND public.has_permission('attendance','manage_financial_classifications') AND public.has_permission('hr','view') AND created_by=auth.uid());

DROP POLICY attendance_employee_financial_classification_decisions_insert ON public.attendance_employee_financial_classification_decisions;
CREATE POLICY attendance_employee_financial_classification_decisions_insert ON public.attendance_employee_financial_classification_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','view') AND public.has_permission('attendance','approve_financial_classifications') AND public.has_permission('hr','view') AND decided_by=auth.uid());

DROP POLICY attendance_financial_policy_versions_insert ON public.attendance_financial_policy_versions;
CREATE POLICY attendance_financial_policy_versions_insert ON public.attendance_financial_policy_versions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','view') AND public.has_permission('attendance','manage_financial_policies') AND created_by=auth.uid());

DROP POLICY attendance_financial_policy_decisions_insert ON public.attendance_financial_policy_decisions;
CREATE POLICY attendance_financial_policy_decisions_insert ON public.attendance_financial_policy_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','view') AND public.has_permission('attendance','approve_financial_policies') AND decided_by=auth.uid());

DROP POLICY attendance_financial_other_events_insert ON public.attendance_financial_other_events;
CREATE POLICY attendance_financial_other_events_insert ON public.attendance_financial_other_events
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','view') AND public.has_permission('attendance','manage_financial_events') AND public.has_permission('hr','view') AND created_by=auth.uid());

DROP POLICY attendance_financial_other_event_decisions_insert ON public.attendance_financial_other_event_decisions;
CREATE POLICY attendance_financial_other_event_decisions_insert ON public.attendance_financial_other_event_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','view') AND public.has_permission('attendance','approve_financial_events') AND public.has_permission('hr','view') AND decided_by=auth.uid());

DROP POLICY attendance_financial_impact_decisions_insert ON public.attendance_financial_impact_decisions;
CREATE POLICY attendance_financial_impact_decisions_insert ON public.attendance_financial_impact_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','view') AND public.has_permission('attendance','approve_financial_impacts') AND public.has_permission('hr','view') AND decided_by=auth.uid());
