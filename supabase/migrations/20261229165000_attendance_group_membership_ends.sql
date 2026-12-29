-- End an approved open-ended group membership through an independently
-- approved future event. Preserve the original request, approval and dates.
ALTER TABLE public.attendance_schedule_group_members
 ADD COLUMN ends_membership_id uuid REFERENCES public.attendance_schedule_group_members(id) ON DELETE RESTRICT,
 ADD CHECK (ends_membership_id IS NULL OR (ends_membership_id<>id AND effective_to IS NULL));
CREATE INDEX attendance_group_membership_ends_idx ON public.attendance_schedule_group_members(ends_membership_id) WHERE ends_membership_id IS NOT NULL;

CREATE FUNCTION private.attendance_group_member_end_on(p_id uuid)
RETURNS date LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT min(m.effective_from) FROM public.attendance_schedule_group_members m
 JOIN public.attendance_schedule_group_member_decisions d ON d.membership_id=m.id AND d.decision='approved'
 WHERE m.ends_membership_id=p_id
$$;
CREATE FUNCTION private.attendance_group_member_effective(p_id uuid,p_day date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT EXISTS(SELECT 1 FROM public.attendance_schedule_group_members m
  JOIN public.attendance_schedule_group_member_decisions d ON d.membership_id=m.id AND d.decision='approved'
  WHERE m.id=p_id AND m.ends_membership_id IS NULL AND m.effective_from<=p_day
   AND (m.effective_to IS NULL OR m.effective_to>=p_day)
   AND (private.attendance_group_member_end_on(m.id) IS NULL OR private.attendance_group_member_end_on(m.id)>p_day))
$$;
CREATE FUNCTION private.attendance_group_has_member(p_group uuid,p_employee uuid,p_day date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT EXISTS(SELECT 1 FROM public.attendance_schedule_group_members m
 WHERE m.group_id=p_group AND m.employee_id=p_employee AND private.attendance_group_member_effective(m.id,p_day))
$$;
REVOKE ALL ON FUNCTION private.attendance_group_member_end_on(uuid),private.attendance_group_member_effective(uuid,date),private.attendance_group_has_member(uuid,uuid,date) FROM PUBLIC,anon,authenticated,service_role;

-- An approved membership ending, a daily record and a calculation approval
-- share a real employee-row fence, including snapshot-isolated transactions.
CREATE TABLE private.attendance_group_membership_fences (
 employee_id uuid PRIMARY KEY REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 touched_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE private.attendance_group_membership_fences ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.attendance_group_membership_fences FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.attendance_group_membership_fences FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.bump_attendance_group_membership_fence(p_employee uuid)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
 INSERT INTO private.attendance_group_membership_fences(employee_id) VALUES(p_employee)
 ON CONFLICT(employee_id) DO UPDATE SET touched_at=clock_timestamp()
$$;
REVOKE ALL ON FUNCTION private.bump_attendance_group_membership_fence(uuid) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.validate_attendance_membership_end(p_member public.attendance_schedule_group_members)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF p_member.effective_from<=CURRENT_DATE OR p_member.effective_to IS NOT NULL OR NOT EXISTS (
  SELECT 1 FROM public.attendance_schedule_group_members old_member
  JOIN public.attendance_schedule_group_member_decisions d ON d.membership_id=old_member.id AND d.decision='approved'
  WHERE old_member.id=p_member.ends_membership_id AND old_member.group_id=p_member.group_id
   AND old_member.employee_id=p_member.employee_id AND old_member.ends_membership_id IS NULL
   AND old_member.effective_to IS NULL AND old_member.effective_from<p_member.effective_from
 ) OR private.attendance_group_member_end_on(p_member.ends_membership_id) IS NOT NULL THEN
  RAISE EXCEPTION 'Choose a future end date for an approved open-ended membership for the same employee and group.' USING ERRCODE='23514';
 END IF;
END $$;
REVOKE ALL ON FUNCTION private.validate_attendance_membership_end(public.attendance_schedule_group_members) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_group_member()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE; v_group public.attendance_schedule_groups%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance group membership and HR employee access are required.' USING ERRCODE='42501';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(NEW.group_id::text||':'||NEW.employee_id::text,0));
 PERFORM private.bump_attendance_group_membership_fence(NEW.employee_id);
 SELECT * INTO v_group FROM public.attendance_schedule_groups WHERE id=NEW.group_id AND is_active;
 IF NOT FOUND THEN RAISE EXCEPTION 'An active Attendance group is required.'; END IF;
 IF NEW.ends_membership_id IS NOT NULL THEN
  PERFORM private.validate_attendance_membership_end(NEW);
  IF EXISTS(SELECT 1 FROM public.attendance_schedule_group_members ending
   LEFT JOIN public.attendance_schedule_group_member_decisions d ON d.membership_id=ending.id
   WHERE ending.ends_membership_id=NEW.ends_membership_id AND d.decision IS DISTINCT FROM 'rejected') THEN
   RAISE EXCEPTION 'A pending or approved end request already exists for this membership.' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
 END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_schedule_group_members m
  WHERE m.group_id=NEW.group_id AND m.employee_id=NEW.employee_id AND m.ends_membership_id IS NULL
   AND m.effective_from<=COALESCE(NEW.effective_to,'infinity'::date)
   AND COALESCE(LEAST(m.effective_to,private.attendance_group_member_end_on(m.id)-1),'infinity'::date)>=NEW.effective_from
   AND NOT EXISTS(SELECT 1 FROM public.attendance_schedule_group_member_decisions d WHERE d.membership_id=m.id AND d.decision='rejected')) THEN
  RAISE EXCEPTION 'This employee already has an overlapping membership period in the selected group.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR
  (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Group membership dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;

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
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_member.group_id::text||':'||v_member.employee_id::text,0));
 PERFORM private.bump_attendance_group_membership_fence(v_member.employee_id);
 IF NEW.decision='approved' AND v_member.ends_membership_id IS NOT NULL THEN
  PERFORM private.validate_attendance_membership_end(v_member);
  IF EXISTS (SELECT 1 FROM public.attendance_daily_records r
    JOIN public.attendance_shared_schedule_assignments a ON a.id=r.resolved_assignment_id
    WHERE r.employee_id=v_member.employee_id AND r.attendance_date>=v_member.effective_from
     AND r.resolved_schedule_scope='group' AND a.group_id=v_member.group_id)
   OR EXISTS (SELECT 1 FROM public.attendance_calculation_runs r
    JOIN public.attendance_calculation_decisions d ON d.calculation_run_id=r.id AND d.decision='approved'
    WHERE r.employee_id=v_member.employee_id AND r.attendance_date>=v_member.effective_from AND (
     (r.schedule_assignment_scope='group' AND EXISTS (SELECT 1 FROM public.attendance_shared_schedule_assignments a
      WHERE a.id=r.schedule_assignment_id AND a.group_id=v_member.group_id)) OR
     EXISTS (SELECT 1 FROM public.attendance_operating_mode_assignments a WHERE a.id=r.operating_mode_assignment_id
      AND a.assignment_scope='group' AND a.group_id=v_member.group_id))) THEN
   RAISE EXCEPTION 'Recorded attendance already depends on this membership in the requested end period; choose a later date.' USING ERRCODE='23514';
  END IF;
 END IF;
 IF NEW.decision='approved' AND v_member.ends_membership_id IS NULL AND EXISTS(
  SELECT 1 FROM public.attendance_schedule_group_members m
  JOIN public.attendance_schedule_group_member_decisions d ON d.membership_id=m.id AND d.decision='approved'
  WHERE m.id<>v_member.id AND m.group_id=v_member.group_id AND m.employee_id=v_member.employee_id AND m.ends_membership_id IS NULL
   AND m.effective_from<=COALESCE(v_member.effective_to,'infinity'::date)
   AND COALESCE(LEAST(m.effective_to,private.attendance_group_member_end_on(m.id)-1),'infinity'::date)>=v_member.effective_from
 ) THEN RAISE EXCEPTION 'This employee already has an overlapping approved group membership.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_schedule_group_member_decisions WHERE membership_id=NEW.membership_id) THEN
  RAISE EXCEPTION 'This group membership has already been decided.';
 END IF;
 RETURN NEW;
END $$;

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
  WHERE a.employee_id=p_employee_id AND NOT private.attendance_schedule_replaced('individual',a.id,p_attendance_date) AND a.effective_from<=p_attendance_date AND (a.effective_to IS NULL OR a.effective_to>=p_attendance_date)
  UNION ALL
  SELECT 2,'group',a.id,a.schedule_id
  FROM public.attendance_shared_schedule_assignments a
  JOIN public.attendance_shared_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  JOIN public.attendance_schedule_group_members gm ON gm.group_id=a.group_id
  JOIN public.attendance_schedule_group_member_decisions md ON md.membership_id=gm.id AND md.decision='approved'
  WHERE a.assignment_scope='group' AND NOT private.attendance_schedule_replaced('shared',a.id,p_attendance_date) AND gm.employee_id=p_employee_id
   AND private.attendance_group_member_effective(gm.id,p_attendance_date)
   AND a.effective_from<=p_attendance_date AND (a.effective_to IS NULL OR a.effective_to>=p_attendance_date)
  UNION ALL
  SELECT 3,'department',a.id,a.schedule_id
  FROM public.attendance_shared_schedule_assignments a
  JOIN public.attendance_shared_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  JOIN employee_org eo ON eo.organisational_unit_id=a.organisational_unit_id
  WHERE a.assignment_scope='department' AND NOT private.attendance_schedule_replaced('shared',a.id,p_attendance_date) AND a.effective_from<=p_attendance_date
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
 ), operative_modes AS MATERIALIZED (
  SELECT a.* FROM public.attendance_operating_mode_assignments a
  JOIN public.attendance_operating_mode_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  WHERE a.effective_from<=p_effective_date AND (a.effective_to IS NULL OR a.effective_to>=p_effective_date)
   AND NOT EXISTS (SELECT 1 FROM public.attendance_operating_mode_decisions successor
    JOIN public.attendance_operating_mode_assignments following_mode ON following_mode.id=successor.assignment_id
    WHERE successor.supersedes_assignment_id=a.id AND successor.decision='approved'
     AND following_mode.effective_from<=p_effective_date)
 ), candidates AS (
  SELECT 1 AS priority,'employee'::text AS scope,a.id AS assignment_id,a.operating_mode
  FROM operative_modes a
  WHERE a.assignment_scope='employee' AND a.employee_id=p_employee_id
   AND a.effective_from<=p_effective_date AND (a.effective_to IS NULL OR a.effective_to>=p_effective_date)
  UNION ALL
  SELECT 2,'group',a.id,a.operating_mode
  FROM operative_modes a
  JOIN public.attendance_schedule_group_members gm ON gm.group_id=a.group_id
  JOIN public.attendance_schedule_group_member_decisions md ON md.membership_id=gm.id AND md.decision='approved'
  WHERE a.assignment_scope='group' AND gm.employee_id=p_employee_id
   AND private.attendance_group_member_effective(gm.id,p_effective_date)
   AND a.effective_from<=p_effective_date AND (a.effective_to IS NULL OR a.effective_to>=p_effective_date)
  UNION ALL
  SELECT 3,'department',a.id,a.operating_mode
  FROM operative_modes a
  JOIN employee_org eo ON eo.organisational_unit_id=a.organisational_unit_id
  WHERE a.assignment_scope='department' AND a.effective_from<=p_effective_date
   AND (a.effective_to IS NULL OR a.effective_to>=p_effective_date)
  UNION ALL
  SELECT 4,'university',a.id,a.operating_mode
  FROM operative_modes a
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
      WHERE gm.group_id=p_target_id AND gm.employee_id=e.id AND private.attendance_group_member_effective(gm.id,p_effective_date)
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
    WHERE a.employee_id=e.id AND NOT private.attendance_schedule_replaced('individual',a.id,p_effective_date) AND a.effective_from<=p_effective_date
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

CREATE OR REPLACE FUNCTION private.validate_attendance_calculation_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_run public.attendance_calculation_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_calculations') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance calculation approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_run FROM public.attendance_calculation_runs WHERE id=NEW.calculation_run_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Attendance calculation run was not found.'; END IF;
 IF v_run.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The calculation creator cannot approve their own calculation.'; END IF;
 IF NEW.decision='approved' AND v_run.classification IN('not_assigned','ambiguous_schedule','mode_not_configured','mode_mismatch','rules_not_configured','needs_review','needs_configuration','ambiguous_calendar','partial_leave_requires_review','unclassified') THEN
  RAISE EXCEPTION 'A calculation requiring configuration or review cannot be approved.';
 END IF;
 IF NEW.decision='approved' AND v_run.operating_mode_assignment_id IS NOT NULL THEN
  PERFORM private.bump_attendance_mode_successor_fence(v_run.operating_mode_assignment_id);
  IF EXISTS (SELECT 1 FROM public.attendance_operating_mode_decisions successor
    JOIN public.attendance_operating_mode_assignments following_mode ON following_mode.id=successor.assignment_id
    WHERE successor.supersedes_assignment_id=v_run.operating_mode_assignment_id
     AND successor.decision='approved' AND following_mode.effective_from<=v_run.attendance_date) THEN
   RAISE EXCEPTION 'This calculation uses a replaced Attendance operating mode; calculate it using the effective mode before approval.' USING ERRCODE='23514';
  END IF;
 END IF;
 IF NEW.decision='approved' AND v_run.schedule_assignment_id IS NOT NULL THEN
  PERFORM private.bump_attendance_schedule_successor_fence(
   CASE WHEN v_run.schedule_assignment_scope IN ('group','department') THEN 'shared' ELSE 'individual' END,v_run.schedule_assignment_id);
  IF private.attendance_schedule_replaced(
    CASE WHEN v_run.schedule_assignment_scope IN ('group','department') THEN 'shared' ELSE 'individual' END,
    v_run.schedule_assignment_id,v_run.attendance_date) THEN
   RAISE EXCEPTION 'This calculation uses a replaced work schedule; calculate it using the effective schedule before approval.' USING ERRCODE='23514';
  END IF;
 END IF;
 IF NEW.decision='approved' AND (v_run.schedule_assignment_scope='group' OR EXISTS (
  SELECT 1 FROM public.attendance_operating_mode_assignments a WHERE a.id=v_run.operating_mode_assignment_id AND a.assignment_scope='group'
 )) THEN
  PERFORM private.bump_attendance_group_membership_fence(v_run.employee_id);
  IF (v_run.schedule_assignment_scope='group' AND NOT EXISTS (
    SELECT 1 FROM public.attendance_shared_schedule_assignments a WHERE a.id=v_run.schedule_assignment_id
     AND private.attendance_group_has_member(a.group_id,v_run.employee_id,v_run.attendance_date))) OR EXISTS (
    SELECT 1 FROM public.attendance_operating_mode_assignments a WHERE a.id=v_run.operating_mode_assignment_id AND a.assignment_scope='group'
    AND NOT private.attendance_group_has_member(a.group_id,v_run.employee_id,v_run.attendance_date)) THEN
   RAISE EXCEPTION 'This calculation uses a group membership that is no longer effective; recalculate before approval.' USING ERRCODE='23514';
  END IF;
 END IF;
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION private.attendance_pin_daily_schedule()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE resolved jsonb;
BEGIN
 -- Caller values cannot forge the snapshot. Rows without sessions may be
 -- recorded for review without an approved effective schedule.
 NEW.resolved_schedule_id:=NULL;
 NEW.resolved_assignment_id:=NULL;
 NEW.resolved_schedule_scope:=NULL;
 IF NEW.schedule_assignment_id IS NOT NULL OR jsonb_array_length(NEW.sessions)>0 THEN
  resolved:=public.attendance_resolved_schedule(NEW.employee_id,NEW.attendance_date);
  IF resolved->>'status' IS DISTINCT FROM 'assigned' THEN
   RAISE EXCEPTION 'Recorded attendance requires one approved resolved schedule.';
  END IF;
  PERFORM private.bump_attendance_schedule_successor_fence(
   CASE WHEN resolved->>'scope'='individual' THEN 'individual' ELSE 'shared' END,(resolved->>'assignment_id')::uuid);
  IF private.attendance_schedule_replaced(
    CASE WHEN resolved->>'scope'='individual' THEN 'individual' ELSE 'shared' END,
    (resolved->>'assignment_id')::uuid,NEW.attendance_date) THEN
   RAISE EXCEPTION 'The approved work schedule changed while recording attendance; refresh the employee schedule.' USING ERRCODE='23514';
  END IF;
  IF resolved->>'scope'='group' THEN
   PERFORM private.bump_attendance_group_membership_fence(NEW.employee_id);
   IF NOT EXISTS(SELECT 1 FROM public.attendance_shared_schedule_assignments a WHERE a.id=(resolved->>'assignment_id')::uuid
    AND private.attendance_group_has_member(a.group_id,NEW.employee_id,NEW.attendance_date)) THEN
    RAISE EXCEPTION 'The approved group membership changed while recording attendance; refresh the employee schedule.' USING ERRCODE='23514';
   END IF;
  END IF;
  NEW.resolved_schedule_id:=(resolved->>'schedule_id')::uuid;
  NEW.resolved_assignment_id:=(resolved->>'assignment_id')::uuid;
  NEW.resolved_schedule_scope:=resolved->>'scope';
 END IF;
 RETURN NEW;
END $$;

-- The history page may include an original whose ending request is on a
-- different page. Return at most one current ending per requested membership.
CREATE FUNCTION public.attendance_group_membership_end_states(p_membership_ids uuid[])
RETURNS TABLE(membership_id uuid,end_request_id uuid,end_date date,end_status text)
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') THEN
  RAISE EXCEPTION 'Attendance view permission required.' USING ERRCODE='42501';
 END IF;
 IF p_membership_ids IS NULL OR cardinality(p_membership_ids)>100 OR array_position(p_membership_ids,NULL::uuid) IS NOT NULL THEN
  RAISE EXCEPTION 'Supply up to 100 membership identifiers.' USING ERRCODE='22023';
 END IF;
 RETURN QUERY SELECT DISTINCT ON (m.id) m.id,e.id,e.effective_from,coalesce(d.decision,'pending')
 FROM public.attendance_schedule_group_members m
 JOIN public.attendance_schedule_group_members e ON e.ends_membership_id=m.id
 LEFT JOIN public.attendance_schedule_group_member_decisions d ON d.membership_id=e.id
 WHERE m.id=ANY(p_membership_ids) AND m.ends_membership_id IS NULL AND m.effective_to IS NULL
  AND d.decision IS DISTINCT FROM 'rejected'
 ORDER BY m.id,(d.decision='approved') DESC NULLS LAST,e.created_at DESC,e.id DESC;
END $$;
REVOKE ALL ON FUNCTION public.attendance_group_membership_end_states(uuid[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_group_membership_end_states(uuid[]) TO authenticated;
