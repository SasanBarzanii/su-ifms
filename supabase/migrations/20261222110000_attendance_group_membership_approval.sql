-- Group membership is a controlled assignment and requires independent approval.
CREATE TABLE public.attendance_schedule_group_member_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 membership_id uuid NOT NULL UNIQUE REFERENCES public.attendance_schedule_group_members(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.attendance_schedule_group_member_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_schedule_group_member_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.attendance_schedule_group_member_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.attendance_schedule_group_member_decisions TO authenticated;
CREATE POLICY attendance_group_member_decisions_select ON public.attendance_schedule_group_member_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_group_member_decisions_insert ON public.attendance_schedule_group_member_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_assignments') AND decided_by=auth.uid());
CREATE OR REPLACE FUNCTION private.validate_attendance_group_member_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_member public.attendance_schedule_group_members%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_assignments') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide group membership.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_member FROM public.attendance_schedule_group_members WHERE id=NEW.membership_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Group membership not found.'; END IF;
 IF v_member.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The membership creator cannot approve or reject their own request.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_schedule_group_member_decisions WHERE membership_id=NEW.membership_id) THEN
  RAISE EXCEPTION 'This group membership has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_group_member_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_group_member_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_group_member_decision_validate BEFORE INSERT ON public.attendance_schedule_group_member_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_group_member_decision();
CREATE TRIGGER attendance_group_member_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_group_member_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_shared_schedule_history_mutation();
CREATE TRIGGER attendance_group_member_decisions_audit AFTER INSERT ON public.attendance_schedule_group_member_decisions
 FOR EACH ROW EXECUTE FUNCTION public.audit_hr_record();

-- Only independently approved group memberships participate in schedule resolution.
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
 IF NOT FOUND OR v_employee.archived_at IS NOT NULL OR v_employee.appointment_date>p_attendance_date OR (v_employee.separation_date IS NOT NULL AND v_employee.separation_date<p_attendance_date) THEN
  RETURN jsonb_build_object('status','not_assigned','reason','Employee is not employed on the requested date.');
 END IF;
 WITH employee_org AS (
  SELECT DISTINCT ON (a.employee_id) a.organisational_unit_id
  FROM public.hr_employee_assignments a
  WHERE a.employee_id=p_employee_id AND a.effective_from<=p_attendance_date
  ORDER BY a.employee_id,a.effective_from DESC,a.created_at DESC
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
REVOKE ALL ON FUNCTION public.attendance_resolved_schedule(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_resolved_schedule(uuid,date) TO authenticated;
