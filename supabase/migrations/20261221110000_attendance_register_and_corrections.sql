-- Manual Attendance register with explicit policy gating, maker-checker review and append-only corrections.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','record','Create manual attendance records'),
 ('attendance','review','Approve or reject attendance records'),
 ('attendance','correct','Request attendance record corrections'),
 ('attendance','approve_corrections','Approve or reject attendance corrections')
ON CONFLICT(module,action) DO NOTHING;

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
   public.has_permission('attendance','record') OR
   public.has_permission('attendance','review') OR
   public.has_permission('attendance','correct') OR
   public.has_permission('attendance','approve_corrections')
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

CREATE OR REPLACE FUNCTION public.attendance_record_employee_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_result jsonb;
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR
  NOT public.has_permission('attendance','record') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance employee access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
  'id',e.id,'employee_number',e.employee_number,'full_name',e.full_name
 ) ORDER BY e.employee_number),'[]'::jsonb)
 INTO v_result FROM public.hr_employees e
 WHERE e.archived_at IS NULL AND e.appointment_date<=p_on_date
  AND (e.separation_date IS NULL OR e.separation_date>=p_on_date);
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_record_employee_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_record_employee_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_record_employee_options(date) TO authenticated;

CREATE TABLE public.attendance_daily_records(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 attendance_date date NOT NULL,
 version integer NOT NULL CHECK(version>0),
 schedule_assignment_id uuid REFERENCES public.attendance_schedule_assignments(id) ON DELETE RESTRICT,
 attendance_status text NOT NULL CHECK(length(btrim(attendance_status)) BETWEEN 1 AND 100),
 sessions jsonb NOT NULL DEFAULT '[]'::jsonb,
 notes text CHECK(notes IS NULL OR length(notes)<=2000),
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 approval_required boolean NOT NULL,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(employee_id,attendance_date,version),
 CHECK(jsonb_typeof(sessions)='array')
);
CREATE INDEX attendance_daily_records_date_idx ON public.attendance_daily_records(attendance_date,employee_id,version DESC);

CREATE TABLE public.attendance_daily_record_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 record_id uuid NOT NULL UNIQUE REFERENCES public.attendance_daily_records(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.attendance_daily_record_correction_requests(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 record_id uuid NOT NULL REFERENCES public.attendance_daily_records(id) ON DELETE RESTRICT,
 proposed_status text NOT NULL CHECK(length(btrim(proposed_status)) BETWEEN 1 AND 100),
 proposed_sessions jsonb NOT NULL CHECK(jsonb_typeof(proposed_sessions)='array'),
 proposed_notes text CHECK(proposed_notes IS NULL OR length(proposed_notes)<=2000),
 reason text NOT NULL CHECK(length(btrim(reason)) BETWEEN 1 AND 2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX attendance_daily_correction_record_idx ON public.attendance_daily_record_correction_requests(record_id,created_at DESC);

CREATE TABLE public.attendance_daily_record_correction_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 correction_request_id uuid NOT NULL UNIQUE REFERENCES public.attendance_daily_record_correction_requests(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.attendance_daily_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_daily_records FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_daily_record_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_daily_record_decisions FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_daily_record_correction_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_daily_record_correction_requests FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_daily_record_correction_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_daily_record_correction_decisions FORCE ROW LEVEL SECURITY;

REVOKE ALL ON public.attendance_daily_records,public.attendance_daily_record_decisions,
 public.attendance_daily_record_correction_requests,public.attendance_daily_record_correction_decisions
 FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.attendance_daily_records,public.attendance_daily_record_decisions,
 public.attendance_daily_record_correction_requests,public.attendance_daily_record_correction_decisions TO authenticated;

CREATE POLICY attendance_daily_records_select ON public.attendance_daily_records
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_daily_records_insert ON public.attendance_daily_records
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','record') AND created_by=auth.uid());
CREATE POLICY attendance_daily_decisions_select ON public.attendance_daily_record_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_daily_decisions_insert ON public.attendance_daily_record_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','review') AND decided_by=auth.uid());
CREATE POLICY attendance_daily_corrections_select ON public.attendance_daily_record_correction_requests
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_daily_corrections_insert ON public.attendance_daily_record_correction_requests
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','correct') AND created_by=auth.uid());
CREATE POLICY attendance_daily_correction_decisions_select ON public.attendance_daily_record_correction_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_daily_correction_decisions_insert ON public.attendance_daily_record_correction_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_corrections') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_daily_payload(
 p_employee_id uuid,p_attendance_date date,p_schedule_assignment_id uuid,
 p_attendance_status text,p_sessions jsonb,p_policy_setting_id uuid
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy jsonb; v_status_option jsonb; v_session_requirement text; v_schedule public.attendance_work_schedules%ROWTYPE;
 v_assignment public.attendance_schedule_assignments%ROWTYPE; v_employee public.hr_employees%ROWTYPE;
 v_day jsonb; v_session jsonb; v_start timestamptz; v_end timestamptz; v_previous_end timestamptz;
 v_timezone text; v_weekday integer; v_session_count integer; v_shift_count integer;
BEGIN
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.id=p_policy_setting_id AND s.setting_key='attendance.options'
  AND s.status IN('active','superseded') AND s.value_type='json'
  AND s.effective_from<=p_attendance_date AND (s.effective_to IS NULL OR s.effective_to>=p_attendance_date);
 IF v_policy IS NULL THEN RAISE EXCEPTION 'An approved Attendance policy version covering this date is required.'; END IF;
 IF v_policy->'manual_attendance_allowed' IS DISTINCT FROM 'true'::jsonb THEN
  RAISE EXCEPTION 'Manual attendance entry must be explicitly enabled in the approved policy.';
 END IF;
 IF jsonb_typeof(v_policy->'attendance_approval_required') IS DISTINCT FROM 'boolean' THEN
  RAISE EXCEPTION 'The approved Attendance policy must explicitly define the attendance approval requirement.';
 END IF;
 SELECT value INTO v_status_option FROM jsonb_array_elements(v_policy->'attendance_statuses') WHERE value->>'value'=p_attendance_status;
 IF v_status_option IS NULL THEN RAISE EXCEPTION 'Attendance status must match an approved Attendance policy option.'; END IF;
 v_session_requirement:=v_status_option->>'session_requirement';
 IF v_session_requirement IS NOT NULL AND v_session_requirement NOT IN('required','forbidden','optional') THEN
  RAISE EXCEPTION 'The Attendance status session_requirement must be required, forbidden or optional.';
 END IF;
 IF jsonb_typeof(p_sessions) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Attendance sessions must be a JSON array.'; END IF;
 v_session_count:=jsonb_array_length(p_sessions);
 IF v_session_requirement='required' AND v_session_count=0 THEN RAISE EXCEPTION 'This Attendance status requires at least one session.'; END IF;
 IF v_session_requirement='forbidden' AND v_session_count>0 THEN RAISE EXCEPTION 'This Attendance status does not allow recorded sessions.'; END IF;
 SELECT * INTO v_employee FROM public.hr_employees e
 WHERE e.id=p_employee_id AND e.archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>p_attendance_date OR
  (v_employee.separation_date IS NOT NULL AND v_employee.separation_date<p_attendance_date) THEN
  RAISE EXCEPTION 'Attendance date must fall within the employee employment period.';
 END IF;
 IF p_schedule_assignment_id IS NULL THEN
  IF v_session_count>0 THEN RAISE EXCEPTION 'Recorded check-in/out sessions require an approved schedule assignment.'; END IF;
 ELSE
  SELECT a.* INTO v_assignment FROM public.attendance_schedule_assignments a
  JOIN public.attendance_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
  WHERE a.id=p_schedule_assignment_id AND a.employee_id=p_employee_id
   AND a.effective_from<=p_attendance_date AND (a.effective_to IS NULL OR a.effective_to>=p_attendance_date);
  IF NOT FOUND THEN RAISE EXCEPTION 'Select an approved schedule assignment covering this employee and date.'; END IF;
  SELECT w.* INTO v_schedule FROM public.attendance_work_schedules w WHERE w.id=v_assignment.schedule_id;
  v_timezone:=v_schedule.time_zone;
  v_weekday:=extract(isodow FROM p_attendance_date)::integer;
  SELECT value INTO v_day FROM jsonb_array_elements(v_schedule.weekly_pattern) WHERE (value->>'weekday')::integer=v_weekday;
  v_shift_count:=jsonb_array_length(v_day->'shifts');
  IF v_session_count>v_shift_count THEN RAISE EXCEPTION 'Recorded sessions cannot exceed the configured shifts for this weekday.'; END IF;
  IF v_session_count>1 AND v_policy->'allow_split_shifts' IS DISTINCT FROM 'true'::jsonb THEN
   RAISE EXCEPTION 'Multiple attendance sessions require an explicit approved split-shift setting.';
  END IF;
 END IF;
 v_previous_end:=NULL;
 FOR v_session IN SELECT value FROM jsonb_array_elements(p_sessions) LOOP
  IF jsonb_typeof(v_session) IS DISTINCT FROM 'object' THEN
   RAISE EXCEPTION 'Each attendance session must be a JSON object.';
  END IF;
  IF COALESCE(v_session->>'check_in_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})$' THEN
   RAISE EXCEPTION 'Each session check-in requires an ISO timestamp with an explicit timezone offset.';
  END IF;
  IF COALESCE(v_session->>'check_out_at','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})$' THEN
   RAISE EXCEPTION 'Each session check-out requires an ISO timestamp with an explicit timezone offset.';
  END IF;
  v_start:=(v_session->>'check_in_at')::timestamptz;
  v_end:=(v_session->>'check_out_at')::timestamptz;
  IF v_start>=v_end OR (v_previous_end IS NOT NULL AND v_start<=v_previous_end) THEN
   RAISE EXCEPTION 'Attendance sessions must be chronological, positive and non-overlapping.';
  END IF;
  IF p_schedule_assignment_id IS NULL THEN RAISE EXCEPTION 'Attendance sessions require a schedule assignment.'; END IF;
  IF (v_start AT TIME ZONE v_timezone)::date<>p_attendance_date THEN
   RAISE EXCEPTION 'Session check-in must occur on the attendance work date in the assigned schedule time zone.';
  END IF;
  IF (v_end AT TIME ZONE v_timezone)::date NOT IN(p_attendance_date,p_attendance_date+1) THEN
   RAISE EXCEPTION 'Session check-out must occur on the work date or the following date in the assigned schedule time zone.';
  END IF;
  IF (v_end AT TIME ZONE v_timezone)::date=p_attendance_date+1 THEN
   IF v_policy->'allow_overnight_shifts' IS DISTINCT FROM 'true'::jsonb OR
    NOT EXISTS(SELECT 1 FROM jsonb_array_elements(v_day->'shifts') x WHERE x->>'end_day_offset'='1') THEN
    RAISE EXCEPTION 'Next-day check-out requires an approved overnight shift in the assigned schedule.';
   END IF;
  END IF;
  v_previous_end:=v_end;
 END LOOP;
END $$;
ALTER FUNCTION private.validate_attendance_daily_payload(uuid,date,uuid,text,jsonb,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_daily_payload(uuid,date,uuid,text,jsonb,uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_daily_record()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy jsonb; v_next_version integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','record') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to record attendance.' USING ERRCODE='42501';
 END IF;
 PERFORM private.validate_attendance_daily_payload(NEW.employee_id,NEW.attendance_date,NEW.schedule_assignment_id,NEW.attendance_status,NEW.sessions,NEW.policy_setting_id);
 SELECT COALESCE(max(r.version),0)+1 INTO v_next_version FROM public.attendance_daily_records r
 WHERE r.employee_id=NEW.employee_id AND r.attendance_date=NEW.attendance_date;
 NEW.version:=v_next_version;
 IF EXISTS(
  SELECT 1 FROM public.attendance_daily_records r
  WHERE r.employee_id=NEW.employee_id AND r.attendance_date=NEW.attendance_date
   AND (NOT r.approval_required OR NOT EXISTS(
    SELECT 1 FROM public.attendance_daily_record_decisions d WHERE d.record_id=r.id
   ) OR EXISTS(SELECT 1 FROM public.attendance_daily_record_decisions d WHERE d.record_id=r.id AND d.decision='approved'))
 ) THEN
  RAISE EXCEPTION 'An effective or pending attendance record already exists for this employee and date.';
 END IF;
 SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s WHERE s.id=NEW.policy_setting_id;
 NEW.approval_required:=(v_policy->>'attendance_approval_required')::boolean;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_daily_record() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_daily_record() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_daily_record_validate BEFORE INSERT ON public.attendance_daily_records
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_daily_record();

CREATE OR REPLACE FUNCTION private.validate_attendance_daily_record_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_record public.attendance_daily_records%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','review') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to review attendance records.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_record FROM public.attendance_daily_records WHERE id=NEW.record_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Attendance record not found.'; END IF;
 IF v_record.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The attendance record creator cannot approve or reject their own record.'; END IF;
 IF NOT v_record.approval_required THEN RAISE EXCEPTION 'This attendance record does not require an approval decision.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_daily_record_decisions d WHERE d.record_id=NEW.record_id) THEN
  RAISE EXCEPTION 'This attendance record has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_daily_record_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_daily_record_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_daily_record_decision_validate BEFORE INSERT ON public.attendance_daily_record_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_daily_record_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_daily_correction()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_record public.attendance_daily_records%ROWTYPE; v_decision text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','correct') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to request attendance corrections.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_record FROM public.attendance_daily_records WHERE id=NEW.record_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Attendance record not found.'; END IF;
 SELECT d.decision INTO v_decision FROM public.attendance_daily_record_decisions d WHERE d.record_id=NEW.record_id;
 IF v_record.approval_required AND v_decision IS DISTINCT FROM 'approved' THEN
  RAISE EXCEPTION 'Only an approved attendance record can be corrected.';
 END IF;
 IF v_decision='rejected' THEN RAISE EXCEPTION 'A rejected attendance record cannot be corrected.'; END IF;
 IF EXISTS(
  SELECT 1 FROM public.attendance_daily_record_correction_requests r
  WHERE r.record_id=NEW.record_id AND NOT EXISTS(
   SELECT 1 FROM public.attendance_daily_record_correction_decisions d WHERE d.correction_request_id=r.id
  )
 ) THEN RAISE EXCEPTION 'An attendance correction request is already pending for this record.'; END IF;
 PERFORM private.validate_attendance_daily_payload(v_record.employee_id,v_record.attendance_date,v_record.schedule_assignment_id,NEW.proposed_status,NEW.proposed_sessions,v_record.policy_setting_id);
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_daily_correction() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_daily_correction() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_daily_correction_validate BEFORE INSERT ON public.attendance_daily_record_correction_requests
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_daily_correction();

CREATE OR REPLACE FUNCTION private.validate_attendance_daily_correction_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_request public.attendance_daily_record_correction_requests%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_corrections') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide attendance corrections.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_request FROM public.attendance_daily_record_correction_requests WHERE id=NEW.correction_request_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Attendance correction request not found.'; END IF;
 IF v_request.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The correction requester cannot approve or reject their own correction.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_daily_record_correction_decisions d WHERE d.correction_request_id=NEW.correction_request_id) THEN
  RAISE EXCEPTION 'This attendance correction has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_daily_correction_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_daily_correction_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_daily_correction_decision_validate BEFORE INSERT ON public.attendance_daily_record_correction_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_daily_correction_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_daily_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance records, decisions and corrections are append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_daily_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_daily_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_daily_records_append_only BEFORE UPDATE OR DELETE ON public.attendance_daily_records
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_daily_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_daily_record_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_daily_corrections_append_only BEFORE UPDATE OR DELETE ON public.attendance_daily_record_correction_requests
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_daily_correction_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_daily_record_correction_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();

CREATE OR REPLACE FUNCTION private.audit_attendance_record()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description)
 VALUES(auth.uid(),TG_OP,'attendance',TG_TABLE_NAME,NEW.id,TG_OP||' operation on '||TG_TABLE_NAME);
 RETURN NEW;
END $$;
ALTER FUNCTION private.audit_attendance_record() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.audit_attendance_record() FROM PUBLIC,anon,authenticated,service_role;

DROP TRIGGER IF EXISTS attendance_schedules_audit ON public.attendance_work_schedules;
DROP TRIGGER IF EXISTS attendance_schedule_decisions_audit ON public.attendance_work_schedule_decisions;
DROP TRIGGER IF EXISTS attendance_assignments_audit ON public.attendance_schedule_assignments;
DROP TRIGGER IF EXISTS attendance_assignment_decisions_audit ON public.attendance_schedule_assignment_decisions;
CREATE TRIGGER attendance_schedules_audit AFTER INSERT ON public.attendance_work_schedules
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_schedule_decisions_audit AFTER INSERT ON public.attendance_work_schedule_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_assignments_audit AFTER INSERT ON public.attendance_schedule_assignments
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_assignment_decisions_audit AFTER INSERT ON public.attendance_schedule_assignment_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE TRIGGER attendance_daily_records_audit AFTER INSERT ON public.attendance_daily_records
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_daily_decisions_audit AFTER INSERT ON public.attendance_daily_record_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_daily_corrections_audit AFTER INSERT ON public.attendance_daily_record_correction_requests
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_daily_correction_decisions_audit AFTER INSERT ON public.attendance_daily_record_correction_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE VIEW public.attendance_effective_daily_records WITH (security_invoker=true) AS
SELECT r.id,r.employee_id,r.attendance_date,r.version,r.schedule_assignment_id,
 COALESCE(c.proposed_status,r.attendance_status) AS attendance_status,
 CASE WHEN c.id IS NULL THEN r.sessions ELSE c.proposed_sessions END AS sessions,
 CASE WHEN c.id IS NULL THEN r.notes ELSE c.proposed_notes END AS notes,
 r.policy_setting_id,r.approval_required,r.created_by,r.created_at,
 c.id AS latest_correction_id,c.decided_by AS latest_correction_approved_by,c.decided_at AS latest_correction_approved_at
FROM public.attendance_daily_records r
LEFT JOIN LATERAL(
 SELECT q.id,q.proposed_status,q.proposed_sessions,q.proposed_notes,d.decided_by,d.decided_at
 FROM public.attendance_daily_record_correction_requests q
 JOIN public.attendance_daily_record_correction_decisions d
  ON d.correction_request_id=q.id AND d.decision='approved'
 WHERE q.record_id=r.id
 ORDER BY d.decided_at DESC,q.created_at DESC LIMIT 1
) c ON true
WHERE NOT r.approval_required OR EXISTS(
 SELECT 1 FROM public.attendance_daily_record_decisions d
 WHERE d.record_id=r.id AND d.decision='approved'
);
GRANT SELECT ON public.attendance_effective_daily_records TO authenticated;


CREATE OR REPLACE FUNCTION public.attendance_employee_directory_options()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance employee directory access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
  'id',e.id,'employee_number',e.employee_number,'full_name',e.full_name,
  'appointment_date',e.appointment_date,'separation_date',e.separation_date
 ) ORDER BY e.employee_number),'[]'::jsonb)
 INTO v_result FROM public.hr_employees e WHERE e.archived_at IS NULL;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_employee_directory_options() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_employee_directory_options() FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_employee_directory_options() TO authenticated;
