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
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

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
REVOKE ALL ON FUNCTION public.attendance_resolved_schedule(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_resolved_schedule(uuid,date) TO authenticated;

-- Shared assignments use the same explicit overlap policy as individual assignments.
CREATE OR REPLACE FUNCTION private.validate_attendance_shared_schedule_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_shared_schedule_assignments%ROWTYPE; v_policy jsonb; v_allow boolean;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_assignments') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide shared schedule assignments.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_assignment FROM public.attendance_shared_schedule_assignments WHERE id=NEW.assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Shared schedule assignment not found.'; END IF;
 IF v_assignment.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The assignment creator cannot approve or reject their own assignment.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_shared_schedule_assignment_decisions WHERE assignment_id=NEW.assignment_id) THEN
  RAISE EXCEPTION 'This shared schedule assignment has already been decided.';
 END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
   v_assignment.assignment_scope||':'||COALESCE(v_assignment.group_id::text,v_assignment.organisational_unit_id::text),0));
  SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
  WHERE s.setting_key='attendance.options' AND s.status IN('active','superseded') AND s.value_type='json'
   AND s.effective_from<=v_assignment.effective_from
   AND ((v_assignment.effective_to IS NULL AND s.effective_to IS NULL) OR
    (v_assignment.effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=v_assignment.effective_to)))
  ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
  v_allow:=CASE WHEN jsonb_typeof(v_policy->'allow_overlapping_schedule_assignments')='boolean'
   THEN (v_policy->>'allow_overlapping_schedule_assignments')::boolean ELSE NULL END;
  IF v_allow IS NULL THEN RAISE EXCEPTION 'The approved Attendance policy must explicitly configure shared schedule overlap handling.'; END IF;
  IF NOT v_allow AND EXISTS(
   SELECT 1 FROM public.attendance_shared_schedule_assignments a
   JOIN public.attendance_shared_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   WHERE a.id<>v_assignment.id AND a.assignment_scope=v_assignment.assignment_scope
    AND a.group_id IS NOT DISTINCT FROM v_assignment.group_id
    AND a.organisational_unit_id IS NOT DISTINCT FROM v_assignment.organisational_unit_id
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'This shared target already has an overlapping approved schedule assignment.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_shared_schedule_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_shared_schedule_decision() FROM PUBLIC,anon,authenticated,service_role;

-- Preview the employees affected by a proposed department/group assignment before submission.
CREATE OR REPLACE FUNCTION public.attendance_schedule_assignment_preview(p_scope text,p_target_id uuid,p_effective_date date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments')
  OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance assignment management and HR employee access are required.' USING ERRCODE='42501';
 END IF;
 IF p_scope NOT IN('department','group') OR p_target_id IS NULL OR p_effective_date IS NULL THEN
  RAISE EXCEPTION 'A valid assignment scope, target and effective date are required.';
 END IF;
 WITH eligible AS (
  SELECT e.id,e.employee_number,e.full_name,e.appointment_date,e.separation_date
  FROM public.hr_employees e
  WHERE e.archived_at IS NULL AND e.appointment_date<=p_effective_date
   AND (e.separation_date IS NULL OR e.separation_date>=p_effective_date)
   AND (
    (p_scope='group' AND EXISTS(
      SELECT 1 FROM public.attendance_schedule_group_members gm
      JOIN public.attendance_schedule_group_member_decisions md ON md.membership_id=gm.id AND md.decision='approved'
      WHERE gm.group_id=p_target_id AND gm.employee_id=e.id AND gm.effective_from<=p_effective_date
       AND (gm.effective_to IS NULL OR gm.effective_to>=p_effective_date)
    ))
    OR
    (p_scope='department' AND EXISTS(
      SELECT 1 FROM (
       SELECT DISTINCT ON (a.employee_id) a.organisational_unit_id
       FROM public.hr_employee_assignments a
       WHERE a.employee_id=e.id AND a.effective_from<=p_effective_date
       ORDER BY a.employee_id,a.effective_from DESC,a.created_at DESC
      ) latest
      JOIN public.hr_organisational_units u ON u.id=latest.organisational_unit_id
      WHERE u.id=p_target_id AND u.is_active AND u.effective_from<=p_effective_date
       AND (u.effective_to IS NULL OR u.effective_to>=p_effective_date)
    ))
   )
 ), enriched AS (
  SELECT e.*,
   EXISTS(SELECT 1 FROM public.attendance_schedule_assignments a
    JOIN public.attendance_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
    WHERE a.employee_id=e.id AND a.effective_from<=p_effective_date
     AND (a.effective_to IS NULL OR a.effective_to>=p_effective_date)) AS has_individual_override
  FROM eligible e
 )
 SELECT jsonb_build_object('count',count(*),'employees',COALESCE(jsonb_agg(jsonb_build_object(
  'id',id,'employee_number',employee_number,'full_name',full_name,
  'appointment_date',appointment_date,'separation_date',separation_date,
  'has_individual_override',has_individual_override
 ) ORDER BY employee_number),'[]'::jsonb))
 INTO v_result FROM enriched;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_schedule_assignment_preview(text,uuid,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_schedule_assignment_preview(text,uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_schedule_assignment_preview(text,uuid,date) TO authenticated;
