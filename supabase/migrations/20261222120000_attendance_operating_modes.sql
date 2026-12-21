-- Effective-dated Attendance operating mode assignments.
-- No university default is seeded: the resolver reports not_configured until approved.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','manage_modes','Create effective-dated Attendance operating mode assignments'),
 ('attendance','approve_modes','Approve or reject Attendance operating mode assignments')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.attendance_operating_mode_assignments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 assignment_scope text NOT NULL CHECK(assignment_scope IN('university','department','group','employee')),
 organisational_unit_id uuid REFERENCES public.hr_organisational_units(id) ON DELETE RESTRICT,
 group_id uuid REFERENCES public.attendance_schedule_groups(id) ON DELETE RESTRICT,
 employee_id uuid REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 operating_mode text NOT NULL CHECK(operating_mode IN('manual','biometric')),
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 change_reason text CHECK(change_reason IS NULL OR length(change_reason)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(
  (assignment_scope='university' AND organisational_unit_id IS NULL AND group_id IS NULL AND employee_id IS NULL)
  OR (assignment_scope='department' AND organisational_unit_id IS NOT NULL AND group_id IS NULL AND employee_id IS NULL)
  OR (assignment_scope='group' AND organisational_unit_id IS NULL AND group_id IS NOT NULL AND employee_id IS NULL)
  OR (assignment_scope='employee' AND organisational_unit_id IS NULL AND group_id IS NULL AND employee_id IS NOT NULL)
 )
);
CREATE INDEX attendance_operating_mode_assignments_period_idx
 ON public.attendance_operating_mode_assignments(assignment_scope,organisational_unit_id,group_id,employee_id,effective_from,effective_to);
CREATE TABLE public.attendance_operating_mode_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 assignment_id uuid NOT NULL UNIQUE REFERENCES public.attendance_operating_mode_assignments(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.attendance_operating_mode_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_operating_mode_assignments FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_operating_mode_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_operating_mode_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.attendance_operating_mode_assignments,public.attendance_operating_mode_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.attendance_operating_mode_assignments,public.attendance_operating_mode_decisions TO authenticated;
CREATE POLICY attendance_operating_modes_select ON public.attendance_operating_mode_assignments
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_operating_modes_insert ON public.attendance_operating_mode_assignments
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_modes') AND created_by=auth.uid());
CREATE POLICY attendance_operating_mode_decisions_select ON public.attendance_operating_mode_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_operating_mode_decisions_insert ON public.attendance_operating_mode_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_modes') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_operating_mode_assignment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE; v_unit public.hr_organisational_units%ROWTYPE; v_group public.attendance_schedule_groups%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_modes')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance mode management and HR access are required.' USING ERRCODE='42501';
 END IF;
 IF NEW.assignment_scope='employee' THEN
  SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
  IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from
   OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
   RAISE EXCEPTION 'Employee mode dates must fall within the employment period.';
  END IF;
 ELSIF NEW.assignment_scope='department' THEN
  SELECT * INTO v_unit FROM public.hr_organisational_units WHERE id=NEW.organisational_unit_id AND is_active;
  IF NOT FOUND OR v_unit.effective_from>NEW.effective_from
   OR (v_unit.effective_to IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_unit.effective_to)) THEN
   RAISE EXCEPTION 'Department must be active throughout the mode assignment period.';
  END IF;
 ELSIF NEW.assignment_scope='group' THEN
  SELECT * INTO v_group FROM public.attendance_schedule_groups WHERE id=NEW.group_id AND is_active;
  IF NOT FOUND THEN RAISE EXCEPTION 'An active Attendance group is required.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_operating_mode_assignment() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_operating_mode_assignment() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_operating_mode_assignment_validate BEFORE INSERT ON public.attendance_operating_mode_assignments
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_operating_mode_assignment();

CREATE OR REPLACE FUNCTION private.validate_attendance_operating_mode_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_operating_mode_assignments%ROWTYPE; v_lock_key text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_modes') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to approve Attendance operating mode changes.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_assignment FROM public.attendance_operating_mode_assignments WHERE id=NEW.assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Operating mode assignment not found.'; END IF;
 IF v_assignment.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The mode change creator cannot approve or reject their own change.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_operating_mode_decisions WHERE assignment_id=NEW.assignment_id) THEN
  RAISE EXCEPTION 'This operating mode change has already been decided.';
 END IF;
 IF NEW.decision='approved' THEN
  v_lock_key:=v_assignment.assignment_scope||':'||COALESCE(v_assignment.employee_id::text,v_assignment.group_id::text,v_assignment.organisational_unit_id::text,'university');
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_lock_key,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_operating_mode_assignments a
   JOIN public.attendance_operating_mode_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   WHERE a.id<>v_assignment.id AND a.assignment_scope=v_assignment.assignment_scope
    AND a.employee_id IS NOT DISTINCT FROM v_assignment.employee_id
    AND a.group_id IS NOT DISTINCT FROM v_assignment.group_id
    AND a.organisational_unit_id IS NOT DISTINCT FROM v_assignment.organisational_unit_id
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'This target already has an overlapping approved operating mode period.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_operating_mode_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_operating_mode_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_operating_mode_decision_validate BEFORE INSERT ON public.attendance_operating_mode_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_operating_mode_decision();

CREATE TRIGGER attendance_operating_mode_assignments_append_only BEFORE UPDATE OR DELETE ON public.attendance_operating_mode_assignments
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_shared_schedule_history_mutation();
CREATE TRIGGER attendance_operating_mode_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_operating_mode_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_shared_schedule_history_mutation();
CREATE TRIGGER attendance_operating_mode_assignments_audit AFTER INSERT ON public.attendance_operating_mode_assignments
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_operating_mode_decisions_audit AFTER INSERT ON public.attendance_operating_mode_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

-- Resolve the most specific approved mode. Missing and conflicting settings are explicit.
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
 IF NOT FOUND OR v_employee.archived_at IS NOT NULL OR v_employee.appointment_date>p_effective_date
  OR (v_employee.separation_date IS NOT NULL AND v_employee.separation_date<p_effective_date) THEN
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
REVOKE ALL ON FUNCTION public.attendance_effective_operating_mode(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_effective_operating_mode(uuid,date) TO authenticated;
