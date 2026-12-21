-- Vendor-neutral biometric device registry, employee mapping and immutable event intake.
-- No biometric templates/images, credentials or raw vendor payloads are stored.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','manage_devices','Register and configure Attendance biometric devices'),
 ('attendance','approve_devices','Approve or reject biometric device registrations'),
 ('attendance','manage_device_mappings','Create biometric device employee identity mappings'),
 ('attendance','approve_device_mappings','Approve or reject biometric device employee mappings'),
 ('attendance','import_device_events','Import biometric attendance events'),
 ('attendance','review_device_events','Review and accept or reject imported biometric events')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.attendance_biometric_devices(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 device_code text NOT NULL UNIQUE CHECK(length(btrim(device_code)) BETWEEN 1 AND 80),
 display_name text NOT NULL CHECK(length(btrim(display_name)) BETWEEN 1 AND 160),
 vendor_name text CHECK(vendor_name IS NULL OR length(vendor_name)<=120),
 adapter_key text NOT NULL CHECK(adapter_key IN('generic_pull','generic_push','file_import','api_connector')),
 connection_type text NOT NULL CHECK(connection_type IN('network','file','manual_gateway')),
 endpoint_url text CHECK(endpoint_url IS NULL OR endpoint_url ~ '^https?://'),
 timezone_name text CHECK(timezone_name IS NULL OR length(timezone_name)<=100),
 credential_reference text CHECK(credential_reference IS NULL OR (length(credential_reference)<=200 AND credential_reference !~* '(password|secret|token)=')),
 connection_options jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(connection_options)='object' AND pg_catalog.octet_length(connection_options::text)<=4096),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.attendance_biometric_device_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 device_id uuid NOT NULL UNIQUE REFERENCES public.attendance_biometric_devices(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.attendance_biometric_employee_mappings(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 device_id uuid NOT NULL REFERENCES public.attendance_biometric_devices(id) ON DELETE RESTRICT,
 device_user_key text NOT NULL CHECK(length(btrim(device_user_key)) BETWEEN 1 AND 200),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 mapping_reason text CHECK(mapping_reason IS NULL OR length(mapping_reason)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX attendance_biometric_mapping_lookup_idx ON public.attendance_biometric_employee_mappings(device_id,device_user_key,effective_from,effective_to);
CREATE TABLE public.attendance_biometric_mapping_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 mapping_id uuid NOT NULL UNIQUE REFERENCES public.attendance_biometric_employee_mappings(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.attendance_biometric_sync_runs(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 device_id uuid NOT NULL REFERENCES public.attendance_biometric_devices(id) ON DELETE RESTRICT,
 adapter_key text NOT NULL CHECK(adapter_key IN('generic_pull','generic_push','file_import','api_connector')),
 status text NOT NULL CHECK(status IN('completed','partial','failed')),
 started_at timestamptz NOT NULL,
 finished_at timestamptz NOT NULL,
 received_count integer NOT NULL DEFAULT 0 CHECK(received_count>=0),
 stored_count integer NOT NULL DEFAULT 0 CHECK(stored_count>=0),
 duplicate_count integer NOT NULL DEFAULT 0 CHECK(duplicate_count>=0),
 rejected_count integer NOT NULL DEFAULT 0 CHECK(rejected_count>=0),
 error_summary text CHECK(error_summary IS NULL OR length(error_summary)<=2000),
 initiated_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(finished_at>=started_at),
 CHECK(stored_count+duplicate_count+rejected_count<=received_count)
);
CREATE TABLE public.attendance_biometric_events(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 sync_run_id uuid NOT NULL REFERENCES public.attendance_biometric_sync_runs(id) ON DELETE RESTRICT,
 device_id uuid NOT NULL REFERENCES public.attendance_biometric_devices(id) ON DELETE RESTRICT,
 source_event_key text NOT NULL CHECK(length(btrim(source_event_key)) BETWEEN 1 AND 200),
 device_user_key text NOT NULL CHECK(length(btrim(device_user_key)) BETWEEN 1 AND 200),
 occurred_at timestamptz NOT NULL,
 event_kind text NOT NULL CHECK(event_kind IN('entry','exit','unknown')),
 mapping_id uuid REFERENCES public.attendance_biometric_employee_mappings(id) ON DELETE RESTRICT,
 employee_id uuid REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 event_status text NOT NULL CHECK(event_status IN('mapped','unmapped','ambiguous_mapping','mode_not_configured','mode_mismatch','timezone_not_configured')),
 received_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(device_id,source_event_key)
);
CREATE INDEX attendance_biometric_events_employee_time_idx ON public.attendance_biometric_events(employee_id,occurred_at DESC);
CREATE INDEX attendance_biometric_events_device_time_idx ON public.attendance_biometric_events(device_id,occurred_at DESC);
CREATE TABLE public.attendance_biometric_event_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 event_id uuid NOT NULL UNIQUE REFERENCES public.attendance_biometric_events(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('accepted','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['attendance_biometric_devices','attendance_biometric_device_decisions','attendance_biometric_employee_mappings','attendance_biometric_mapping_decisions','attendance_biometric_sync_runs','attendance_biometric_events','attendance_biometric_event_decisions'] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated,service_role',t);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON public.attendance_biometric_devices,public.attendance_biometric_device_decisions,
 public.attendance_biometric_employee_mappings,public.attendance_biometric_mapping_decisions,
 public.attendance_biometric_event_decisions TO authenticated;
GRANT SELECT ON public.attendance_biometric_sync_runs,public.attendance_biometric_events TO authenticated;
DROP POLICY IF EXISTS attendance_biometric_sync_runs_insert ON public.attendance_biometric_sync_runs;
DROP POLICY IF EXISTS attendance_biometric_events_insert ON public.attendance_biometric_events;

CREATE POLICY attendance_biometric_devices_select ON public.attendance_biometric_devices FOR SELECT TO authenticated USING(public.has_permission('attendance','manage_devices') OR public.has_permission('attendance','approve_devices') OR public.has_permission('attendance','manage_device_mappings') OR public.has_permission('attendance','approve_device_mappings') OR public.has_permission('attendance','import_device_events') OR public.has_permission('attendance','review_device_events'));
CREATE POLICY attendance_biometric_devices_insert ON public.attendance_biometric_devices FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_devices') AND created_by=auth.uid());
CREATE POLICY attendance_biometric_device_decisions_select ON public.attendance_biometric_device_decisions FOR SELECT TO authenticated USING(public.has_permission('attendance','view') OR public.has_permission('attendance','manage_devices') OR public.has_permission('attendance','approve_devices') OR public.has_permission('attendance','manage_device_mappings') OR public.has_permission('attendance','approve_device_mappings') OR public.has_permission('attendance','import_device_events') OR public.has_permission('attendance','review_device_events'));
CREATE POLICY attendance_biometric_device_decisions_insert ON public.attendance_biometric_device_decisions FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_devices') AND decided_by=auth.uid());
CREATE POLICY attendance_biometric_mappings_select ON public.attendance_biometric_employee_mappings FOR SELECT TO authenticated USING((public.has_permission('attendance','manage_device_mappings') OR public.has_permission('attendance','approve_device_mappings')) AND public.has_permission('hr','view'));
CREATE POLICY attendance_biometric_mappings_insert ON public.attendance_biometric_employee_mappings FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_device_mappings') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_biometric_mapping_decisions_select ON public.attendance_biometric_mapping_decisions FOR SELECT TO authenticated USING((public.has_permission('attendance','view') OR public.has_permission('attendance','manage_device_mappings') OR public.has_permission('attendance','approve_device_mappings')) AND public.has_permission('hr','view'));
CREATE POLICY attendance_biometric_mapping_decisions_insert ON public.attendance_biometric_mapping_decisions FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_device_mappings') AND public.has_permission('hr','view') AND decided_by=auth.uid());
CREATE POLICY attendance_biometric_sync_runs_select ON public.attendance_biometric_sync_runs FOR SELECT TO authenticated USING(public.has_permission('attendance','view') OR public.has_permission('attendance','manage_devices') OR public.has_permission('attendance','approve_devices') OR public.has_permission('attendance','manage_device_mappings') OR public.has_permission('attendance','approve_device_mappings') OR public.has_permission('attendance','import_device_events') OR public.has_permission('attendance','review_device_events'));
CREATE POLICY attendance_biometric_sync_runs_insert ON public.attendance_biometric_sync_runs FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','import_device_events') AND initiated_by=auth.uid());
CREATE POLICY attendance_biometric_events_select ON public.attendance_biometric_events FOR SELECT TO authenticated USING((public.has_permission('attendance','import_device_events') OR public.has_permission('attendance','review_device_events')) AND public.has_permission('hr','view'));
CREATE POLICY attendance_biometric_events_insert ON public.attendance_biometric_events FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','import_device_events') AND public.has_permission('hr','view'));
CREATE POLICY attendance_biometric_event_decisions_select ON public.attendance_biometric_event_decisions FOR SELECT TO authenticated USING((public.has_permission('attendance','import_device_events') OR public.has_permission('attendance','review_device_events')) AND public.has_permission('hr','view'));
CREATE POLICY attendance_biometric_event_decisions_insert ON public.attendance_biometric_event_decisions FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','review_device_events') AND public.has_permission('hr','view') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_device()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_devices') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric device management permission is required.' USING ERRCODE='42501';
 END IF;
 IF NEW.connection_type='network' AND NEW.endpoint_url IS NULL THEN RAISE EXCEPTION 'Network devices require a connection endpoint.'; END IF;
 IF NEW.credential_reference IS NOT NULL AND NEW.credential_reference !~ '^vault:[A-Za-z0-9/_-]{1,180}$' THEN RAISE EXCEPTION 'Credential references must point to an external vault path.'; END IF;
 IF NEW.timezone_name IS NULL THEN RAISE EXCEPTION 'Configure the device timezone before registration.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name=NEW.timezone_name) THEN RAISE EXCEPTION 'The device timezone must be a valid IANA timezone.'; END IF;
 IF NEW.endpoint_url IS NOT NULL AND NEW.endpoint_url ~* '^https?://[^/]*@' THEN RAISE EXCEPTION 'Connection credentials must not be embedded in the endpoint URL.'; END IF;
 IF NEW.connection_options::text ~* '(password|secret|token|credential|api[_-]?key|private[_-]?key)' THEN RAISE EXCEPTION 'Connection secrets must be stored outside the database and referenced through a vault reference.'; END IF;
 IF NEW.connection_type<>'network' AND NEW.endpoint_url IS NOT NULL THEN RAISE EXCEPTION 'Only network devices may have an endpoint URL.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_validate BEFORE INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_device_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_devices') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric device approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_device FROM public.attendance_biometric_devices WHERE id=NEW.device_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric device was not found.'; END IF;
 IF v_device.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A device creator cannot approve their own registration.'; END IF;
 IF NEW.decision='approved' THEN
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_decision_validate BEFORE INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_device_mappings')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping management and HR access are required.' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.attendance_biometric_devices d JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved' WHERE d.id=NEW.device_id) THEN
  RAISE EXCEPTION 'Only an approved, enabled device can receive employee mappings.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Mapping dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_validate BEFORE INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_mapping public.attendance_biometric_employee_mappings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_device_mappings') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_mapping FROM public.attendance_biometric_employee_mappings WHERE id=NEW.mapping_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric mapping was not found.'; END IF;
 IF v_mapping.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A mapping creator cannot approve their own mapping.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_mapping.device_id::text||':'||v_mapping.device_user_key,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_biometric_employee_mappings m
   JOIN public.attendance_biometric_mapping_decisions d ON d.mapping_id=m.id AND d.decision='approved'
   WHERE m.id<>v_mapping.id AND m.device_id=v_mapping.device_id AND m.device_user_key=v_mapping.device_user_key
    AND m.effective_from<=COALESCE(v_mapping.effective_to,'infinity'::date)
    AND COALESCE(m.effective_to,'infinity'::date)>=v_mapping.effective_from
  ) THEN RAISE EXCEPTION 'This device identity already has an overlapping approved employee mapping.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_decision_validate BEFORE INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE; v_matches integer; v_mapping public.attendance_biometric_employee_mappings%ROWTYPE; v_mode jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Biometric event import and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=NEW.device_id AND dd.decision='approved';
 IF NOT FOUND THEN RAISE EXCEPTION 'Only approved, enabled devices may submit events.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs r WHERE r.id=NEW.sync_run_id AND r.device_id=NEW.device_id AND r.initiated_by=auth.uid();
 IF NOT FOUND THEN RAISE EXCEPTION 'The event must belong to the current importer's sync run for this device.'; END IF;
 IF v_device.timezone_name IS NULL THEN
  NEW.event_status:='timezone_not_configured'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL; RETURN NEW;
 END IF;
 SELECT count(*) INTO v_matches FROM public.attendance_biometric_employee_mappings m
 JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
 WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
  AND m.effective_from<=((NEW.occurred_at AT TIME ZONE v_device.timezone_name)::date)
  AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
 IF v_matches=1 THEN
  SELECT m.* INTO v_mapping FROM public.attendance_biometric_employee_mappings m
  JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
  WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
   AND m.effective_from<=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date)
   AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
  NEW.mapping_id:=v_mapping.id; NEW.employee_id:=v_mapping.employee_id;
  v_mode:=public.attendance_effective_operating_mode(v_mapping.employee_id,(NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date);
  IF v_mode->>'status'<>'configured' THEN NEW.event_status:='mode_not_configured';
  ELSIF v_mode->>'operating_mode'<>'biometric' THEN NEW.event_status:='mode_mismatch';
  ELSE NEW.event_status:='mapped'; END IF;
 ELSIF v_matches=0 THEN NEW.event_status:='unmapped'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 ELSE NEW.event_status:='ambiguous_mapping'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_validate BEFORE INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_event public.attendance_biometric_events%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','review_device_events') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric event review permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_event FROM public.attendance_biometric_events WHERE id=NEW.event_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric event was not found.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs WHERE id=v_event.sync_run_id;
 IF v_run.initiated_by=NEW.decided_by THEN RAISE EXCEPTION 'The event importer cannot review their own biometric event.'; END IF;
 IF v_event.event_status<>'mapped' AND NEW.decision='accepted' THEN
  RAISE EXCEPTION 'Only events with an approved employee mapping and matching biometric mode may be accepted.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_decision_validate BEFORE INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event_decision();

CREATE TRIGGER attendance_biometric_devices_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_device_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mappings_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mapping_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_sync_runs_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_events_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_event_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_devices_audit AFTER INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_device_decisions_audit AFTER INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mappings_audit AFTER INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mapping_decisions_audit AFTER INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_sync_runs_audit AFTER INSERT ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_events_audit AFTER INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_event_decisions_audit AFTER INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

-- Atomic, vendor-neutral batch intake. The adapter submits only an allowlisted event envelope.
CREATE OR REPLACE FUNCTION public.attendance_ingest_biometric_batch(
 p_device_id uuid,p_adapter_key text,p_started_at timestamptz,p_finished_at timestamptz,
 p_events jsonb,p_error_summary text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_received integer; v_duplicates integer; v_stored integer; v_run_id uuid; v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance import, Attendance view and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_events IS NULL OR jsonb_typeof(p_events)<>'array' OR jsonb_array_length(p_events)>1000
  OR p_started_at IS NULL OR p_finished_at IS NULL OR p_finished_at<p_started_at
  OR p_adapter_key NOT IN('generic_pull','generic_push','file_import','api_connector')
  OR (p_error_summary IS NOT NULL AND length(p_error_summary)>2000) THEN
  RAISE EXCEPTION 'The device batch envelope is invalid.';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=p_device_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved biometric device can import events.'; END IF;
 IF v_device.adapter_key<>p_adapter_key THEN RAISE EXCEPTION 'The adapter does not match the approved device configuration.'; END IF;
 v_received:=jsonb_array_length(p_events);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_events) AS x(value)
   WHERE jsonb_typeof(x.value)<>'object'
    OR NOT (x.value ?& ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])
    OR (x.value-ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])<>'{}'::jsonb
    OR (x.value->>'occurred_at') !~ '^\\d{4}-\\d{2}-\\d{2}T.*(Z|[+-]\\d{2}:\\d{2})
   RAISE EXCEPTION 'Each biometric event must contain exactly the four allowlisted event fields.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at text,event_kind text)
   WHERE x.source_event_key IS NULL OR length(btrim(x.source_event_key))<>64 OR x.source_event_key !~ '^[0-9a-fA-F]{64}$'
    OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
    OR x.occurred_at IS NULL OR x.occurred_at !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 OR x.event_kind NOT IN('entry','exit','unknown')) THEN
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 THEN RAISE EXCEPTION 'Credentials must be stored externally and referenced by a vault reference.'; END IF;
 IF NEW.timezone_name IS NULL THEN RAISE EXCEPTION 'Configure the device timezone before registration.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name=NEW.timezone_name) THEN RAISE EXCEPTION 'The device timezone must be a valid IANA timezone.'; END IF;
 IF NEW.endpoint_url IS NOT NULL AND NEW.endpoint_url ~* '^https?://[^/]*@' THEN RAISE EXCEPTION 'Connection credentials must not be embedded in the endpoint URL.'; END IF;
 IF NEW.connection_options::text ~* '(password|secret|token|credential|api[_-]?key|private[_-]?key)' THEN RAISE EXCEPTION 'Connection secrets must be stored outside the database and referenced through a vault reference.'; END IF;
 IF NEW.connection_type<>'network' AND NEW.endpoint_url IS NOT NULL THEN RAISE EXCEPTION 'Only network devices may have an endpoint URL.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_validate BEFORE INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_device_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_devices') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric device approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_device FROM public.attendance_biometric_devices WHERE id=NEW.device_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric device was not found.'; END IF;
 IF v_device.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A device creator cannot approve their own registration.'; END IF;
 IF NEW.decision='approved' THEN
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_decision_validate BEFORE INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_device_mappings')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping management and HR access are required.' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.attendance_biometric_devices d JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved' WHERE d.id=NEW.device_id) THEN
  RAISE EXCEPTION 'Only an approved, enabled device can receive employee mappings.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Mapping dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_validate BEFORE INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_mapping public.attendance_biometric_employee_mappings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_device_mappings') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_mapping FROM public.attendance_biometric_employee_mappings WHERE id=NEW.mapping_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric mapping was not found.'; END IF;
 IF v_mapping.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A mapping creator cannot approve their own mapping.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_mapping.device_id::text||':'||v_mapping.device_user_key,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_biometric_employee_mappings m
   JOIN public.attendance_biometric_mapping_decisions d ON d.mapping_id=m.id AND d.decision='approved'
   WHERE m.id<>v_mapping.id AND m.device_id=v_mapping.device_id AND m.device_user_key=v_mapping.device_user_key
    AND m.effective_from<=COALESCE(v_mapping.effective_to,'infinity'::date)
    AND COALESCE(m.effective_to,'infinity'::date)>=v_mapping.effective_from
  ) THEN RAISE EXCEPTION 'This device identity already has an overlapping approved employee mapping.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_decision_validate BEFORE INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE; v_matches integer; v_mapping public.attendance_biometric_employee_mappings%ROWTYPE; v_mode jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Biometric event import and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=NEW.device_id AND dd.decision='approved';
 IF NOT FOUND THEN RAISE EXCEPTION 'Only approved, enabled devices may submit events.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs r WHERE r.id=NEW.sync_run_id AND r.device_id=NEW.device_id AND r.initiated_by=auth.uid();
 IF NOT FOUND THEN RAISE EXCEPTION 'The event must belong to the current importer's sync run for this device.'; END IF;
 IF v_device.timezone_name IS NULL THEN
  NEW.event_status:='timezone_not_configured'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL; RETURN NEW;
 END IF;
 SELECT count(*) INTO v_matches FROM public.attendance_biometric_employee_mappings m
 JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
 WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
  AND m.effective_from<=((NEW.occurred_at AT TIME ZONE v_device.timezone_name)::date)
  AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
 IF v_matches=1 THEN
  SELECT m.* INTO v_mapping FROM public.attendance_biometric_employee_mappings m
  JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
  WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
   AND m.effective_from<=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date)
   AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
  NEW.mapping_id:=v_mapping.id; NEW.employee_id:=v_mapping.employee_id;
  v_mode:=public.attendance_effective_operating_mode(v_mapping.employee_id,(NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date);
  IF v_mode->>'status'<>'configured' THEN NEW.event_status:='mode_not_configured';
  ELSIF v_mode->>'operating_mode'<>'biometric' THEN NEW.event_status:='mode_mismatch';
  ELSE NEW.event_status:='mapped'; END IF;
 ELSIF v_matches=0 THEN NEW.event_status:='unmapped'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 ELSE NEW.event_status:='ambiguous_mapping'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_validate BEFORE INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_event public.attendance_biometric_events%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','review_device_events') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric event review permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_event FROM public.attendance_biometric_events WHERE id=NEW.event_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric event was not found.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs WHERE id=v_event.sync_run_id;
 IF v_run.initiated_by=NEW.decided_by THEN RAISE EXCEPTION 'The event importer cannot review their own biometric event.'; END IF;
 IF v_event.event_status<>'mapped' AND NEW.decision='accepted' THEN
  RAISE EXCEPTION 'Only events with an approved employee mapping and matching biometric mode may be accepted.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_decision_validate BEFORE INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event_decision();

CREATE TRIGGER attendance_biometric_devices_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_device_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mappings_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mapping_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_sync_runs_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_events_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_event_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_devices_audit AFTER INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_device_decisions_audit AFTER INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mappings_audit AFTER INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mapping_decisions_audit AFTER INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_sync_runs_audit AFTER INSERT ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_events_audit AFTER INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_event_decisions_audit AFTER INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

-- Atomic, vendor-neutral batch intake. The adapter submits only an allowlisted event envelope.
CREATE OR REPLACE FUNCTION public.attendance_ingest_biometric_batch(
 p_device_id uuid,p_adapter_key text,p_started_at timestamptz,p_finished_at timestamptz,
 p_events jsonb,p_error_summary text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_received integer; v_duplicates integer; v_stored integer; v_run_id uuid; v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance import, Attendance view and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_events IS NULL OR jsonb_typeof(p_events)<>'array' OR jsonb_array_length(p_events)>1000
  OR p_started_at IS NULL OR p_finished_at IS NULL OR p_finished_at<p_started_at
  OR p_adapter_key NOT IN('generic_pull','generic_push','file_import','api_connector')
  OR (p_error_summary IS NOT NULL AND length(p_error_summary)>2000) THEN
  RAISE EXCEPTION 'The device batch envelope is invalid.';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=p_device_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved biometric device can import events.'; END IF;
 IF v_device.adapter_key<>p_adapter_key THEN RAISE EXCEPTION 'The adapter does not match the approved device configuration.'; END IF;
 v_received:=jsonb_array_length(p_events);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_events) AS x(value)
   WHERE jsonb_typeof(x.value)<>'object'
    OR NOT (x.value ?& ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])
    OR (x.value-ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])<>'{}'::jsonb) THEN
   RAISE EXCEPTION 'Each biometric event must contain exactly the four allowlisted event fields.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at text,event_kind text)
   WHERE x.source_event_key IS NULL OR length(btrim(x.source_event_key))<>64 OR x.source_event_key !~ '^[0-9a-fA-F]{64}$'
    OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
    OR x.occurred_at IS NULL OR x.occurred_at !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 OR x.event_kind NOT IN('entry','exit','unknown')) THEN
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
   RAISE EXCEPTION 'Each biometric event must contain exactly the four allowlisted event fields.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at text,event_kind text)
   WHERE x.source_event_key IS NULL OR length(btrim(x.source_event_key))<>64 OR x.source_event_key !~ '^[0-9a-fA-F]{64}$'
    OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
    OR x.occurred_at IS NULL OR x.occurred_at !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 OR x.event_kind NOT IN('entry','exit','unknown')) THEN
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 THEN RAISE EXCEPTION 'Credentials must be stored externally and referenced by a vault reference.'; END IF;
 IF NEW.timezone_name IS NULL THEN RAISE EXCEPTION 'Configure the device timezone before registration.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name=NEW.timezone_name) THEN RAISE EXCEPTION 'The device timezone must be a valid IANA timezone.'; END IF;
 IF NEW.endpoint_url IS NOT NULL AND NEW.endpoint_url ~* '^https?://[^/]*@' THEN RAISE EXCEPTION 'Connection credentials must not be embedded in the endpoint URL.'; END IF;
 IF NEW.connection_options::text ~* '(password|secret|token|credential|api[_-]?key|private[_-]?key)' THEN RAISE EXCEPTION 'Connection secrets must be stored outside the database and referenced through a vault reference.'; END IF;
 IF NEW.connection_type<>'network' AND NEW.endpoint_url IS NOT NULL THEN RAISE EXCEPTION 'Only network devices may have an endpoint URL.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_validate BEFORE INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_device_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_devices') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric device approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_device FROM public.attendance_biometric_devices WHERE id=NEW.device_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric device was not found.'; END IF;
 IF v_device.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A device creator cannot approve their own registration.'; END IF;
 IF NEW.decision='approved' THEN
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_decision_validate BEFORE INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_device_mappings')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping management and HR access are required.' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.attendance_biometric_devices d JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved' WHERE d.id=NEW.device_id) THEN
  RAISE EXCEPTION 'Only an approved, enabled device can receive employee mappings.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Mapping dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_validate BEFORE INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_mapping public.attendance_biometric_employee_mappings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_device_mappings') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_mapping FROM public.attendance_biometric_employee_mappings WHERE id=NEW.mapping_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric mapping was not found.'; END IF;
 IF v_mapping.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A mapping creator cannot approve their own mapping.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_mapping.device_id::text||':'||v_mapping.device_user_key,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_biometric_employee_mappings m
   JOIN public.attendance_biometric_mapping_decisions d ON d.mapping_id=m.id AND d.decision='approved'
   WHERE m.id<>v_mapping.id AND m.device_id=v_mapping.device_id AND m.device_user_key=v_mapping.device_user_key
    AND m.effective_from<=COALESCE(v_mapping.effective_to,'infinity'::date)
    AND COALESCE(m.effective_to,'infinity'::date)>=v_mapping.effective_from
  ) THEN RAISE EXCEPTION 'This device identity already has an overlapping approved employee mapping.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_decision_validate BEFORE INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE; v_matches integer; v_mapping public.attendance_biometric_employee_mappings%ROWTYPE; v_mode jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Biometric event import and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=NEW.device_id AND dd.decision='approved';
 IF NOT FOUND THEN RAISE EXCEPTION 'Only approved, enabled devices may submit events.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs r WHERE r.id=NEW.sync_run_id AND r.device_id=NEW.device_id AND r.initiated_by=auth.uid();
 IF NOT FOUND THEN RAISE EXCEPTION 'The event must belong to the current importer's sync run for this device.'; END IF;
 IF v_device.timezone_name IS NULL THEN
  NEW.event_status:='timezone_not_configured'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL; RETURN NEW;
 END IF;
 SELECT count(*) INTO v_matches FROM public.attendance_biometric_employee_mappings m
 JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
 WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
  AND m.effective_from<=((NEW.occurred_at AT TIME ZONE v_device.timezone_name)::date)
  AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
 IF v_matches=1 THEN
  SELECT m.* INTO v_mapping FROM public.attendance_biometric_employee_mappings m
  JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
  WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
   AND m.effective_from<=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date)
   AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
  NEW.mapping_id:=v_mapping.id; NEW.employee_id:=v_mapping.employee_id;
  v_mode:=public.attendance_effective_operating_mode(v_mapping.employee_id,(NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date);
  IF v_mode->>'status'<>'configured' THEN NEW.event_status:='mode_not_configured';
  ELSIF v_mode->>'operating_mode'<>'biometric' THEN NEW.event_status:='mode_mismatch';
  ELSE NEW.event_status:='mapped'; END IF;
 ELSIF v_matches=0 THEN NEW.event_status:='unmapped'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 ELSE NEW.event_status:='ambiguous_mapping'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_validate BEFORE INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_event public.attendance_biometric_events%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','review_device_events') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric event review permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_event FROM public.attendance_biometric_events WHERE id=NEW.event_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric event was not found.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs WHERE id=v_event.sync_run_id;
 IF v_run.initiated_by=NEW.decided_by THEN RAISE EXCEPTION 'The event importer cannot review their own biometric event.'; END IF;
 IF v_event.event_status<>'mapped' AND NEW.decision='accepted' THEN
  RAISE EXCEPTION 'Only events with an approved employee mapping and matching biometric mode may be accepted.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_decision_validate BEFORE INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event_decision();

CREATE TRIGGER attendance_biometric_devices_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_device_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mappings_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mapping_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_sync_runs_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_events_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_event_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_devices_audit AFTER INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_device_decisions_audit AFTER INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mappings_audit AFTER INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mapping_decisions_audit AFTER INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_sync_runs_audit AFTER INSERT ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_events_audit AFTER INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_event_decisions_audit AFTER INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

-- Atomic, vendor-neutral batch intake. The adapter submits only an allowlisted event envelope.
CREATE OR REPLACE FUNCTION public.attendance_ingest_biometric_batch(
 p_device_id uuid,p_adapter_key text,p_started_at timestamptz,p_finished_at timestamptz,
 p_events jsonb,p_error_summary text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_received integer; v_duplicates integer; v_stored integer; v_run_id uuid; v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance import, Attendance view and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_events IS NULL OR jsonb_typeof(p_events)<>'array' OR jsonb_array_length(p_events)>1000
  OR p_started_at IS NULL OR p_finished_at IS NULL OR p_finished_at<p_started_at
  OR p_adapter_key NOT IN('generic_pull','generic_push','file_import','api_connector')
  OR (p_error_summary IS NOT NULL AND length(p_error_summary)>2000) THEN
  RAISE EXCEPTION 'The device batch envelope is invalid.';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=p_device_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved biometric device can import events.'; END IF;
 IF v_device.adapter_key<>p_adapter_key THEN RAISE EXCEPTION 'The adapter does not match the approved device configuration.'; END IF;
 v_received:=jsonb_array_length(p_events);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_events) AS x(value)
   WHERE jsonb_typeof(x.value)<>'object'
    OR NOT (x.value ?& ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])
    OR (x.value-ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])<>'{}'::jsonb) THEN
   RAISE EXCEPTION 'Each biometric event must contain exactly the four allowlisted event fields.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at text,event_kind text)
   WHERE x.source_event_key IS NULL OR length(btrim(x.source_event_key))<>64 OR x.source_event_key !~ '^[0-9a-fA-F]{64}$'
    OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
    OR x.occurred_at IS NULL OR x.occurred_at !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 OR x.event_kind NOT IN('entry','exit','unknown')) THEN
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 THEN RAISE EXCEPTION 'Credential references must point to an external vault path.'; END IF;
 IF NEW.timezone_name IS NULL THEN RAISE EXCEPTION 'Configure the device timezone before registration.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name=NEW.timezone_name) THEN RAISE EXCEPTION 'The device timezone must be a valid IANA timezone.'; END IF;
 IF NEW.endpoint_url IS NOT NULL AND NEW.endpoint_url ~* '^https?://[^/]*@' THEN RAISE EXCEPTION 'Connection credentials must not be embedded in the endpoint URL.'; END IF;
 IF NEW.connection_options::text ~* '(password|secret|token|credential|api[_-]?key|private[_-]?key)' THEN RAISE EXCEPTION 'Connection secrets must be stored outside the database and referenced through a vault reference.'; END IF;
 IF NEW.connection_type<>'network' AND NEW.endpoint_url IS NOT NULL THEN RAISE EXCEPTION 'Only network devices may have an endpoint URL.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_validate BEFORE INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_device_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_devices') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric device approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_device FROM public.attendance_biometric_devices WHERE id=NEW.device_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric device was not found.'; END IF;
 IF v_device.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A device creator cannot approve their own registration.'; END IF;
 IF NEW.decision='approved' THEN
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_decision_validate BEFORE INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_device_mappings')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping management and HR access are required.' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.attendance_biometric_devices d JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved' WHERE d.id=NEW.device_id) THEN
  RAISE EXCEPTION 'Only an approved, enabled device can receive employee mappings.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Mapping dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_validate BEFORE INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_mapping public.attendance_biometric_employee_mappings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_device_mappings') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_mapping FROM public.attendance_biometric_employee_mappings WHERE id=NEW.mapping_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric mapping was not found.'; END IF;
 IF v_mapping.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A mapping creator cannot approve their own mapping.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_mapping.device_id::text||':'||v_mapping.device_user_key,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_biometric_employee_mappings m
   JOIN public.attendance_biometric_mapping_decisions d ON d.mapping_id=m.id AND d.decision='approved'
   WHERE m.id<>v_mapping.id AND m.device_id=v_mapping.device_id AND m.device_user_key=v_mapping.device_user_key
    AND m.effective_from<=COALESCE(v_mapping.effective_to,'infinity'::date)
    AND COALESCE(m.effective_to,'infinity'::date)>=v_mapping.effective_from
  ) THEN RAISE EXCEPTION 'This device identity already has an overlapping approved employee mapping.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_decision_validate BEFORE INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE; v_matches integer; v_mapping public.attendance_biometric_employee_mappings%ROWTYPE; v_mode jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Biometric event import and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=NEW.device_id AND dd.decision='approved';
 IF NOT FOUND THEN RAISE EXCEPTION 'Only approved, enabled devices may submit events.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs r WHERE r.id=NEW.sync_run_id AND r.device_id=NEW.device_id AND r.initiated_by=auth.uid();
 IF NOT FOUND THEN RAISE EXCEPTION 'The event must belong to the current importer's sync run for this device.'; END IF;
 IF v_device.timezone_name IS NULL THEN
  NEW.event_status:='timezone_not_configured'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL; RETURN NEW;
 END IF;
 SELECT count(*) INTO v_matches FROM public.attendance_biometric_employee_mappings m
 JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
 WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
  AND m.effective_from<=((NEW.occurred_at AT TIME ZONE v_device.timezone_name)::date)
  AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
 IF v_matches=1 THEN
  SELECT m.* INTO v_mapping FROM public.attendance_biometric_employee_mappings m
  JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
  WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
   AND m.effective_from<=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date)
   AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
  NEW.mapping_id:=v_mapping.id; NEW.employee_id:=v_mapping.employee_id;
  v_mode:=public.attendance_effective_operating_mode(v_mapping.employee_id,(NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date);
  IF v_mode->>'status'<>'configured' THEN NEW.event_status:='mode_not_configured';
  ELSIF v_mode->>'operating_mode'<>'biometric' THEN NEW.event_status:='mode_mismatch';
  ELSE NEW.event_status:='mapped'; END IF;
 ELSIF v_matches=0 THEN NEW.event_status:='unmapped'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 ELSE NEW.event_status:='ambiguous_mapping'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_validate BEFORE INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_event public.attendance_biometric_events%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','review_device_events') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric event review permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_event FROM public.attendance_biometric_events WHERE id=NEW.event_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric event was not found.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs WHERE id=v_event.sync_run_id;
 IF v_run.initiated_by=NEW.decided_by THEN RAISE EXCEPTION 'The event importer cannot review their own biometric event.'; END IF;
 IF v_event.event_status<>'mapped' AND NEW.decision='accepted' THEN
  RAISE EXCEPTION 'Only events with an approved employee mapping and matching biometric mode may be accepted.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_decision_validate BEFORE INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event_decision();

CREATE TRIGGER attendance_biometric_devices_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_device_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mappings_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mapping_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_sync_runs_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_events_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_event_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_devices_audit AFTER INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_device_decisions_audit AFTER INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mappings_audit AFTER INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mapping_decisions_audit AFTER INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_sync_runs_audit AFTER INSERT ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_events_audit AFTER INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_event_decisions_audit AFTER INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

-- Atomic, vendor-neutral batch intake. The adapter submits only an allowlisted event envelope.
CREATE OR REPLACE FUNCTION public.attendance_ingest_biometric_batch(
 p_device_id uuid,p_adapter_key text,p_started_at timestamptz,p_finished_at timestamptz,
 p_events jsonb,p_error_summary text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_received integer; v_duplicates integer; v_stored integer; v_run_id uuid; v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance import, Attendance view and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_events IS NULL OR jsonb_typeof(p_events)<>'array' OR jsonb_array_length(p_events)>1000
  OR p_started_at IS NULL OR p_finished_at IS NULL OR p_finished_at<p_started_at
  OR p_adapter_key NOT IN('generic_pull','generic_push','file_import','api_connector')
  OR (p_error_summary IS NOT NULL AND length(p_error_summary)>2000) THEN
  RAISE EXCEPTION 'The device batch envelope is invalid.';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=p_device_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved biometric device can import events.'; END IF;
 IF v_device.adapter_key<>p_adapter_key THEN RAISE EXCEPTION 'The adapter does not match the approved device configuration.'; END IF;
 v_received:=jsonb_array_length(p_events);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_events) AS x(value)
   WHERE jsonb_typeof(x.value)<>'object'
    OR NOT (x.value ?& ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])
    OR (x.value-ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])<>'{}'::jsonb
    OR (x.value->>'occurred_at') !~ '^\\d{4}-\\d{2}-\\d{2}T.*(Z|[+-]\\d{2}:\\d{2})
   RAISE EXCEPTION 'Each biometric event must contain exactly the four allowlisted event fields.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at text,event_kind text)
   WHERE x.source_event_key IS NULL OR length(btrim(x.source_event_key))<>64 OR x.source_event_key !~ '^[0-9a-fA-F]{64}$'
    OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
    OR x.occurred_at IS NULL OR x.occurred_at !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 OR x.event_kind NOT IN('entry','exit','unknown')) THEN
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 THEN RAISE EXCEPTION 'Credentials must be stored externally and referenced by a vault reference.'; END IF;
 IF NEW.timezone_name IS NULL THEN RAISE EXCEPTION 'Configure the device timezone before registration.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name=NEW.timezone_name) THEN RAISE EXCEPTION 'The device timezone must be a valid IANA timezone.'; END IF;
 IF NEW.endpoint_url IS NOT NULL AND NEW.endpoint_url ~* '^https?://[^/]*@' THEN RAISE EXCEPTION 'Connection credentials must not be embedded in the endpoint URL.'; END IF;
 IF NEW.connection_options::text ~* '(password|secret|token|credential|api[_-]?key|private[_-]?key)' THEN RAISE EXCEPTION 'Connection secrets must be stored outside the database and referenced through a vault reference.'; END IF;
 IF NEW.connection_type<>'network' AND NEW.endpoint_url IS NOT NULL THEN RAISE EXCEPTION 'Only network devices may have an endpoint URL.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_validate BEFORE INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_device_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_devices') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric device approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_device FROM public.attendance_biometric_devices WHERE id=NEW.device_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric device was not found.'; END IF;
 IF v_device.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A device creator cannot approve their own registration.'; END IF;
 IF NEW.decision='approved' THEN
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_decision_validate BEFORE INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_device_mappings')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping management and HR access are required.' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.attendance_biometric_devices d JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved' WHERE d.id=NEW.device_id) THEN
  RAISE EXCEPTION 'Only an approved, enabled device can receive employee mappings.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Mapping dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_validate BEFORE INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_mapping public.attendance_biometric_employee_mappings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_device_mappings') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_mapping FROM public.attendance_biometric_employee_mappings WHERE id=NEW.mapping_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric mapping was not found.'; END IF;
 IF v_mapping.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A mapping creator cannot approve their own mapping.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_mapping.device_id::text||':'||v_mapping.device_user_key,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_biometric_employee_mappings m
   JOIN public.attendance_biometric_mapping_decisions d ON d.mapping_id=m.id AND d.decision='approved'
   WHERE m.id<>v_mapping.id AND m.device_id=v_mapping.device_id AND m.device_user_key=v_mapping.device_user_key
    AND m.effective_from<=COALESCE(v_mapping.effective_to,'infinity'::date)
    AND COALESCE(m.effective_to,'infinity'::date)>=v_mapping.effective_from
  ) THEN RAISE EXCEPTION 'This device identity already has an overlapping approved employee mapping.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_decision_validate BEFORE INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE; v_matches integer; v_mapping public.attendance_biometric_employee_mappings%ROWTYPE; v_mode jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Biometric event import and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=NEW.device_id AND dd.decision='approved';
 IF NOT FOUND THEN RAISE EXCEPTION 'Only approved, enabled devices may submit events.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs r WHERE r.id=NEW.sync_run_id AND r.device_id=NEW.device_id AND r.initiated_by=auth.uid();
 IF NOT FOUND THEN RAISE EXCEPTION 'The event must belong to the current importer's sync run for this device.'; END IF;
 IF v_device.timezone_name IS NULL THEN
  NEW.event_status:='timezone_not_configured'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL; RETURN NEW;
 END IF;
 SELECT count(*) INTO v_matches FROM public.attendance_biometric_employee_mappings m
 JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
 WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
  AND m.effective_from<=((NEW.occurred_at AT TIME ZONE v_device.timezone_name)::date)
  AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
 IF v_matches=1 THEN
  SELECT m.* INTO v_mapping FROM public.attendance_biometric_employee_mappings m
  JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
  WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
   AND m.effective_from<=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date)
   AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
  NEW.mapping_id:=v_mapping.id; NEW.employee_id:=v_mapping.employee_id;
  v_mode:=public.attendance_effective_operating_mode(v_mapping.employee_id,(NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date);
  IF v_mode->>'status'<>'configured' THEN NEW.event_status:='mode_not_configured';
  ELSIF v_mode->>'operating_mode'<>'biometric' THEN NEW.event_status:='mode_mismatch';
  ELSE NEW.event_status:='mapped'; END IF;
 ELSIF v_matches=0 THEN NEW.event_status:='unmapped'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 ELSE NEW.event_status:='ambiguous_mapping'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_validate BEFORE INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_event public.attendance_biometric_events%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','review_device_events') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric event review permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_event FROM public.attendance_biometric_events WHERE id=NEW.event_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric event was not found.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs WHERE id=v_event.sync_run_id;
 IF v_run.initiated_by=NEW.decided_by THEN RAISE EXCEPTION 'The event importer cannot review their own biometric event.'; END IF;
 IF v_event.event_status<>'mapped' AND NEW.decision='accepted' THEN
  RAISE EXCEPTION 'Only events with an approved employee mapping and matching biometric mode may be accepted.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_decision_validate BEFORE INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event_decision();

CREATE TRIGGER attendance_biometric_devices_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_device_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mappings_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mapping_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_sync_runs_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_events_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_event_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_devices_audit AFTER INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_device_decisions_audit AFTER INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mappings_audit AFTER INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mapping_decisions_audit AFTER INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_sync_runs_audit AFTER INSERT ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_events_audit AFTER INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_event_decisions_audit AFTER INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

-- Atomic, vendor-neutral batch intake. The adapter submits only an allowlisted event envelope.
CREATE OR REPLACE FUNCTION public.attendance_ingest_biometric_batch(
 p_device_id uuid,p_adapter_key text,p_started_at timestamptz,p_finished_at timestamptz,
 p_events jsonb,p_error_summary text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_received integer; v_duplicates integer; v_stored integer; v_run_id uuid; v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance import, Attendance view and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_events IS NULL OR jsonb_typeof(p_events)<>'array' OR jsonb_array_length(p_events)>1000
  OR p_started_at IS NULL OR p_finished_at IS NULL OR p_finished_at<p_started_at
  OR p_adapter_key NOT IN('generic_pull','generic_push','file_import','api_connector')
  OR (p_error_summary IS NOT NULL AND length(p_error_summary)>2000) THEN
  RAISE EXCEPTION 'The device batch envelope is invalid.';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=p_device_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved biometric device can import events.'; END IF;
 IF v_device.adapter_key<>p_adapter_key THEN RAISE EXCEPTION 'The adapter does not match the approved device configuration.'; END IF;
 v_received:=jsonb_array_length(p_events);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_events) AS x(value)
   WHERE jsonb_typeof(x.value)<>'object'
    OR NOT (x.value ?& ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])
    OR (x.value-ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])<>'{}'::jsonb) THEN
   RAISE EXCEPTION 'Each biometric event must contain exactly the four allowlisted event fields.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at text,event_kind text)
   WHERE x.source_event_key IS NULL OR length(btrim(x.source_event_key))<>64 OR x.source_event_key !~ '^[0-9a-fA-F]{64}$'
    OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
    OR x.occurred_at IS NULL OR x.occurred_at !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 OR x.event_kind NOT IN('entry','exit','unknown')) THEN
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
   RAISE EXCEPTION 'Each biometric event must contain exactly the four allowlisted event fields.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at text,event_kind text)
   WHERE x.source_event_key IS NULL OR length(btrim(x.source_event_key))<>64 OR x.source_event_key !~ '^[0-9a-fA-F]{64}$'
    OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
    OR x.occurred_at IS NULL OR x.occurred_at !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 OR x.event_kind NOT IN('entry','exit','unknown')) THEN
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 THEN RAISE EXCEPTION 'Credentials must be stored externally and referenced by a vault reference.'; END IF;
 IF NEW.timezone_name IS NULL THEN RAISE EXCEPTION 'Configure the device timezone before registration.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_timezone_names WHERE name=NEW.timezone_name) THEN RAISE EXCEPTION 'The device timezone must be a valid IANA timezone.'; END IF;
 IF NEW.endpoint_url IS NOT NULL AND NEW.endpoint_url ~* '^https?://[^/]*@' THEN RAISE EXCEPTION 'Connection credentials must not be embedded in the endpoint URL.'; END IF;
 IF NEW.connection_options::text ~* '(password|secret|token|credential|api[_-]?key|private[_-]?key)' THEN RAISE EXCEPTION 'Connection secrets must be stored outside the database and referenced through a vault reference.'; END IF;
 IF NEW.connection_type<>'network' AND NEW.endpoint_url IS NOT NULL THEN RAISE EXCEPTION 'Only network devices may have an endpoint URL.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_validate BEFORE INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_device_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_devices') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric device approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_device FROM public.attendance_biometric_devices WHERE id=NEW.device_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric device was not found.'; END IF;
 IF v_device.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A device creator cannot approve their own registration.'; END IF;
 IF NEW.decision='approved' THEN
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_device_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_device_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_device_decision_validate BEFORE INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_device_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_device_mappings')
  OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping management and HR access are required.' USING ERRCODE='42501';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.attendance_biometric_devices d JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved' WHERE d.id=NEW.device_id) THEN
  RAISE EXCEPTION 'Only an approved, enabled device can receive employee mappings.';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Mapping dates must fall within the employee employment period.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_validate BEFORE INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_mapping_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_mapping public.attendance_biometric_employee_mappings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_device_mappings') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric mapping approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_mapping FROM public.attendance_biometric_employee_mappings WHERE id=NEW.mapping_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric mapping was not found.'; END IF;
 IF v_mapping.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A mapping creator cannot approve their own mapping.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_mapping.device_id::text||':'||v_mapping.device_user_key,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_biometric_employee_mappings m
   JOIN public.attendance_biometric_mapping_decisions d ON d.mapping_id=m.id AND d.decision='approved'
   WHERE m.id<>v_mapping.id AND m.device_id=v_mapping.device_id AND m.device_user_key=v_mapping.device_user_key
    AND m.effective_from<=COALESCE(v_mapping.effective_to,'infinity'::date)
    AND COALESCE(m.effective_to,'infinity'::date)>=v_mapping.effective_from
  ) THEN RAISE EXCEPTION 'This device identity already has an overlapping approved employee mapping.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_mapping_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_mapping_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_mapping_decision_validate BEFORE INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_mapping_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_device public.attendance_biometric_devices%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE; v_matches integer; v_mapping public.attendance_biometric_employee_mappings%ROWTYPE; v_mode jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Biometric event import and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=NEW.device_id AND dd.decision='approved';
 IF NOT FOUND THEN RAISE EXCEPTION 'Only approved, enabled devices may submit events.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs r WHERE r.id=NEW.sync_run_id AND r.device_id=NEW.device_id AND r.initiated_by=auth.uid();
 IF NOT FOUND THEN RAISE EXCEPTION 'The event must belong to the current importer's sync run for this device.'; END IF;
 IF v_device.timezone_name IS NULL THEN
  NEW.event_status:='timezone_not_configured'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL; RETURN NEW;
 END IF;
 SELECT count(*) INTO v_matches FROM public.attendance_biometric_employee_mappings m
 JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
 WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
  AND m.effective_from<=((NEW.occurred_at AT TIME ZONE v_device.timezone_name)::date)
  AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
 IF v_matches=1 THEN
  SELECT m.* INTO v_mapping FROM public.attendance_biometric_employee_mappings m
  JOIN public.attendance_biometric_mapping_decisions md ON md.mapping_id=m.id AND md.decision='approved'
  WHERE m.device_id=NEW.device_id AND m.device_user_key=NEW.device_user_key
   AND m.effective_from<=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date)
   AND (m.effective_to IS NULL OR m.effective_to>=((NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date));
  NEW.mapping_id:=v_mapping.id; NEW.employee_id:=v_mapping.employee_id;
  v_mode:=public.attendance_effective_operating_mode(v_mapping.employee_id,(NEW.occurred_at AT TIME ZONE COALESCE(v_device.timezone_name,'UTC'))::date);
  IF v_mode->>'status'<>'configured' THEN NEW.event_status:='mode_not_configured';
  ELSIF v_mode->>'operating_mode'<>'biometric' THEN NEW.event_status:='mode_mismatch';
  ELSE NEW.event_status:='mapped'; END IF;
 ELSIF v_matches=0 THEN NEW.event_status:='unmapped'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 ELSE NEW.event_status:='ambiguous_mapping'; NEW.mapping_id:=NULL; NEW.employee_id:=NULL;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_validate BEFORE INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event();

CREATE OR REPLACE FUNCTION private.validate_attendance_biometric_event_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_event public.attendance_biometric_events%ROWTYPE; v_run public.attendance_biometric_sync_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','review_device_events') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Biometric event review permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_event FROM public.attendance_biometric_events WHERE id=NEW.event_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Biometric event was not found.'; END IF;
 SELECT * INTO v_run FROM public.attendance_biometric_sync_runs WHERE id=v_event.sync_run_id;
 IF v_run.initiated_by=NEW.decided_by THEN RAISE EXCEPTION 'The event importer cannot review their own biometric event.'; END IF;
 IF v_event.event_status<>'mapped' AND NEW.decision='accepted' THEN
  RAISE EXCEPTION 'Only events with an approved employee mapping and matching biometric mode may be accepted.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_biometric_event_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_biometric_event_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_biometric_event_decision_validate BEFORE INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_biometric_event_decision();

CREATE TRIGGER attendance_biometric_devices_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_device_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mappings_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_mapping_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_sync_runs_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_events_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_event_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_daily_mutation();
CREATE TRIGGER attendance_biometric_devices_audit AFTER INSERT ON public.attendance_biometric_devices FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_device_decisions_audit AFTER INSERT ON public.attendance_biometric_device_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mappings_audit AFTER INSERT ON public.attendance_biometric_employee_mappings FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_mapping_decisions_audit AFTER INSERT ON public.attendance_biometric_mapping_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_sync_runs_audit AFTER INSERT ON public.attendance_biometric_sync_runs FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_events_audit AFTER INSERT ON public.attendance_biometric_events FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_biometric_event_decisions_audit AFTER INSERT ON public.attendance_biometric_event_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

-- Atomic, vendor-neutral batch intake. The adapter submits only an allowlisted event envelope.
CREATE OR REPLACE FUNCTION public.attendance_ingest_biometric_batch(
 p_device_id uuid,p_adapter_key text,p_started_at timestamptz,p_finished_at timestamptz,
 p_events jsonb,p_error_summary text DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_received integer; v_duplicates integer; v_stored integer; v_run_id uuid; v_device public.attendance_biometric_devices%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','import_device_events')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance import, Attendance view and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_events IS NULL OR jsonb_typeof(p_events)<>'array' OR jsonb_array_length(p_events)>1000
  OR p_started_at IS NULL OR p_finished_at IS NULL OR p_finished_at<p_started_at
  OR p_adapter_key NOT IN('generic_pull','generic_push','file_import','api_connector')
  OR (p_error_summary IS NOT NULL AND length(p_error_summary)>2000) THEN
  RAISE EXCEPTION 'The device batch envelope is invalid.';
 END IF;
 SELECT d.* INTO v_device FROM public.attendance_biometric_devices d
 JOIN public.attendance_biometric_device_decisions dd ON dd.device_id=d.id AND dd.decision='approved'
 WHERE d.id=p_device_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an approved biometric device can import events.'; END IF;
 IF v_device.adapter_key<>p_adapter_key THEN RAISE EXCEPTION 'The adapter does not match the approved device configuration.'; END IF;
 v_received:=jsonb_array_length(p_events);
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(p_events) AS x(value)
   WHERE jsonb_typeof(x.value)<>'object'
    OR NOT (x.value ?& ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])
    OR (x.value-ARRAY['source_event_key','device_user_key','occurred_at','event_kind'])<>'{}'::jsonb) THEN
   RAISE EXCEPTION 'Each biometric event must contain exactly the four allowlisted event fields.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at text,event_kind text)
   WHERE x.source_event_key IS NULL OR length(btrim(x.source_event_key))<>64 OR x.source_event_key !~ '^[0-9a-fA-F]{64}$'
    OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
    OR x.occurred_at IS NULL OR x.occurred_at !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T.*(Z|[+-][0-9]{2}:[0-9]{2})
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
 OR x.event_kind NOT IN('entry','exit','unknown')) THEN
   RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
  END IF;
  IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
   GROUP BY x.source_event_key HAVING count(*)>1) THEN
   RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
  END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at::timestamptz,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

   OR x.device_user_key IS NULL OR length(btrim(x.device_user_key)) NOT BETWEEN 1 AND 200
   OR x.occurred_at IS NULL OR x.event_kind NOT IN('entry','exit','unknown')) THEN
  RAISE EXCEPTION 'Each event must contain a SHA-256 source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 IF EXISTS(SELECT x.source_event_key FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
  GROUP BY x.source_event_key HAVING count(*)>1) THEN
  RAISE EXCEPTION 'A batch cannot contain the same source event fingerprint more than once.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
) THEN
  RAISE EXCEPTION 'Each event must contain only a source fingerprint, device identity key, timestamp and event kind.';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_device_id::text,0));
 SELECT count(*) INTO v_duplicates FROM jsonb_to_recordset(p_events) AS x(source_event_key text)
 WHERE EXISTS(SELECT 1 FROM public.attendance_biometric_events e WHERE e.device_id=p_device_id AND e.source_event_key=x.source_event_key);
 INSERT INTO public.attendance_biometric_sync_runs(device_id,adapter_key,status,started_at,finished_at,received_count,stored_count,duplicate_count,rejected_count,error_summary,initiated_by)
 VALUES(p_device_id,p_adapter_key,CASE WHEN p_error_summary IS NULL THEN 'completed' ELSE 'partial' END,
  p_started_at,p_finished_at,v_received,v_received-v_duplicates,v_duplicates,0,p_error_summary,auth.uid())
 RETURNING id INTO v_run_id;
 INSERT INTO public.attendance_biometric_events(sync_run_id,device_id,source_event_key,device_user_key,occurred_at,event_kind,event_status)
 SELECT v_run_id,p_device_id,x.source_event_key,x.device_user_key,x.occurred_at,x.event_kind,'unmapped'
 FROM jsonb_to_recordset(p_events) AS x(source_event_key text,device_user_key text,occurred_at timestamptz,event_kind text)
 ON CONFLICT(device_id,source_event_key) DO NOTHING;
 GET DIAGNOSTICS v_stored=ROW_COUNT;
 IF v_stored<>v_received-v_duplicates THEN RAISE EXCEPTION 'Concurrent event de-duplication changed; retry the batch.'; END IF;
 RETURN jsonb_build_object('sync_run_id',v_run_id,'received_count',v_received,'stored_count',v_stored,'duplicate_count',v_duplicates,'rejected_count',0);
END $$;
ALTER FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;
