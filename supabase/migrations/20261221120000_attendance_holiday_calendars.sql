-- Configurable holiday calendars and effective-dated employee calendar assignments.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','manage_calendars','Create holiday calendars and holiday entries'),
 ('attendance','approve_calendars','Approve or reject holiday calendars and entries'),
 ('attendance','manage_calendar_assignments','Assign holiday calendars to employees'),
 ('attendance','approve_calendar_assignments','Approve or reject employee holiday calendar assignments')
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
 FOREACH k IN ARRAY ARRAY['allow_overnight_shifts','allow_split_shifts','allow_overlapping_schedule_assignments','allow_overlapping_holidays','allow_overlapping_calendar_assignments','manual_attendance_allowed','attendance_approval_required'] LOOP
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

CREATE OR REPLACE FUNCTION public.attendance_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT(
  public.has_permission('attendance','view') OR
  public.has_permission('attendance','manage_schedules') OR
  public.has_permission('attendance','approve_schedules') OR
  public.has_permission('attendance','manage_assignments') OR
  public.has_permission('attendance','approve_assignments') OR
  public.has_permission('attendance','manage_calendars') OR
  public.has_permission('attendance','approve_calendars') OR
  public.has_permission('attendance','manage_calendar_assignments') OR
  public.has_permission('attendance','approve_calendar_assignments')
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

CREATE OR REPLACE FUNCTION public.attendance_policy_context(p_effective_from date,p_effective_to date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_setting public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR p_effective_from IS NULL OR
  (p_effective_to IS NOT NULL AND p_effective_to<p_effective_from) OR NOT(
   public.has_permission('attendance','view') OR
   public.has_permission('attendance','manage_schedules') OR
   public.has_permission('attendance','approve_schedules') OR
   public.has_permission('attendance','manage_assignments') OR
   public.has_permission('attendance','approve_assignments') OR
   public.has_permission('attendance','record') OR
   public.has_permission('attendance','review') OR
   public.has_permission('attendance','correct') OR
   public.has_permission('attendance','approve_corrections') OR
   public.has_permission('attendance','manage_calendars') OR
   public.has_permission('attendance','approve_calendars') OR
   public.has_permission('attendance','manage_calendar_assignments') OR
   public.has_permission('attendance','approve_calendar_assignments')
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

CREATE TABLE public.attendance_holiday_calendars(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 calendar_code text NOT NULL CHECK(length(btrim(calendar_code)) BETWEEN 1 AND 50),
 version integer NOT NULL CHECK(version>0),
 name text NOT NULL CHECK(length(btrim(name)) BETWEEN 1 AND 200),
 name_ku text CHECK(name_ku IS NULL OR length(name_ku)<=200),
 name_ar text CHECK(name_ar IS NULL OR length(name_ar)<=200),
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(calendar_code,version)
);
CREATE INDEX attendance_holiday_calendars_effective_idx ON public.attendance_holiday_calendars(effective_from,effective_to);

CREATE TABLE public.attendance_holiday_calendar_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 calendar_id uuid NOT NULL UNIQUE REFERENCES public.attendance_holiday_calendars(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.attendance_holiday_entries(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 calendar_id uuid NOT NULL REFERENCES public.attendance_holiday_calendars(id) ON DELETE RESTRICT,
 holiday_type text NOT NULL CHECK(length(btrim(holiday_type)) BETWEEN 1 AND 100),
 name text NOT NULL CHECK(length(btrim(name)) BETWEEN 1 AND 200),
 name_ku text CHECK(name_ku IS NULL OR length(name_ku)<=200),
 name_ar text CHECK(name_ar IS NULL OR length(name_ar)<=200),
 date_start date NOT NULL,
 date_end date NOT NULL CHECK(date_end>=date_start),
 notes text CHECK(notes IS NULL OR length(notes)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX attendance_holiday_entries_calendar_date_idx ON public.attendance_holiday_entries(calendar_id,date_start,date_end);

CREATE TABLE public.attendance_holiday_entry_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 holiday_entry_id uuid NOT NULL UNIQUE REFERENCES public.attendance_holiday_entries(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.attendance_calendar_assignments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 calendar_id uuid NOT NULL REFERENCES public.attendance_holiday_calendars(id) ON DELETE RESTRICT,
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 assignment_note text CHECK(assignment_note IS NULL OR length(assignment_note)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX attendance_calendar_assignments_employee_idx ON public.attendance_calendar_assignments(employee_id,effective_from,effective_to);

CREATE TABLE public.attendance_calendar_assignment_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 assignment_id uuid NOT NULL UNIQUE REFERENCES public.attendance_calendar_assignments(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.attendance_holiday_calendars ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_holiday_calendars FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_holiday_calendar_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_holiday_calendar_decisions FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_holiday_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_holiday_entries FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_holiday_entry_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_holiday_entry_decisions FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_calendar_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_calendar_assignments FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_calendar_assignment_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_calendar_assignment_decisions FORCE ROW LEVEL SECURITY;

REVOKE ALL ON public.attendance_holiday_calendars,public.attendance_holiday_calendar_decisions,
 public.attendance_holiday_entries,public.attendance_holiday_entry_decisions,
 public.attendance_calendar_assignments,public.attendance_calendar_assignment_decisions
 FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.attendance_holiday_calendars,public.attendance_holiday_calendar_decisions,
 public.attendance_holiday_entries,public.attendance_holiday_entry_decisions,
 public.attendance_calendar_assignments,public.attendance_calendar_assignment_decisions TO authenticated;

CREATE POLICY attendance_holiday_calendars_select ON public.attendance_holiday_calendars
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_holiday_calendars_insert ON public.attendance_holiday_calendars
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_calendars') AND created_by=auth.uid());
CREATE POLICY attendance_holiday_calendar_decisions_select ON public.attendance_holiday_calendar_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_holiday_calendar_decisions_insert ON public.attendance_holiday_calendar_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_calendars') AND decided_by=auth.uid());
CREATE POLICY attendance_holiday_entries_select ON public.attendance_holiday_entries
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_holiday_entries_insert ON public.attendance_holiday_entries
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_calendars') AND created_by=auth.uid());
CREATE POLICY attendance_holiday_entry_decisions_select ON public.attendance_holiday_entry_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_holiday_entry_decisions_insert ON public.attendance_holiday_entry_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_calendars') AND decided_by=auth.uid());
CREATE POLICY attendance_calendar_assignments_select ON public.attendance_calendar_assignments
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_calendar_assignments_insert ON public.attendance_calendar_assignments
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_calendar_assignments') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_calendar_assignment_decisions_select ON public.attendance_calendar_assignment_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_calendar_assignment_decisions_insert ON public.attendance_calendar_assignment_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_calendar_assignments') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_holiday_calendar()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_next_version integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_calendars') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to create holiday calendars.' USING ERRCODE='42501';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(NEW.calendar_code,0));
 SELECT COALESCE(max(c.version),0)+1 INTO v_next_version FROM public.attendance_holiday_calendars c WHERE c.calendar_code=NEW.calendar_code;
 NEW.version:=v_next_version;
 IF EXISTS(
  SELECT 1 FROM public.attendance_holiday_calendars c
  WHERE c.calendar_code=NEW.calendar_code AND c.effective_from=NEW.effective_from
   AND c.effective_to IS NOT DISTINCT FROM NEW.effective_to
   AND NOT EXISTS(SELECT 1 FROM public.attendance_holiday_calendar_decisions d WHERE d.calendar_id=c.id AND d.decision='rejected')
 ) THEN RAISE EXCEPTION 'A holiday calendar version with the same code and exact effective period already exists.'; END IF;
 IF NOT EXISTS(
  SELECT 1 FROM public.institutional_policy_settings s
  WHERE s.id=NEW.policy_setting_id AND s.setting_key='attendance.options'
   AND s.status IN('active','superseded') AND s.value_type='json'
   AND s.effective_from<=NEW.effective_from
   AND ((NEW.effective_to IS NULL AND s.effective_to IS NULL) OR
        (NEW.effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=NEW.effective_to)))
 ) THEN RAISE EXCEPTION 'One approved Attendance policy version must cover the entire holiday calendar period.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_holiday_calendar() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_holiday_calendar() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_holiday_calendar_validate BEFORE INSERT ON public.attendance_holiday_calendars
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_holiday_calendar();

CREATE OR REPLACE FUNCTION private.validate_attendance_holiday_calendar_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_calendar public.attendance_holiday_calendars%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_calendars') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide holiday calendars.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_calendar FROM public.attendance_holiday_calendars WHERE id=NEW.calendar_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Holiday calendar not found.'; END IF;
 IF v_calendar.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The calendar creator cannot approve or reject their own calendar.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_holiday_calendar_decisions d WHERE d.calendar_id=NEW.calendar_id) THEN
  RAISE EXCEPTION 'This holiday calendar has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_holiday_calendar_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_holiday_calendar_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_holiday_calendar_decision_validate BEFORE INSERT ON public.attendance_holiday_calendar_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_holiday_calendar_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_holiday_entry()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_calendar public.attendance_holiday_calendars%ROWTYPE; v_policy jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_calendars') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to create holiday entries.' USING ERRCODE='42501';
 END IF;
 SELECT c.* INTO v_calendar FROM public.attendance_holiday_calendars c
 JOIN public.attendance_holiday_calendar_decisions d ON d.calendar_id=c.id AND d.decision='approved'
 WHERE c.id=NEW.calendar_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved holiday calendar can receive holiday entries.'; END IF;
 IF NEW.date_start<v_calendar.effective_from OR
  (v_calendar.effective_to IS NOT NULL AND NEW.date_end>v_calendar.effective_to) THEN
  RAISE EXCEPTION 'Holiday dates must be within the approved calendar effective period.';
 END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s WHERE s.id=v_calendar.policy_setting_id;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_policy->'holiday_types') x WHERE x->>'value'=NEW.holiday_type) THEN
  RAISE EXCEPTION 'Holiday type must match an approved Attendance policy option.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_holiday_entry() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_holiday_entry() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_holiday_entry_validate BEFORE INSERT ON public.attendance_holiday_entries
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_holiday_entry();

CREATE OR REPLACE FUNCTION private.validate_attendance_holiday_entry_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_entry public.attendance_holiday_entries%ROWTYPE; v_calendar public.attendance_holiday_calendars%ROWTYPE; v_policy jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_calendars') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide holiday entries.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_entry FROM public.attendance_holiday_entries WHERE id=NEW.holiday_entry_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Holiday entry not found.'; END IF;
 IF v_entry.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The holiday entry creator cannot approve or reject their own entry.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_holiday_entry_decisions d WHERE d.holiday_entry_id=NEW.holiday_entry_id) THEN
  RAISE EXCEPTION 'This holiday entry has already been decided.';
 END IF;
 IF NEW.decision='approved' THEN
  SELECT c.* INTO v_calendar FROM public.attendance_holiday_calendars c WHERE c.id=v_entry.calendar_id FOR UPDATE;
  SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s WHERE s.id=v_calendar.policy_setting_id;
  IF jsonb_typeof(v_policy->'allow_overlapping_holidays') IS DISTINCT FROM 'boolean' THEN
   RAISE EXCEPTION 'The approved Attendance policy must explicitly define whether holiday date ranges may overlap.';
  END IF;
  IF v_policy->'allow_overlapping_holidays'='false'::jsonb AND EXISTS(
   SELECT 1 FROM public.attendance_holiday_entries h
   JOIN public.attendance_holiday_entry_decisions d ON d.holiday_entry_id=h.id AND d.decision='approved'
   WHERE h.calendar_id=v_entry.calendar_id AND h.id<>v_entry.id
    AND h.date_start<=v_entry.date_end AND h.date_end>=v_entry.date_start
  ) THEN RAISE EXCEPTION 'This holiday date range overlaps another approved entry in the same calendar.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_holiday_entry_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_holiday_entry_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_holiday_entry_decision_validate BEFORE INSERT ON public.attendance_holiday_entry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_holiday_entry_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_calendar_assignment()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_calendar public.attendance_holiday_calendars%ROWTYPE; v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_calendar_assignments')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to assign holiday calendars.' USING ERRCODE='42501';
 END IF;
 SELECT c.* INTO v_calendar FROM public.attendance_holiday_calendars c
 JOIN public.attendance_holiday_calendar_decisions d ON d.calendar_id=c.id AND d.decision='approved'
 WHERE c.id=NEW.calendar_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved holiday calendar can be assigned.'; END IF;
 IF NEW.effective_from<v_calendar.effective_from OR
  (v_calendar.effective_to IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_calendar.effective_to)) THEN
  RAISE EXCEPTION 'Calendar assignment dates must be within the approved calendar effective period.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees e WHERE e.id=NEW.employee_id AND e.archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR
  (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Calendar assignment dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_calendar_assignment() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_calendar_assignment() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_calendar_assignment_validate BEFORE INSERT ON public.attendance_calendar_assignments
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_calendar_assignment();

CREATE OR REPLACE FUNCTION private.validate_attendance_calendar_assignment_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_calendar_assignments%ROWTYPE; v_calendar public.attendance_holiday_calendars%ROWTYPE; v_policy jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_calendar_assignments') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide calendar assignments.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_assignment FROM public.attendance_calendar_assignments WHERE id=NEW.assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Calendar assignment not found.'; END IF;
 IF v_assignment.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The assignment creator cannot approve or reject their own calendar assignment.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_calendar_assignment_decisions d WHERE d.assignment_id=NEW.assignment_id) THEN
  RAISE EXCEPTION 'This calendar assignment has already been decided.';
 END IF;
 IF NEW.decision='approved' THEN
  PERFORM 1 FROM public.hr_employees e WHERE e.id=v_assignment.employee_id FOR UPDATE;
  SELECT c.* INTO v_calendar FROM public.attendance_holiday_calendars c WHERE c.id=v_assignment.calendar_id;
  SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s WHERE s.id=v_calendar.policy_setting_id;
  IF jsonb_typeof(v_policy->'allow_overlapping_calendar_assignments') IS DISTINCT FROM 'boolean' THEN
   RAISE EXCEPTION 'The approved Attendance policy must explicitly define whether employee calendar assignments may overlap.';
  END IF;
  IF v_policy->'allow_overlapping_calendar_assignments'='false'::jsonb AND EXISTS(
   SELECT 1 FROM public.attendance_calendar_assignments a
   JOIN public.attendance_calendar_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   WHERE a.employee_id=v_assignment.employee_id AND a.id<>v_assignment.id
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'The employee already has an approved holiday calendar assignment during this period.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_calendar_assignment_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_calendar_assignment_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_calendar_assignment_decision_validate BEFORE INSERT ON public.attendance_calendar_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_calendar_assignment_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_calendar_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance holiday calendars, entries and assignments are append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_calendar_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_calendar_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_holiday_calendars_append_only BEFORE UPDATE OR DELETE ON public.attendance_holiday_calendars
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calendar_mutation();
CREATE TRIGGER attendance_holiday_calendar_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_holiday_calendar_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calendar_mutation();
CREATE TRIGGER attendance_holiday_entries_append_only BEFORE UPDATE OR DELETE ON public.attendance_holiday_entries
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calendar_mutation();
CREATE TRIGGER attendance_holiday_entry_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_holiday_entry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calendar_mutation();
CREATE TRIGGER attendance_calendar_assignments_append_only BEFORE UPDATE OR DELETE ON public.attendance_calendar_assignments
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calendar_mutation();
CREATE TRIGGER attendance_calendar_assignment_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_calendar_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_calendar_mutation();

CREATE TRIGGER attendance_holiday_calendars_audit AFTER INSERT ON public.attendance_holiday_calendars
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_holiday_calendar_decisions_audit AFTER INSERT ON public.attendance_holiday_calendar_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_holiday_entries_audit AFTER INSERT ON public.attendance_holiday_entries
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_holiday_entry_decisions_audit AFTER INSERT ON public.attendance_holiday_entry_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_calendar_assignments_audit AFTER INSERT ON public.attendance_calendar_assignments
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_calendar_assignment_decisions_audit AFTER INSERT ON public.attendance_calendar_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE VIEW public.attendance_effective_holidays WITH (security_invoker=true) AS
SELECT h.id,h.calendar_id,c.calendar_code,c.version AS calendar_version,h.holiday_type,
 h.name,h.name_ku,h.name_ar,h.date_start,h.date_end,h.notes,h.created_by,h.created_at,
 d.decided_by AS approved_by,d.decided_at AS approved_at
FROM public.attendance_holiday_entries h
JOIN public.attendance_holiday_entry_decisions d ON d.holiday_entry_id=h.id AND d.decision='approved'
JOIN public.attendance_holiday_calendars c ON c.id=h.calendar_id
JOIN public.attendance_holiday_calendar_decisions cd ON cd.calendar_id=c.id AND cd.decision='approved';
GRANT SELECT ON public.attendance_effective_holidays TO authenticated;
