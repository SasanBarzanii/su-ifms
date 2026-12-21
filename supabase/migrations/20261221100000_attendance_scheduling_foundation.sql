-- Attendance & Scheduling: approved schedule definitions and effective-dated employee assignments.
-- Policy arrays and behavior flags remain empty/null until configured and approved.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','view','View attendance and scheduling records'),
 ('attendance','manage_schedules','Create work schedule definitions'),
 ('attendance','approve_schedules','Approve or reject work schedule definitions'),
 ('attendance','manage_assignments','Create employee schedule assignments'),
 ('attendance','approve_assignments','Approve or reject employee schedule assignments')
ON CONFLICT(module,action) DO NOTHING;

CREATE OR REPLACE FUNCTION private.validate_attendance_policy_setting()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v jsonb; k text; item jsonb; seen text[];
BEGIN
 IF NEW.setting_key<>'attendance.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN
  RAISE EXCEPTION 'Active Attendance policy must be a JSON object.';
 END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v)<>'object' THEN RAISE EXCEPTION 'Active Attendance policy must be a JSON object.'; END IF;
 FOREACH k IN ARRAY ARRAY['schedule_types','shift_types','attendance_statuses','holiday_types','weekdays','event_sources','rounding_methods','break_policies','time_zones'] LOOP
  IF jsonb_typeof(v->k) IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'Attendance policy requires an array for %.',k;
  END IF;
  seen:=ARRAY[]::text[];
  FOR item IN SELECT value FROM jsonb_array_elements(v->k) LOOP
   IF jsonb_typeof(item)<>'object' OR NULLIF(btrim(item->>'value'),'') IS NULL OR length(item->>'value')>100 THEN
    RAISE EXCEPTION 'Each option in % requires a nonblank value of at most 100 characters.',k;
   END IF;
   IF (item->>'value')=ANY(seen) THEN RAISE EXCEPTION 'Duplicate option value in %.',k; END IF;
   seen:=array_append(seen,item->>'value');
  END LOOP;
 END LOOP;
 FOREACH k IN ARRAY ARRAY['allow_overnight_shifts','allow_split_shifts','allow_overlapping_schedule_assignments','manual_attendance_allowed','attendance_approval_required'] LOOP
  IF v ? k AND jsonb_typeof(v->k) NOT IN('boolean','null') THEN
   RAISE EXCEPTION 'Attendance policy field % must be true, false or null.',k;
  END IF;
 END LOOP;
 FOREACH k IN ARRAY ARRAY['grace_period_minutes','late_after_minutes','early_departure_after_minutes','minimum_rest_minutes','maximum_daily_minutes'] LOOP
  IF v ? k AND jsonb_typeof(v->k) NOT IN('number','null') THEN
   RAISE EXCEPTION 'Attendance policy field % must be a number or null.',k;
  END IF;
  IF jsonb_typeof(v->k)='number' AND ((v->>k)::numeric<0 OR trunc((v->>k)::numeric)<>(v->>k)::numeric) THEN
   RAISE EXCEPTION 'Attendance policy field % must be a nonnegative whole number or null.',k;
  END IF;
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_policy_setting() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_policy_setting() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_attendance_options
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='attendance.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_attendance_policy_setting();

CREATE OR REPLACE FUNCTION public.attendance_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT(
  public.has_permission('attendance','view') OR
  public.has_permission('attendance','manage_schedules') OR
  public.has_permission('attendance','approve_schedules') OR
  public.has_permission('attendance','manage_assignments') OR
  public.has_permission('attendance','approve_assignments')
 ) THEN
  RAISE EXCEPTION 'Attendance policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 RETURN COALESCE((
  SELECT s.value_text::jsonb FROM public.institutional_policy_settings s
  WHERE s.setting_key='attendance.options' AND s.status IN('active','superseded')
   AND s.value_type='json' AND s.effective_from<=p_on_date
   AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
 ),'{}'::jsonb);
END $$;
ALTER FUNCTION public.attendance_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_policy_options(date) TO authenticated;

CREATE TABLE public.attendance_work_schedules(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 schedule_code text NOT NULL CHECK(length(btrim(schedule_code)) BETWEEN 1 AND 50),
 version integer NOT NULL CHECK(version>0),
 name text NOT NULL CHECK(length(btrim(name)) BETWEEN 1 AND 200),
 name_ku text CHECK(name_ku IS NULL OR length(name_ku)<=200),
 name_ar text CHECK(name_ar IS NULL OR length(name_ar)<=200),
 schedule_type text NOT NULL CHECK(length(btrim(schedule_type)) BETWEEN 1 AND 100),
 time_zone text NOT NULL CHECK(length(btrim(time_zone)) BETWEEN 1 AND 100),
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 weekly_pattern jsonb NOT NULL,
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(schedule_code,version)
);
CREATE INDEX attendance_work_schedules_effective_idx ON public.attendance_work_schedules(effective_from,effective_to,schedule_type);

CREATE TABLE public.attendance_work_schedule_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 schedule_id uuid NOT NULL UNIQUE REFERENCES public.attendance_work_schedules(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.attendance_schedule_assignments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 schedule_id uuid NOT NULL REFERENCES public.attendance_work_schedules(id) ON DELETE RESTRICT,
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 assignment_note text CHECK(assignment_note IS NULL OR length(assignment_note)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX attendance_schedule_assignments_employee_idx ON public.attendance_schedule_assignments(employee_id,effective_from,effective_to);

CREATE TABLE public.attendance_schedule_assignment_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 assignment_id uuid NOT NULL UNIQUE REFERENCES public.attendance_schedule_assignments(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.attendance_work_schedules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_work_schedules FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_work_schedule_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_work_schedule_decisions FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_schedule_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_schedule_assignments FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_schedule_assignment_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_schedule_assignment_decisions FORCE ROW LEVEL SECURITY;

REVOKE ALL ON public.attendance_work_schedules,public.attendance_work_schedule_decisions,
 public.attendance_schedule_assignments,public.attendance_schedule_assignment_decisions
 FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.attendance_work_schedules,public.attendance_work_schedule_decisions,
 public.attendance_schedule_assignments,public.attendance_schedule_assignment_decisions TO authenticated;

CREATE POLICY attendance_work_schedules_select ON public.attendance_work_schedules
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_work_schedules_insert ON public.attendance_work_schedules
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_schedules') AND created_by=auth.uid());
CREATE POLICY attendance_work_schedule_decisions_select ON public.attendance_work_schedule_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_work_schedule_decisions_insert ON public.attendance_work_schedule_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_schedules') AND decided_by=auth.uid());
CREATE POLICY attendance_schedule_assignments_select ON public.attendance_schedule_assignments
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_schedule_assignments_insert ON public.attendance_schedule_assignments
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_assignments') AND created_by=auth.uid());
CREATE POLICY attendance_schedule_assignment_decisions_select ON public.attendance_schedule_assignment_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_schedule_assignment_decisions_insert ON public.attendance_schedule_assignment_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_assignments') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_work_schedule()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy jsonb; v_weekday jsonb; v_shift jsonb; v_seen integer[]:=ARRAY[]::integer[];
 v_day integer; v_start time; v_end time; v_offset integer; v_count integer; v_next_version integer; v_duration integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_schedules') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to create work schedules.' USING ERRCODE='42501';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(NEW.schedule_code,0));
 SELECT COALESCE(max(w.version),0)+1 INTO v_next_version FROM public.attendance_work_schedules w WHERE w.schedule_code=NEW.schedule_code;
 NEW.version:=v_next_version;
 IF EXISTS(SELECT 1 FROM public.attendance_work_schedules w WHERE w.schedule_code=NEW.schedule_code
  AND w.effective_from<=COALESCE(NEW.effective_to,'infinity'::date)
  AND COALESCE(w.effective_to,'infinity'::date)>=NEW.effective_from) THEN
  RAISE EXCEPTION 'Schedule versions for the same schedule code cannot have overlapping effective dates.';
 END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=NEW.policy_setting_id AND s.setting_key='attendance.options'
  AND s.status IN('active','superseded') AND s.value_type='json'
  AND s.effective_from<=NEW.effective_from
  AND ((NEW.effective_to IS NULL AND s.effective_to IS NULL) OR (NEW.effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=NEW.effective_to)))
 ORDER BY s.version DESC LIMIT 1;
 IF v_policy IS NULL THEN RAISE EXCEPTION 'One approved Attendance policy version must cover the schedule effective dates.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_policy->'schedule_types') x WHERE x->>'value'=NEW.schedule_type)
  OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_policy->'time_zones') x WHERE x->>'value'=NEW.time_zone) THEN
  RAISE EXCEPTION 'Schedule type and time zone must match the approved Attendance policy.';
 END IF;
 IF jsonb_typeof(NEW.weekly_pattern)<>'array' OR jsonb_array_length(NEW.weekly_pattern)<>7 THEN
  RAISE EXCEPTION 'A schedule must explicitly describe all seven weekdays.';
 END IF;
 FOR v_weekday IN SELECT value FROM jsonb_array_elements(NEW.weekly_pattern) LOOP
  IF jsonb_typeof(v_weekday) IS DISTINCT FROM 'object' OR COALESCE(v_weekday->>'weekday','') !~ '^[1-7]$'
   OR jsonb_typeof(v_weekday->'shifts') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'Each weekday requires an ISO weekday number and a shifts array.';
  END IF;
  v_day:=(v_weekday->>'weekday')::integer;
  IF v_day=ANY(v_seen) THEN RAISE EXCEPTION 'Each weekday may appear only once.'; END IF;
  v_seen:=array_append(v_seen,v_day);
  v_count:=jsonb_array_length(v_weekday->'shifts');
  IF v_count>1 AND v_policy->'allow_split_shifts' IS DISTINCT FROM 'true'::jsonb THEN
   RAISE EXCEPTION 'Split shifts require an explicit approved Attendance policy setting.';
  END IF;
  FOR v_shift IN SELECT value FROM jsonb_array_elements(v_weekday->'shifts') LOOP
   IF jsonb_typeof(v_shift) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Each shift must be a JSON object.';
   END IF;
   IF COALESCE(v_shift->>'start_time','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' THEN
    RAISE EXCEPTION 'Each shift requires a valid start_time.';
   END IF;
   IF COALESCE(v_shift->>'end_time','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' THEN
    RAISE EXCEPTION 'Each shift requires a valid end_time.';
   END IF;
   IF COALESCE(v_shift->>'end_day_offset','') NOT IN('0','1') THEN
    RAISE EXCEPTION 'Each shift requires end_day_offset 0 or 1.';
   END IF;
   IF NULLIF(btrim(v_shift->>'shift_type'),'') IS NULL THEN
    RAISE EXCEPTION 'Each shift requires a configured shift_type.';
   END IF;
   IF NOT(v_shift ? 'break_minutes') THEN
    RAISE EXCEPTION 'Each shift requires an explicit break_minutes value or null.';
   END IF;
   IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_policy->'shift_types') x WHERE x->>'value'=v_shift->>'shift_type') THEN
    RAISE EXCEPTION 'Each shift type must match the approved Attendance policy.';
   END IF;
   v_start:=(v_shift->>'start_time')::time;
   v_end:=(v_shift->>'end_time')::time;
   v_offset:=(v_shift->>'end_day_offset')::integer;
   v_duration:=((extract(epoch FROM v_end)-extract(epoch FROM v_start))/60)::integer+(v_offset*1440);
   IF (v_offset=0 AND v_end<=v_start) OR (v_offset=1 AND v_end>v_start) THEN
    RAISE EXCEPTION 'Shift end time and end_day_offset do not describe a valid same-day or overnight interval.';
   END IF;
   IF v_offset=1 AND v_policy->'allow_overnight_shifts' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'Overnight shifts require an explicit approved Attendance policy setting.';
   END IF;
   IF jsonb_typeof(v_shift->'break_minutes') NOT IN('number','null')
    OR (jsonb_typeof(v_shift->'break_minutes')='number' AND ((v_shift->>'break_minutes')::numeric<0 OR trunc((v_shift->>'break_minutes')::numeric)<>(v_shift->>'break_minutes')::numeric OR (v_shift->>'break_minutes')::numeric>=v_duration)) THEN
    RAISE EXCEPTION 'break_minutes must be a nonnegative whole number shorter than the shift, or null.';
   END IF;
  END LOOP;
 END LOOP;
 IF cardinality(v_seen)<>7 THEN RAISE EXCEPTION 'All seven weekdays must be explicitly defined.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_work_schedule() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_work_schedule() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_work_schedule_validate BEFORE INSERT ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_work_schedule();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_schedule public.attendance_work_schedules%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_schedules') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide work schedules.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_schedule FROM public.attendance_work_schedules WHERE id=NEW.schedule_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Work schedule not found.'; END IF;
 IF v_schedule.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The schedule creator cannot approve or reject their own schedule.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_work_schedule_decisions d WHERE d.schedule_id=NEW.schedule_id) THEN
  RAISE EXCEPTION 'This work schedule has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_work_schedule_decision_validate BEFORE INSERT ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_assignment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_schedule public.attendance_work_schedules%ROWTYPE; v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to create schedule assignments.' USING ERRCODE='42501';
 END IF;
 SELECT s.* INTO v_schedule FROM public.attendance_work_schedules s
 JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=s.id AND d.decision='approved'
 WHERE s.id=NEW.schedule_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved work schedule can be assigned.'; END IF;
 IF NEW.effective_from<v_schedule.effective_from OR
  (v_schedule.effective_to IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_schedule.effective_to)) THEN
  RAISE EXCEPTION 'Assignment dates must be within the approved schedule effective dates.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR
  (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Schedule assignment dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_assignment() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_assignment() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_assignment_validate BEFORE INSERT ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_assignment();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_assignment_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_schedule_assignments%ROWTYPE; v_policy jsonb;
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
 IF NEW.decision='approved' THEN
  PERFORM 1 FROM public.hr_employees e WHERE e.id=v_assignment.employee_id FOR UPDATE;
  SELECT s.value_text::jsonb INTO v_policy FROM public.attendance_work_schedules w
  JOIN public.institutional_policy_settings s ON s.id=w.policy_setting_id
  WHERE w.id=v_assignment.schedule_id;
  IF v_policy->'allow_overlapping_schedule_assignments' IS NULL OR jsonb_typeof(v_policy->'allow_overlapping_schedule_assignments')<>'boolean' THEN
   RAISE EXCEPTION 'The approved Attendance policy must explicitly define whether overlapping schedule assignments are allowed.';
  END IF;
  IF v_policy->'allow_overlapping_schedule_assignments'='false'::jsonb AND EXISTS(
   SELECT 1 FROM public.attendance_schedule_assignments a
   JOIN public.attendance_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   WHERE a.employee_id=v_assignment.employee_id AND a.id<>v_assignment.id
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'The employee already has an approved schedule assignment during this period.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_assignment_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_assignment_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_assignment_decision_validate BEFORE INSERT ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_assignment_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance schedule and decision history is append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_history_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_history_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedules_append_only BEFORE UPDATE OR DELETE ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_schedule_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_assignments_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_assignment_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();

CREATE TRIGGER attendance_schedules_audit AFTER INSERT ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_schedule_decisions_audit AFTER INSERT ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_assignments_audit AFTER INSERT ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_assignment_decisions_audit AFTER INSERT ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();


CREATE OR REPLACE FUNCTION public.attendance_policy_context(p_effective_from date,p_effective_to date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_setting public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR p_effective_from IS NULL OR
  (p_effective_to IS NOT NULL AND p_effective_to<p_effective_from) OR NOT(
   public.has_permission('attendance','view') OR
   public.has_permission('attendance','manage_schedules') OR
   public.has_permission('attendance','approve_schedules')
  ) THEN
  RAISE EXCEPTION 'Attendance policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_setting FROM public.institutional_policy_settings s
 WHERE s.setting_key='attendance.options' AND s.status IN('active','superseded')
  AND s.value_type='json' AND s.effective_from<=p_effective_from
  AND ((p_effective_to IS NULL AND s.effective_to IS NULL) OR
       (p_effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=p_effective_to)))
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'One approved Attendance policy version must cover the entire effective period.'; END IF;
 RETURN jsonb_build_object('id',v_setting.id,'options',v_setting.value_text::jsonb);
END $$;
ALTER FUNCTION public.attendance_policy_context(date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_policy_context(date,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_policy_context(date,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.attendance_employee_options()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments')
  OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance assignment employee access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
  'id',e.id,'employee_number',e.employee_number,'full_name',e.full_name
 ) ORDER BY e.employee_number),'[]'::jsonb)
 INTO v_result FROM public.hr_employees e
 WHERE e.archived_at IS NULL;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_employee_options() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_employee_options() FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_employee_options() TO authenticated;

    OR NULLIF(btrim(v_shift->>'shift_type'),'') IS NULL
    OR NOT(v_shift ? 'break_minutes') THEN
    RAISE EXCEPTION 'Each shift requires valid start/end times, end_day_offset and explicit break_minutes (number or null).';
   END IF;
   v_start:=(v_shift->>'start_time')::time;
   v_end:=(v_shift->>'end_time')::time;
   v_offset:=(v_shift->>'end_day_offset')::integer;
   IF (v_offset=0 AND v_end<=v_start) OR (v_offset=1 AND v_end>v_start) THEN
    RAISE EXCEPTION 'Shift end time and end_day_offset do not describe a valid same-day or overnight interval.';
   END IF;
   IF v_offset=1 AND v_policy->'allow_overnight_shifts' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'Overnight shifts require an explicit approved Attendance policy setting.';
   END IF;
   IF jsonb_typeof(v_shift->'break_minutes') NOT IN('number','null')
    OR (jsonb_typeof(v_shift->'break_minutes')='number' AND ((v_shift->>'break_minutes')::numeric<0 OR trunc((v_shift->>'break_minutes')::numeric)<>(v_shift->>'break_minutes')::numeric)) THEN
    RAISE EXCEPTION 'break_minutes must be a nonnegative whole number or null.';
   END IF;
  END LOOP;
 END LOOP;
 IF cardinality(v_seen)<>7 THEN RAISE EXCEPTION 'All seven weekdays must be explicitly defined.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_work_schedule() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_work_schedule() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_work_schedule_validate BEFORE INSERT ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_work_schedule();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_schedule public.attendance_work_schedules%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_schedules') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide work schedules.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_schedule FROM public.attendance_work_schedules WHERE id=NEW.schedule_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Work schedule not found.'; END IF;
 IF v_schedule.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The schedule creator cannot approve or reject their own schedule.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_work_schedule_decisions d WHERE d.schedule_id=NEW.schedule_id) THEN
  RAISE EXCEPTION 'This work schedule has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_work_schedule_decision_validate BEFORE INSERT ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_assignment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_schedule public.attendance_work_schedules%ROWTYPE; v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to create schedule assignments.' USING ERRCODE='42501';
 END IF;
 SELECT s.* INTO v_schedule FROM public.attendance_work_schedules s
 JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=s.id AND d.decision='approved'
 WHERE s.id=NEW.schedule_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved work schedule can be assigned.'; END IF;
 IF NEW.effective_from<v_schedule.effective_from OR
  (v_schedule.effective_to IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_schedule.effective_to)) THEN
  RAISE EXCEPTION 'Assignment dates must be within the approved schedule effective dates.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR
  (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Schedule assignment dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_assignment() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_assignment() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_assignment_validate BEFORE INSERT ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_assignment();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_assignment_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_schedule_assignments%ROWTYPE; v_policy jsonb;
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
 IF NEW.decision='approved' THEN
  SELECT s.value_text::jsonb INTO v_policy FROM public.attendance_work_schedules w
  JOIN public.institutional_policy_settings s ON s.id=w.policy_setting_id
  WHERE w.id=v_assignment.schedule_id;
  IF v_policy->'allow_overlapping_schedule_assignments' IS NULL OR jsonb_typeof(v_policy->'allow_overlapping_schedule_assignments')<>'boolean' THEN
   RAISE EXCEPTION 'The approved Attendance policy must explicitly define whether overlapping schedule assignments are allowed.';
  END IF;
  IF v_policy->'allow_overlapping_schedule_assignments'='false'::jsonb AND EXISTS(
   SELECT 1 FROM public.attendance_schedule_assignments a
   JOIN public.attendance_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   WHERE a.employee_id=v_assignment.employee_id AND a.id<>v_assignment.id
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'The employee already has an approved schedule assignment during this period.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_assignment_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_assignment_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_assignment_decision_validate BEFORE INSERT ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_assignment_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance schedule and decision history is append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_history_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_history_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedules_append_only BEFORE UPDATE OR DELETE ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_schedule_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_assignments_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_assignment_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();

CREATE TRIGGER attendance_schedules_audit AFTER INSERT ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_schedule_decisions_audit AFTER INSERT ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_assignments_audit AFTER INSERT ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_assignment_decisions_audit AFTER INSERT ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();


CREATE OR REPLACE FUNCTION public.attendance_policy_context(p_effective_from date,p_effective_to date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_setting public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR p_effective_from IS NULL OR
  (p_effective_to IS NOT NULL AND p_effective_to<p_effective_from) OR NOT(
   public.has_permission('attendance','view') OR
   public.has_permission('attendance','manage_schedules') OR
   public.has_permission('attendance','approve_schedules')
  ) THEN
  RAISE EXCEPTION 'Attendance policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_setting FROM public.institutional_policy_settings s
 WHERE s.setting_key='attendance.options' AND s.status IN('active','superseded')
  AND s.value_type='json' AND s.effective_from<=p_effective_from
  AND ((p_effective_to IS NULL AND s.effective_to IS NULL) OR
       (p_effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=p_effective_to)))
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'One approved Attendance policy version must cover the entire effective period.'; END IF;
 RETURN jsonb_build_object('id',v_setting.id,'options',v_setting.value_text::jsonb);
END $$;
ALTER FUNCTION public.attendance_policy_context(date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_policy_context(date,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_policy_context(date,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.attendance_employee_options()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments')
  OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance assignment employee access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
  'id',e.id,'employee_number',e.employee_number,'full_name',e.full_name
 ) ORDER BY e.employee_number),'[]'::jsonb)
 INTO v_result FROM public.hr_employees e
 WHERE e.archived_at IS NULL;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_employee_options() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_employee_options() FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_employee_options() TO authenticated;

   OR jsonb_typeof(v_weekday->'shifts') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'Each weekday requires an ISO weekday number and a shifts array.';
  END IF;
  v_day:=(v_weekday->>'weekday')::integer;
  IF v_day=ANY(v_seen) THEN RAISE EXCEPTION 'Each weekday may appear only once.'; END IF;
  v_seen:=array_append(v_seen,v_day);
  v_count:=jsonb_array_length(v_weekday->'shifts');
  IF v_count>1 AND v_policy->'allow_split_shifts' IS DISTINCT FROM 'true'::jsonb THEN
   RAISE EXCEPTION 'Split shifts require an explicit approved Attendance policy setting.';
  END IF;
  FOR v_shift IN SELECT value FROM jsonb_array_elements(v_weekday->'shifts') LOOP
   IF jsonb_typeof(v_shift) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Each shift must be a JSON object.';
   END IF;
   IF COALESCE(v_shift->>'start_time','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' THEN
    RAISE EXCEPTION 'Each shift requires a valid start_time.';
   END IF;
   IF COALESCE(v_shift->>'end_time','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' THEN
    RAISE EXCEPTION 'Each shift requires a valid end_time.';
   END IF;
   IF COALESCE(v_shift->>'end_day_offset','') NOT IN('0','1') THEN
    RAISE EXCEPTION 'Each shift requires end_day_offset 0 or 1.';
   END IF;
   IF NULLIF(btrim(v_shift->>'shift_type'),'') IS NULL THEN
    RAISE EXCEPTION 'Each shift requires a configured shift_type.';
   END IF;
   IF NOT(v_shift ? 'break_minutes') THEN
    RAISE EXCEPTION 'Each shift requires an explicit break_minutes value or null.';
   END IF;
   IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_policy->'shift_types') x WHERE x->>'value'=v_shift->>'shift_type') THEN
    RAISE EXCEPTION 'Each shift type must match the approved Attendance policy.';
   END IF;
   v_start:=(v_shift->>'start_time')::time;
   v_end:=(v_shift->>'end_time')::time;
   v_offset:=(v_shift->>'end_day_offset')::integer;
   IF (v_offset=0 AND v_end<=v_start) OR (v_offset=1 AND v_end>v_start) THEN
    RAISE EXCEPTION 'Shift end time and end_day_offset do not describe a valid same-day or overnight interval.';
   END IF;
   IF v_offset=1 AND v_policy->'allow_overnight_shifts' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'Overnight shifts require an explicit approved Attendance policy setting.';
   END IF;
   IF jsonb_typeof(v_shift->'break_minutes') NOT IN('number','null')
    OR (jsonb_typeof(v_shift->'break_minutes')='number' AND ((v_shift->>'break_minutes')::numeric<0 OR trunc((v_shift->>'break_minutes')::numeric)<>(v_shift->>'break_minutes')::numeric)) THEN
    RAISE EXCEPTION 'break_minutes must be a nonnegative whole number or null.';
   END IF;
  END LOOP;
 END LOOP;
 IF cardinality(v_seen)<>7 THEN RAISE EXCEPTION 'All seven weekdays must be explicitly defined.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_work_schedule() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_work_schedule() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_work_schedule_validate BEFORE INSERT ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_work_schedule();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_schedule public.attendance_work_schedules%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_schedules') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide work schedules.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_schedule FROM public.attendance_work_schedules WHERE id=NEW.schedule_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Work schedule not found.'; END IF;
 IF v_schedule.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The schedule creator cannot approve or reject their own schedule.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_work_schedule_decisions d WHERE d.schedule_id=NEW.schedule_id) THEN
  RAISE EXCEPTION 'This work schedule has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_work_schedule_decision_validate BEFORE INSERT ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_assignment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_schedule public.attendance_work_schedules%ROWTYPE; v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to create schedule assignments.' USING ERRCODE='42501';
 END IF;
 SELECT s.* INTO v_schedule FROM public.attendance_work_schedules s
 JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=s.id AND d.decision='approved'
 WHERE s.id=NEW.schedule_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved work schedule can be assigned.'; END IF;
 IF NEW.effective_from<v_schedule.effective_from OR
  (v_schedule.effective_to IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_schedule.effective_to)) THEN
  RAISE EXCEPTION 'Assignment dates must be within the approved schedule effective dates.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR
  (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Schedule assignment dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_assignment() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_assignment() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_assignment_validate BEFORE INSERT ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_assignment();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_assignment_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_schedule_assignments%ROWTYPE; v_policy jsonb;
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
 IF NEW.decision='approved' THEN
  SELECT s.value_text::jsonb INTO v_policy FROM public.attendance_work_schedules w
  JOIN public.institutional_policy_settings s ON s.id=w.policy_setting_id
  WHERE w.id=v_assignment.schedule_id;
  IF v_policy->'allow_overlapping_schedule_assignments' IS NULL OR jsonb_typeof(v_policy->'allow_overlapping_schedule_assignments')<>'boolean' THEN
   RAISE EXCEPTION 'The approved Attendance policy must explicitly define whether overlapping schedule assignments are allowed.';
  END IF;
  IF v_policy->'allow_overlapping_schedule_assignments'='false'::jsonb AND EXISTS(
   SELECT 1 FROM public.attendance_schedule_assignments a
   JOIN public.attendance_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   WHERE a.employee_id=v_assignment.employee_id AND a.id<>v_assignment.id
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'The employee already has an approved schedule assignment during this period.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_assignment_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_assignment_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_assignment_decision_validate BEFORE INSERT ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_assignment_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance schedule and decision history is append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_history_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_history_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedules_append_only BEFORE UPDATE OR DELETE ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_schedule_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_assignments_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_assignment_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();

CREATE TRIGGER attendance_schedules_audit AFTER INSERT ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_schedule_decisions_audit AFTER INSERT ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_assignments_audit AFTER INSERT ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_assignment_decisions_audit AFTER INSERT ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();


CREATE OR REPLACE FUNCTION public.attendance_policy_context(p_effective_from date,p_effective_to date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_setting public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR p_effective_from IS NULL OR
  (p_effective_to IS NOT NULL AND p_effective_to<p_effective_from) OR NOT(
   public.has_permission('attendance','view') OR
   public.has_permission('attendance','manage_schedules') OR
   public.has_permission('attendance','approve_schedules')
  ) THEN
  RAISE EXCEPTION 'Attendance policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_setting FROM public.institutional_policy_settings s
 WHERE s.setting_key='attendance.options' AND s.status IN('active','superseded')
  AND s.value_type='json' AND s.effective_from<=p_effective_from
  AND ((p_effective_to IS NULL AND s.effective_to IS NULL) OR
       (p_effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=p_effective_to)))
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'One approved Attendance policy version must cover the entire effective period.'; END IF;
 RETURN jsonb_build_object('id',v_setting.id,'options',v_setting.value_text::jsonb);
END $$;
ALTER FUNCTION public.attendance_policy_context(date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_policy_context(date,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_policy_context(date,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.attendance_employee_options()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments')
  OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance assignment employee access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
  'id',e.id,'employee_number',e.employee_number,'full_name',e.full_name
 ) ORDER BY e.employee_number),'[]'::jsonb)
 INTO v_result FROM public.hr_employees e
 WHERE e.archived_at IS NULL;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_employee_options() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_employee_options() FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_employee_options() TO authenticated;

    OR NULLIF(btrim(v_shift->>'shift_type'),'') IS NULL
    OR NOT(v_shift ? 'break_minutes') THEN
    RAISE EXCEPTION 'Each shift requires valid start/end times, end_day_offset and explicit break_minutes (number or null).';
   END IF;
   v_start:=(v_shift->>'start_time')::time;
   v_end:=(v_shift->>'end_time')::time;
   v_offset:=(v_shift->>'end_day_offset')::integer;
   IF (v_offset=0 AND v_end<=v_start) OR (v_offset=1 AND v_end>v_start) THEN
    RAISE EXCEPTION 'Shift end time and end_day_offset do not describe a valid same-day or overnight interval.';
   END IF;
   IF v_offset=1 AND v_policy->'allow_overnight_shifts' IS DISTINCT FROM 'true'::jsonb THEN
    RAISE EXCEPTION 'Overnight shifts require an explicit approved Attendance policy setting.';
   END IF;
   IF jsonb_typeof(v_shift->'break_minutes') NOT IN('number','null')
    OR (jsonb_typeof(v_shift->'break_minutes')='number' AND ((v_shift->>'break_minutes')::numeric<0 OR trunc((v_shift->>'break_minutes')::numeric)<>(v_shift->>'break_minutes')::numeric)) THEN
    RAISE EXCEPTION 'break_minutes must be a nonnegative whole number or null.';
   END IF;
  END LOOP;
 END LOOP;
 IF cardinality(v_seen)<>7 THEN RAISE EXCEPTION 'All seven weekdays must be explicitly defined.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_work_schedule() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_work_schedule() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_work_schedule_validate BEFORE INSERT ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_work_schedule();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_schedule public.attendance_work_schedules%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_schedules') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide work schedules.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_schedule FROM public.attendance_work_schedules WHERE id=NEW.schedule_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Work schedule not found.'; END IF;
 IF v_schedule.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The schedule creator cannot approve or reject their own schedule.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_work_schedule_decisions d WHERE d.schedule_id=NEW.schedule_id) THEN
  RAISE EXCEPTION 'This work schedule has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_work_schedule_decision_validate BEFORE INSERT ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_assignment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_schedule public.attendance_work_schedules%ROWTYPE; v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to create schedule assignments.' USING ERRCODE='42501';
 END IF;
 SELECT s.* INTO v_schedule FROM public.attendance_work_schedules s
 JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=s.id AND d.decision='approved'
 WHERE s.id=NEW.schedule_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved work schedule can be assigned.'; END IF;
 IF NEW.effective_from<v_schedule.effective_from OR
  (v_schedule.effective_to IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_schedule.effective_to)) THEN
  RAISE EXCEPTION 'Assignment dates must be within the approved schedule effective dates.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR
  (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Schedule assignment dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_assignment() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_assignment() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_assignment_validate BEFORE INSERT ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_assignment();

CREATE OR REPLACE FUNCTION private.validate_attendance_schedule_assignment_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_schedule_assignments%ROWTYPE; v_policy jsonb;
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
 IF NEW.decision='approved' THEN
  SELECT s.value_text::jsonb INTO v_policy FROM public.attendance_work_schedules w
  JOIN public.institutional_policy_settings s ON s.id=w.policy_setting_id
  WHERE w.id=v_assignment.schedule_id;
  IF v_policy->'allow_overlapping_schedule_assignments' IS NULL OR jsonb_typeof(v_policy->'allow_overlapping_schedule_assignments')<>'boolean' THEN
   RAISE EXCEPTION 'The approved Attendance policy must explicitly define whether overlapping schedule assignments are allowed.';
  END IF;
  IF v_policy->'allow_overlapping_schedule_assignments'='false'::jsonb AND EXISTS(
   SELECT 1 FROM public.attendance_schedule_assignments a
   JOIN public.attendance_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   WHERE a.employee_id=v_assignment.employee_id AND a.id<>v_assignment.id
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'The employee already has an approved schedule assignment during this period.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_schedule_assignment_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_schedule_assignment_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedule_assignment_decision_validate BEFORE INSERT ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_schedule_assignment_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance schedule and decision history is append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_history_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_history_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_schedules_append_only BEFORE UPDATE OR DELETE ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_schedule_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_assignments_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();
CREATE TRIGGER attendance_assignment_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_history_mutation();

CREATE TRIGGER attendance_schedules_audit AFTER INSERT ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_schedule_decisions_audit AFTER INSERT ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_assignments_audit AFTER INSERT ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER attendance_assignment_decisions_audit AFTER INSERT ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();


CREATE OR REPLACE FUNCTION public.attendance_policy_context(p_effective_from date,p_effective_to date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_setting public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR p_effective_from IS NULL OR
  (p_effective_to IS NOT NULL AND p_effective_to<p_effective_from) OR NOT(
   public.has_permission('attendance','view') OR
   public.has_permission('attendance','manage_schedules') OR
   public.has_permission('attendance','approve_schedules')
  ) THEN
  RAISE EXCEPTION 'Attendance policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_setting FROM public.institutional_policy_settings s
 WHERE s.setting_key='attendance.options' AND s.status IN('active','superseded')
  AND s.value_type='json' AND s.effective_from<=p_effective_from
  AND ((p_effective_to IS NULL AND s.effective_to IS NULL) OR
       (p_effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=p_effective_to)))
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'One approved Attendance policy version must cover the entire effective period.'; END IF;
 RETURN jsonb_build_object('id',v_setting.id,'options',v_setting.value_text::jsonb);
END $$;
ALTER FUNCTION public.attendance_policy_context(date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_policy_context(date,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_policy_context(date,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.attendance_employee_options()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_assignments')
  OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance assignment employee access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
  'id',e.id,'employee_number',e.employee_number,'full_name',e.full_name
 ) ORDER BY e.employee_number),'[]'::jsonb)
 INTO v_result FROM public.hr_employees e
 WHERE e.archived_at IS NULL;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_employee_options() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_employee_options() FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_employee_options() TO authenticated;
