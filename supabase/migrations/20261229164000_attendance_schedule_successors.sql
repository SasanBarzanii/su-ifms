-- Explicit schedule successor requests: a permanent replacement terminates
-- the old interval from its approved future start; a temporary override
-- applies only for its bounded period and then resumes its predecessor.
-- No original assignment, approval, or daily record is rewritten.
ALTER TABLE public.attendance_schedule_assignments
 ADD COLUMN replacement_kind text CHECK (replacement_kind IS NULL OR replacement_kind IN ('permanent','temporary')),
 ADD CHECK (replacement_kind IS DISTINCT FROM 'temporary' OR effective_to IS NOT NULL);
ALTER TABLE public.attendance_shared_schedule_assignments
 ADD COLUMN replacement_kind text CHECK (replacement_kind IS NULL OR replacement_kind IN ('permanent','temporary')),
 ADD CHECK (replacement_kind IS DISTINCT FROM 'temporary' OR effective_to IS NOT NULL);
ALTER TABLE public.attendance_schedule_assignment_decisions
 ADD COLUMN replaces_assignment_id uuid REFERENCES public.attendance_schedule_assignments(id) ON DELETE RESTRICT,
 ADD CHECK (replaces_assignment_id IS NULL OR (decision='approved' AND replaces_assignment_id<>assignment_id));
ALTER TABLE public.attendance_shared_schedule_assignment_decisions
 ADD COLUMN replaces_assignment_id uuid REFERENCES public.attendance_shared_schedule_assignments(id) ON DELETE RESTRICT,
 ADD CHECK (replaces_assignment_id IS NULL OR (decision='approved' AND replaces_assignment_id<>assignment_id));
CREATE INDEX attendance_individual_replacements_idx ON public.attendance_schedule_assignment_decisions(replaces_assignment_id) WHERE replaces_assignment_id IS NOT NULL;
CREATE INDEX attendance_shared_replacements_idx ON public.attendance_shared_schedule_assignment_decisions(replaces_assignment_id) WHERE replaces_assignment_id IS NOT NULL;

CREATE TABLE private.attendance_schedule_successor_fences (
 assignment_scope text NOT NULL CHECK(assignment_scope IN ('individual','shared')),
 assignment_id uuid NOT NULL,
 touched_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY(assignment_scope,assignment_id)
);
ALTER TABLE private.attendance_schedule_successor_fences ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.attendance_schedule_successor_fences FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.attendance_schedule_successor_fences FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.bump_attendance_schedule_successor_fence(p_scope text,p_id uuid)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
 INSERT INTO private.attendance_schedule_successor_fences(assignment_scope,assignment_id) VALUES(p_scope,p_id)
 ON CONFLICT(assignment_scope,assignment_id) DO UPDATE SET touched_at=clock_timestamp()
$$;
REVOKE ALL ON FUNCTION private.bump_attendance_schedule_successor_fence(text,uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.attendance_schedule_replaced(p_scope text,p_id uuid,p_day date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT CASE WHEN p_scope='individual' THEN EXISTS (
  SELECT 1 FROM public.attendance_schedule_assignment_decisions d
  JOIN public.attendance_schedule_assignments a ON a.id=d.assignment_id
  WHERE d.decision='approved' AND d.replaces_assignment_id=p_id AND a.effective_from<=p_day
   AND (a.replacement_kind='permanent' OR (a.replacement_kind='temporary' AND a.effective_to>=p_day))
 ) ELSE EXISTS (
  SELECT 1 FROM public.attendance_shared_schedule_assignment_decisions d
  JOIN public.attendance_shared_schedule_assignments a ON a.id=d.assignment_id
  WHERE d.decision='approved' AND d.replaces_assignment_id=p_id AND a.effective_from<=p_day
   AND (a.replacement_kind='permanent' OR (a.replacement_kind='temporary' AND a.effective_to>=p_day))
 ) END
$$;
REVOKE ALL ON FUNCTION private.attendance_schedule_replaced(text,uuid,date) FROM PUBLIC,anon,authenticated,service_role;

-- Historical or already-approved future attendance is never reinterpreted.
CREATE FUNCTION private.guard_attendance_schedule_successor(p_scope text,p_id uuid,p_from date,p_to date,p_kind text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF p_from<=CURRENT_DATE THEN
  RAISE EXCEPTION 'A schedule replacement must start on a future date.' USING ERRCODE='23514';
 END IF;
 PERFORM private.bump_attendance_schedule_successor_fence(p_scope,p_id);
 IF EXISTS (SELECT 1 FROM public.attendance_daily_records r
  WHERE (r.resolved_assignment_id=p_id OR r.schedule_assignment_id=p_id) AND r.attendance_date>=p_from
    AND (p_kind='permanent' OR r.attendance_date<=p_to)) THEN
  RAISE EXCEPTION 'Recorded attendance already exists in this schedule change period; choose a later effective start.' USING ERRCODE='23514';
 END IF;
 IF EXISTS (SELECT 1 FROM public.attendance_calculation_runs r
  JOIN public.attendance_calculation_decisions d ON d.calculation_run_id=r.id AND d.decision='approved'
  WHERE r.schedule_assignment_id=p_id AND r.attendance_date>=p_from
    AND (p_kind='permanent' OR r.attendance_date<=p_to)) THEN
  RAISE EXCEPTION 'Approved attendance already exists in this schedule change period; choose a later effective start.' USING ERRCODE='23514';
 END IF;
END $$;
REVOKE ALL ON FUNCTION private.guard_attendance_schedule_successor(text,uuid,date,date,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_assignment_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_schedule_assignments%ROWTYPE; v_policy jsonb; v_overlap_count integer; v_previous uuid; v_previous_end date;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_assignments') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide schedule assignments.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_assignment FROM public.attendance_schedule_assignments WHERE id=NEW.assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Schedule assignment not found.'; END IF;
 IF v_assignment.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The assignment creator cannot approve or reject their own assignment.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_schedule_assignment_decisions d WHERE d.assignment_id=NEW.assignment_id) THEN
  RAISE EXCEPTION 'This schedule assignment has already been decided.';
 END IF;
 NEW.replaces_assignment_id:=NULL;
 IF NEW.decision='approved' THEN
  PERFORM 1 FROM public.hr_employees e WHERE e.id=v_assignment.employee_id FOR UPDATE;
  SELECT s.value_text::jsonb INTO v_policy FROM public.attendance_work_schedules w
  JOIN public.institutional_policy_settings s ON s.id=w.policy_setting_id
  WHERE w.id=v_assignment.schedule_id;
  IF v_policy->'allow_overlapping_schedule_assignments' IS NULL OR jsonb_typeof(v_policy->'allow_overlapping_schedule_assignments')<>'boolean' THEN
   RAISE EXCEPTION 'The approved Attendance policy must explicitly define whether overlapping schedule assignments are allowed.';
  END IF;
  SELECT count(*),(array_agg(a.id))[1],(array_agg(LEAST(a.effective_to,cutoff.last_day)))[1]
  INTO v_overlap_count,v_previous,v_previous_end
  FROM public.attendance_schedule_assignments a
  JOIN public.attendance_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  LEFT JOIN LATERAL (
   SELECT min(next_assignment.effective_from)-1 AS last_day
   FROM public.attendance_schedule_assignment_decisions successor
   JOIN public.attendance_schedule_assignments next_assignment ON next_assignment.id=successor.assignment_id
   WHERE successor.replaces_assignment_id=a.id AND successor.decision='approved'
    AND next_assignment.replacement_kind='permanent'
  ) cutoff ON true
  WHERE a.id<>v_assignment.id AND a.employee_id=v_assignment.employee_id
   AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
   AND COALESCE(LEAST(a.effective_to,cutoff.last_day),'infinity'::date)>=v_assignment.effective_from;
  IF v_assignment.replacement_kind IS NULL THEN
   IF v_policy->'allow_overlapping_schedule_assignments'='false'::jsonb AND v_overlap_count>0 THEN RAISE EXCEPTION 'The employee already has an approved schedule assignment during this period.'; END IF;
  ELSE
   IF v_overlap_count<>1 OR NOT EXISTS (
    SELECT 1 FROM public.attendance_schedule_assignments previous_assignment WHERE previous_assignment.id=v_previous
     AND previous_assignment.effective_from<v_assignment.effective_from
     AND previous_assignment.replacement_kind IS DISTINCT FROM 'temporary'
   ) OR (v_assignment.replacement_kind='temporary' AND (v_assignment.effective_to IS NULL OR
    (v_previous_end IS NOT NULL AND v_previous_end<v_assignment.effective_to))) THEN
    RAISE EXCEPTION 'Select a future schedule period with exactly one approved same-target predecessor and no other overlapping assignment.' USING ERRCODE='23514';
   END IF;
   -- Existing scheduled successors may not be silently displaced or orphaned.
   IF v_assignment.replacement_kind='permanent' AND EXISTS (
    SELECT 1 FROM public.attendance_schedule_assignment_decisions successor
    JOIN public.attendance_schedule_assignments next_assignment ON next_assignment.id=successor.assignment_id
    WHERE successor.replaces_assignment_id=v_previous AND successor.decision='approved'
     AND (next_assignment.replacement_kind='permanent' OR next_assignment.effective_to>=v_assignment.effective_from)
   ) THEN
    RAISE EXCEPTION 'An existing approved future schedule change must be reviewed before another permanent replacement.' USING ERRCODE='23514';
   END IF;
   PERFORM private.guard_attendance_schedule_successor('individual',v_previous,v_assignment.effective_from,v_assignment.effective_to,v_assignment.replacement_kind);
   NEW.replaces_assignment_id:=v_previous;
  END IF;
 END IF;
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION private.validate_attendance_shared_schedule_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_shared_schedule_assignments%ROWTYPE; v_policy jsonb; v_allow boolean; v_overlap_count integer; v_previous uuid; v_previous_end date;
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
 NEW.replaces_assignment_id:=NULL;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
   v_assignment.assignment_scope||':'||COALESCE(v_assignment.group_id::text,v_assignment.organisational_unit_id::text),0));
  SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
  WHERE s.setting_key='attendance.options'
   AND s.id=(SELECT effective.id FROM private.institutional_policy_for_period('attendance.options',v_assignment.effective_from,v_assignment.effective_to) effective) AND s.status IN('active','superseded') AND s.value_type='json'
   AND s.effective_from<=v_assignment.effective_from
   AND ((v_assignment.effective_to IS NULL AND s.effective_to IS NULL) OR
    (v_assignment.effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=v_assignment.effective_to)))
  ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
  v_allow:=CASE WHEN jsonb_typeof(v_policy->'allow_overlapping_schedule_assignments')='boolean'
   THEN (v_policy->>'allow_overlapping_schedule_assignments')::boolean ELSE NULL END;
  IF v_allow IS NULL THEN RAISE EXCEPTION 'The approved Attendance policy must explicitly configure shared schedule overlap handling.'; END IF;
  SELECT count(*),(array_agg(a.id))[1],(array_agg(LEAST(a.effective_to,cutoff.last_day)))[1]
  INTO v_overlap_count,v_previous,v_previous_end
  FROM public.attendance_shared_schedule_assignments a
  JOIN public.attendance_shared_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  LEFT JOIN LATERAL (
   SELECT min(next_assignment.effective_from)-1 AS last_day
   FROM public.attendance_shared_schedule_assignment_decisions successor
   JOIN public.attendance_shared_schedule_assignments next_assignment ON next_assignment.id=successor.assignment_id
   WHERE successor.replaces_assignment_id=a.id AND successor.decision='approved'
    AND next_assignment.replacement_kind='permanent'
  ) cutoff ON true
  WHERE a.id<>v_assignment.id AND a.assignment_scope=v_assignment.assignment_scope
   AND a.group_id IS NOT DISTINCT FROM v_assignment.group_id
   AND a.organisational_unit_id IS NOT DISTINCT FROM v_assignment.organisational_unit_id
   AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
   AND COALESCE(LEAST(a.effective_to,cutoff.last_day),'infinity'::date)>=v_assignment.effective_from;
  IF v_assignment.replacement_kind IS NULL THEN
   IF NOT v_allow AND v_overlap_count>0 THEN RAISE EXCEPTION 'This shared target already has an overlapping approved schedule assignment.'; END IF;
  ELSE
   IF v_overlap_count<>1 OR NOT EXISTS (
    SELECT 1 FROM public.attendance_shared_schedule_assignments previous_assignment WHERE previous_assignment.id=v_previous
     AND previous_assignment.effective_from<v_assignment.effective_from
     AND previous_assignment.replacement_kind IS DISTINCT FROM 'temporary'
   ) OR (v_assignment.replacement_kind='temporary' AND (v_assignment.effective_to IS NULL OR
    (v_previous_end IS NOT NULL AND v_previous_end<v_assignment.effective_to))) THEN
    RAISE EXCEPTION 'Select a future schedule period with exactly one approved same-target predecessor and no other overlapping assignment.' USING ERRCODE='23514';
   END IF;
   -- Existing scheduled successors may not be silently displaced or orphaned.
   IF v_assignment.replacement_kind='permanent' AND EXISTS (
    SELECT 1 FROM public.attendance_shared_schedule_assignment_decisions successor
    JOIN public.attendance_shared_schedule_assignments next_assignment ON next_assignment.id=successor.assignment_id
    WHERE successor.replaces_assignment_id=v_previous AND successor.decision='approved'
     AND (next_assignment.replacement_kind='permanent' OR next_assignment.effective_to>=v_assignment.effective_from)
   ) THEN
    RAISE EXCEPTION 'An existing approved future schedule change must be reviewed before another permanent replacement.' USING ERRCODE='23514';
   END IF;
   PERFORM private.guard_attendance_schedule_successor('shared',v_previous,v_assignment.effective_from,v_assignment.effective_to,v_assignment.replacement_kind);
   NEW.replaces_assignment_id:=v_previous;
  END IF;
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
   AND gm.effective_from<=p_attendance_date AND (gm.effective_to IS NULL OR gm.effective_to>=p_attendance_date)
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
 RETURN NEW;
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
  NEW.resolved_schedule_id:=(resolved->>'schedule_id')::uuid;
  NEW.resolved_assignment_id:=(resolved->>'assignment_id')::uuid;
  NEW.resolved_schedule_scope:=resolved->>'scope';
 END IF;
 RETURN NEW;
END $$;
