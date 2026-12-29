-- An independently approved future operating-mode change can supersede one
-- open-ended mode for the same target. Preserve original assignments/decisions.
ALTER TABLE public.attendance_operating_mode_decisions
 ADD COLUMN supersedes_assignment_id uuid REFERENCES public.attendance_operating_mode_assignments(id) ON DELETE RESTRICT,
 ADD CHECK (supersedes_assignment_id IS NULL OR (decision='approved' AND supersedes_assignment_id<>assignment_id));
CREATE UNIQUE INDEX attendance_operating_mode_single_successor
 ON public.attendance_operating_mode_decisions(supersedes_assignment_id) WHERE supersedes_assignment_id IS NOT NULL;

-- Serialize supersession and approval of affected calculations, including
-- snapshot-isolated transactions. No existing history is modified.
CREATE TABLE private.attendance_mode_successor_fences (
 assignment_id uuid PRIMARY KEY REFERENCES public.attendance_operating_mode_assignments(id) ON DELETE RESTRICT,
 touched_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE private.attendance_mode_successor_fences ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.attendance_mode_successor_fences FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.attendance_mode_successor_fences FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.bump_attendance_mode_successor_fence(p_assignment uuid)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
 INSERT INTO private.attendance_mode_successor_fences(assignment_id) VALUES(p_assignment)
 ON CONFLICT(assignment_id) DO UPDATE SET touched_at=clock_timestamp()
$$;
REVOKE ALL ON FUNCTION private.bump_attendance_mode_successor_fence(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_operating_mode_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_operating_mode_assignments%ROWTYPE;
 v_lock_key text; v_overlap_count integer; v_predecessor uuid;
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
 -- The predecessor is derived solely from independently approved mode history.
 NEW.supersedes_assignment_id:=NULL;
 IF NEW.decision='approved' THEN
  v_lock_key:=v_assignment.assignment_scope||':'||COALESCE(v_assignment.employee_id::text,v_assignment.group_id::text,v_assignment.organisational_unit_id::text,'university');
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_lock_key,0));
  SELECT count(*),(array_agg(a.id))[1] INTO v_overlap_count,v_predecessor
  FROM public.attendance_operating_mode_assignments a
  JOIN public.attendance_operating_mode_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  LEFT JOIN LATERAL (
   SELECT min(following_mode.effective_from)-1 AS last_day
   FROM public.attendance_operating_mode_decisions successor
   JOIN public.attendance_operating_mode_assignments following_mode ON following_mode.id=successor.assignment_id
   WHERE successor.supersedes_assignment_id=a.id AND successor.decision='approved'
  ) cutoff ON true
  WHERE a.id<>v_assignment.id AND a.assignment_scope=v_assignment.assignment_scope
   AND a.employee_id IS NOT DISTINCT FROM v_assignment.employee_id
   AND a.group_id IS NOT DISTINCT FROM v_assignment.group_id
   AND a.organisational_unit_id IS NOT DISTINCT FROM v_assignment.organisational_unit_id
   AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
   AND COALESCE(LEAST(a.effective_to,cutoff.last_day),'infinity'::date)>=v_assignment.effective_from;
  IF v_overlap_count>0 THEN
   -- Allow exactly one open-ended predecessor at a strictly later, future date.
   -- No retroactive changes to the current day or already recorded daily history.
   IF v_overlap_count<>1 OR v_assignment.effective_from<=CURRENT_DATE OR NOT EXISTS (
    SELECT 1 FROM public.attendance_operating_mode_assignments previous_mode
    WHERE previous_mode.id=v_predecessor AND previous_mode.effective_to IS NULL AND previous_mode.effective_from<v_assignment.effective_from
     AND NOT EXISTS (SELECT 1 FROM public.attendance_operating_mode_decisions successor
      WHERE successor.supersedes_assignment_id=previous_mode.id)
   ) THEN
    RAISE EXCEPTION 'This target already has an overlapping approved operating mode period. Only a future successor to an open-ended mode can replace it.';
   END IF;
   PERFORM private.bump_attendance_mode_successor_fence(v_predecessor);
   IF EXISTS (
    SELECT 1 FROM public.attendance_calculation_runs r
    JOIN public.attendance_calculation_decisions d ON d.calculation_run_id=r.id AND d.decision='approved'
    WHERE r.operating_mode_assignment_id=v_predecessor AND r.attendance_date>=v_assignment.effective_from
   ) THEN
    RAISE EXCEPTION 'Approved attendance already exists in this mode change period; choose a later effective start.' USING ERRCODE='23514';
   END IF;
   NEW.supersedes_assignment_id:=v_predecessor;
  END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_operating_mode_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_operating_mode_decision() FROM PUBLIC,anon,authenticated,service_role;

-- The original applicability interval remains auditable; an approved successor
-- ends it from the successor start, even if that successor later expires.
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
   AND gm.effective_from<=p_effective_date AND (gm.effective_to IS NULL OR gm.effective_to>=p_effective_date)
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
ALTER FUNCTION public.attendance_effective_operating_mode(uuid,date) OWNER TO postgres;

-- A calculation recorded before a planned switch cannot be approved against
-- its superseded mode after the switch is approved. Historical dates remain valid.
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
 RETURN NEW;
END $$;
