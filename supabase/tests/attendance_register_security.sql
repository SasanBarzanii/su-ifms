\set ON_ERROR_STOP on
BEGIN;
DO $attendance_register$
DECLARE def text; view_def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_daily_records'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_daily_record_decisions'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_daily_record_correction_requests'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_daily_record_correction_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'All Attendance register and correction tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_daily_records','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_daily_records','DELETE')
  OR has_table_privilege('authenticated','public.attendance_daily_record_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_daily_record_decisions','DELETE')
  OR has_table_privilege('authenticated','public.attendance_daily_record_correction_requests','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_daily_record_correction_requests','DELETE')
  OR has_table_privilege('authenticated','public.attendance_daily_record_correction_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_daily_record_correction_decisions','DELETE') THEN
  RAISE EXCEPTION 'Attendance register and correction history must be append-only';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_daily_records'::regclass AND tgname='attendance_daily_record_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_daily_record_decisions'::regclass AND tgname='attendance_daily_record_decision_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_daily_record_correction_requests'::regclass AND tgname='attendance_daily_correction_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_daily_record_correction_decisions'::regclass AND tgname='attendance_daily_correction_decision_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Attendance register and correction validation triggers are required';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_daily_records'::regclass AND tgname='attendance_daily_records_audit' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_work_schedules'::regclass AND tgname='attendance_schedules_audit' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Attendance schedule and register records must be audited';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='record')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='review')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='correct')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='approve_corrections') THEN
  RAISE EXCEPTION 'Attendance register permissions are missing';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_daily_payload(uuid,date,uuid,text,jsonb,uuid)'::regprocedure) INTO def;
 IF position('manual_attendance_allowed' in def)=0 OR position('attendance_approval_required' in def)=0
  OR position('attendance_statuses' in def)=0 OR position('allow_split_shifts' in def)=0
  OR position('allow_overnight_shifts' in def)=0 OR position('FOR UPDATE' in def)=0 THEN
  RAISE EXCEPTION 'Attendance entry must use explicit approved policy and lock the employee record';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_daily_record()'::regprocedure) INTO def;
 IF position('has_permission(''attendance'',''record'')' in def)=0 OR position('has_permission(''hr'',''view'')' in def)=0 THEN RAISE EXCEPTION 'Attendance recording permission is required'; END IF;
 SELECT pg_get_functiondef('private.validate_attendance_daily_record_decision()'::regprocedure) INTO def;
 IF position('v_record.created_by=NEW.decided_by' in def)=0 OR position('has_permission(''attendance'',''review'')' in def)=0 THEN
  RAISE EXCEPTION 'Attendance record decisions must enforce maker-checker';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_daily_correction()'::regprocedure) INTO def;
 IF position('v_record.approval_required' in def)=0 OR position('has_permission(''attendance'',''correct'')' in def)=0 THEN
  RAISE EXCEPTION 'Only effective records may be corrected by authorized users';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_daily_correction_decision()'::regprocedure) INTO def;
 IF position('v_request.created_by=NEW.decided_by' in def)=0 OR position('approve_corrections' in def)=0 THEN
  RAISE EXCEPTION 'Attendance correction decisions must enforce maker-checker';
 END IF;
 SELECT pg_get_viewdef('public.attendance_effective_daily_records'::regclass,true) INTO view_def;
 IF position('security_invoker' in (SELECT reloptions::text FROM pg_class WHERE oid='public.attendance_effective_daily_records'::regclass))=0
  OR position('decision' in view_def)=0 OR NOT has_table_privilege('authenticated','public.attendance_effective_daily_records','SELECT') THEN
  RAISE EXCEPTION 'The effective Attendance view must respect invoker permissions and expose approved data only';
 END IF;
 SELECT pg_get_functiondef('private.audit_attendance_record()'::regprocedure) INTO def;
 IF position('attendance' in def)=0 OR position('NEW.id' in def)=0 THEN RAISE EXCEPTION 'Attendance audit events must use the dedicated attendance module.'; END IF;
 IF NOT has_function_privilege('authenticated','public.attendance_record_employee_options(date)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.attendance_employee_directory_options()','EXECUTE') THEN
  RAISE EXCEPTION 'Attendance employee options RPC must be granted to authenticated users';
 END IF;
END;
$attendance_register$;
ROLLBACK;
