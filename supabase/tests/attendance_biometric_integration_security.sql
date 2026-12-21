\set ON_ERROR_STOP on
BEGIN;
DO $biometric_security$
DECLARE t text; def text;
BEGIN
 FOREACH t IN ARRAY ARRAY['attendance_biometric_devices','attendance_biometric_device_decisions','attendance_biometric_employee_mappings','attendance_biometric_mapping_decisions','attendance_biometric_sync_runs','attendance_biometric_events','attendance_biometric_event_decisions'] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid=format('public.%I',t)::regclass AND relrowsecurity AND relforcerowsecurity) THEN
   RAISE EXCEPTION 'Biometric table % must enforce RLS',t;
  END IF;
  IF has_table_privilege('authenticated',format('public.%I',t),'UPDATE')
   OR has_table_privilege('authenticated',format('public.%I',t),'DELETE') THEN
   RAISE EXCEPTION 'Biometric history table % must be append-only',t;
  END IF;
 END LOOP;
 IF has_table_privilege('authenticated','public.attendance_biometric_sync_runs','INSERT')
  OR has_table_privilege('authenticated','public.attendance_biometric_events','INSERT') THEN
  RAISE EXCEPTION 'Biometric event writes must be restricted to the atomic batch RPC';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_biometric_sync_runs','INSERT') OR has_table_privilege('authenticated','public.attendance_biometric_events','INSERT') THEN
  RAISE EXCEPTION 'Biometric event intake must be restricted to the atomic batch RPC';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_biometric_sync_runs','INSERT')
  OR has_table_privilege('authenticated','public.attendance_biometric_events','INSERT') THEN
  RAISE EXCEPTION 'Biometric event intake must be available only through the atomic sanitized RPC';
 END IF;
 IF NOT has_function_privilege('authenticated','public.attendance_ingest_biometric_batch(uuid,text,timestamp with time zone,timestamp with time zone,jsonb,text)','EXECUTE') THEN
  RAISE EXCEPTION 'Authenticated importers need the permission-checked batch intake function';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_biometric_device_decision()'::regprocedure) INTO def;
 IF position('created_by=NEW.decided_by' in def)=0 THEN RAISE EXCEPTION 'Device creator self-approval must be blocked'; END IF;
 SELECT pg_get_functiondef('private.validate_attendance_biometric_mapping_decision()'::regprocedure) INTO def;
 IF position('created_by=NEW.decided_by' in def)=0 OR position('pg_advisory_xact_lock' in def)=0 THEN
  RAISE EXCEPTION 'Mapping maker-checker and overlap protection are required';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_biometric_event()'::regprocedure) INTO def;
 IF position('timezone_not_configured' in def)=0 OR position('ambiguous_mapping' in def)=0
  OR position('mode_mismatch' in def)=0 OR position('attendance_effective_operating_mode' in def)=0 THEN
  RAISE EXCEPTION 'Event intake must detect timezone, ambiguous identity and mode exceptions';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_biometric_event_decision()'::regprocedure) INTO def;
 IF position('initiated_by=NEW.decided_by' in def)=0 OR position('event_status' in def)=0 THEN
  RAISE EXCEPTION 'Event reviewer must be independent and only mapped events can be accepted';
 END IF;
 SELECT pg_get_functiondef('public.attendance_ingest_biometric_batch(uuid,text,timestamp with time zone,timestamp with time zone,jsonb,text)'::regprocedure) INTO def;
 IF position('jsonb_array_length(p_events)>1000' in def)=0 OR position('source_event_key !~' in def)=0
  OR position('ON CONFLICT(device_id,source_event_key) DO NOTHING' in def)=0
  OR position('exactly the four allowlisted event fields' in def)=0
  OR position('same source event fingerprint more than once' in def)=0 THEN
  RAISE EXCEPTION 'Batch intake must be bounded and idempotent by device event fingerprint';
 END IF;
 IF EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public'
  AND table_name IN('attendance_biometric_devices','attendance_biometric_events')
  AND column_name ~* '(biometric_template|fingerprint_image|face_image|raw_payload|password|secret_value|access_token)') THEN
  RAISE EXCEPTION 'Raw biometric templates, images, payloads or credential values must not be stored';
 END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_biometric_devices) OR EXISTS(SELECT 1 FROM public.attendance_biometric_events) THEN
  RAISE EXCEPTION 'Biometric integration migration must not seed devices or events';
 END IF;
END;
$biometric_security$;
ROLLBACK;
