-- Attendance shared schedule assignments: department/group shortcuts with individual override precedence.
-- Existing individual assignments remain unchanged and always take precedence.
CREATE TABLE public.attendance_schedule_groups (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 group_code text NOT NULL UNIQUE CHECK(length(btrim(group_code)) BETWEEN 1 AND 80),
 name text NOT NULL CHECK(length(btrim(name)) BETWEEN 1 AND 200),
 name_ku text CHECK(name_ku IS NULL OR length(name_ku)<=200),
 name_ar text CHECK(name_ar IS NULL OR length(name_ar)<=200),
 is_active boolean NOT NULL DEFAULT true,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.attendance_schedule_group_members(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 group_id uuid NOT NULL REFERENCES public.attendance_schedule_groups(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX attendance_schedule_group_members_lookup_idx
 ON public.attendance_schedule_group_members(employee_id,effective_from,effective_to);
CREATE TABLE public.attendance_shared_schedule_assignments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 assignment_scope text NOT NULL CHECK(assignment_scope IN('department','group')),
 organisational_unit_id uuid REFERENCES public.hr_organisational_units(id) ON DELETE RESTRICT,
 group_id uuid REFERENCES public.attendance_schedule_groups(id) ON DELETE RESTRICT,
 schedule_id uuid NOT NULL REFERENCES public.attendance_work_schedules(id) ON DELETE RESTRICT,
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 assignment_note text CHECK(assignment_note IS NULL OR length(assignment_note)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK((assignment_scope='department' AND organisational_unit_id IS NOT NULL AND group_id IS NULL)
    OR (assignment_scope='group' AND group_id IS NOT NULL AND organisational_unit_id IS NULL))
);
CREATE INDEX attendance_shared_schedule_assignments_period_idx
 ON public.attendance_shared_schedule_assignments(assignment_scope,organisational_unit_id,group_id,effective_from,effective_to);
CREATE TABLE public.attendance_shared_schedule_assignment_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 assignment_id uuid NOT NULL UNIQUE REFERENCES public.attendance_shared_schedule_assignments(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.attendance_schedule_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_schedule_groups FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_schedule_group_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_schedule_group_members FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_shared_schedule_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_shared_schedule_assignments FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_shared_schedule_assignment_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_shared_schedule_assignment_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.attendance_schedule_groups,public.attendance_schedule_group_members,
 public.attendance_shared_schedule_assignments,public.attendance_shared_schedule_assignment_decisions
 FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.attendance_schedule_groups,public.attendance_schedule_group_members,
 public.attendance_shared_schedule_assignments,public.attendance_shared_schedule_assignment_decisions TO authenticated;
CREATE POLICY attendance_schedule_groups_select ON public.attendance_schedule_groups
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_schedule_groups_insert ON public.attendance_schedule_groups
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_assignments') AND created_by=auth.uid());
CREATE POLICY attendance_schedule_group_members_select ON public.attendance_schedule_group_members
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_schedule_group_members_insert ON public.attendance_schedule_group_members
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_assignments') AND created_by=auth.uid());
CREATE POLICY attendance_shared_assignments_select ON public.attendance_shared_schedule_assignments
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_shared_assignments_insert ON public.attendance_shared_schedule_assignments
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_assignments') AND created_by=auth.uid());
CREATE POLICY attendance_shared_decisions_select ON public.attendance_shared_schedule_assignment_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_shared_decisions_insert ON public.attendance_shared_schedule_assignment_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_assignments') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_group()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance group management and HR employee access are required.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_group() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_group() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_group_validate BEFORE INSERT ON public.attendance_schedule_groups
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_group();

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
 SELECT * INTO v_group FROM public.attendance_schedule_groups WHERE id=NEW.group_id AND is_active;
 IF NOT FOUND THEN RAISE EXCEPTION 'An active Attendance group is required.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_schedule_group_members m
  WHERE m.group_id=NEW.group_id AND m.employee_id=NEW.employee_id
   AND m.effective_from<=COALESCE(NEW.effective_to,'infinity'::date)
   AND COALESCE(m.effective_to,'infinity'::date)>=NEW.effective_from) THEN
  RAISE EXCEPTION 'This employee already has an overlapping membership period in the selected group.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR
  (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Group membership dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_group_member() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_group_member() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_group_member_validate BEFORE INSERT ON public.attendance_schedule_group_members
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_group_member();

CREATE OR REPLACE FUNCTION private.validate_attendance_shared_schedule_assignment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_schedule public.attendance_work_schedules%ROWTYPE; v_unit public.hr_organisational_units%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance assignment management and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT s.* INTO v_schedule FROM public.attendance_work_schedules s
 JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=s.id AND d.decision='approved'
 WHERE s.id=NEW.schedule_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved work schedule can be assigned.'; END IF;
 IF NEW.effective_from<v_schedule.effective_from OR
  (v_schedule.effective_to IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_schedule.effective_to)) THEN
  RAISE EXCEPTION 'Assignment dates must be within the approved schedule effective dates.';
 END IF;
 IF NEW.assignment_scope='department' THEN
  SELECT * INTO v_unit FROM public.hr_organisational_units
   WHERE id=NEW.organisational_unit_id AND is_active;
  IF NOT FOUND OR v_unit.effective_from>NEW.effective_from OR
   (v_unit.effective_to IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_unit.effective_to)) THEN
   RAISE EXCEPTION 'The organisational unit must be active throughout the assignment period.';
  END IF;
 ELSE
  IF NOT EXISTS(SELECT 1 FROM public.attendance_schedule_groups g WHERE g.id=NEW.group_id AND g.is_active) THEN
   RAISE EXCEPTION 'An active Attendance group is required.';
  END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_shared_schedule_assignment() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_shared_schedule_assignment() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_shared_schedule_assignment_validate BEFORE INSERT ON public.attendance_shared_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_shared_schedule_assignment();

CREATE OR REPLACE FUNCTION private.validate_attendance_shared_schedule_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_shared_schedule_assignments%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_assignments') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide shared schedule assignments.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_assignment FROM public.attendance_shared_schedule_assignments WHERE id=NEW.assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Shared schedule assignment not found.'; END IF;
 IF v_assignment.created_by=NEW.decided_by THEN
  RAISE EXCEPTION 'The assignment creator cannot approve or reject their own assignment.';
 END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_shared_schedule_assignment_decisions WHERE assignment_id=NEW.assignment_id) THEN
  RAISE EXCEPTION 'This shared schedule assignment has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_shared_schedule_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_shared_schedule_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_shared_schedule_decision_validate BEFORE INSERT ON public.attendance_shared_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_shared_schedule_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_shared_schedule_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance schedule group and assignment history is append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_shared_schedule_history_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_shared_schedule_history_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_group_members_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_group_members
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_shared_schedule_history_mutation();
CREATE TRIGGER attendance_shared_assignments_append_only BEFORE UPDATE OR DELETE ON public.attendance_shared_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_shared_schedule_history_mutation();
CREATE TRIGGER attendance_shared_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_shared_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_shared_schedule_history_mutation();

-- Resolve the approved schedule for an employee/date. Individual > group > department.
-- A tie at the same precedence is deliberately reported as ambiguous, never guessed.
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
 ), best AS (
  SELECT * FROM candidates WHERE priority=(SELECT min(priority) FROM candidates)
 )
 SELECT count(*),CASE WHEN count(*)=1 THEN jsonb_build_object(
  'status','assigned','scope',(array_agg(scope))[1],'assignment_id',(array_agg(assignment_id))[1]::text,'schedule_id',(array_agg(schedule_id))[1]::text
 ) ELSE NULL END INTO v_count,v_result FROM best;
 IF v_count=0 THEN RETURN jsonb_build_object('status','not_assigned','reason','No approved effective schedule assignment resolves for this employee and date.'); END IF;
 IF v_count>1 THEN RETURN jsonb_build_object('status','ambiguous','reason','More than one approved schedule assignment matches at the same precedence.'); END IF;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_resolved_schedule(uuid,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_resolved_schedule(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_resolved_schedule(uuid,date) TO authenticated;

CREATE TRIGGER attendance_schedule_groups_audit AFTER INSERT ON public.attendance_schedule_groups
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_schedule_group_members_audit AFTER INSERT ON public.attendance_schedule_group_members
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_shared_schedule_assignments_audit AFTER INSERT ON public.attendance_shared_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_shared_schedule_decisions_audit AFTER INSERT ON public.attendance_shared_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
