\set ON_ERROR_STOP on
BEGIN;
DO $attendance_holidays$
DECLARE def text; view_def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_holiday_calendars'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_holiday_calendar_decisions'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_holiday_entries'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_holiday_entry_decisions'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_calendar_assignments'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.attendance_calendar_assignment_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'All holiday calendar, entry and assignment tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.attendance_holiday_calendars','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_holiday_calendars','DELETE')
  OR has_table_privilege('authenticated','public.attendance_holiday_calendar_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_holiday_calendar_decisions','DELETE')
  OR has_table_privilege('authenticated','public.attendance_holiday_entries','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_holiday_entries','DELETE')
  OR has_table_privilege('authenticated','public.attendance_holiday_entry_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_holiday_entry_decisions','DELETE')
  OR has_table_privilege('authenticated','public.attendance_calendar_assignments','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_calendar_assignments','DELETE')
  OR has_table_privilege('authenticated','public.attendance_calendar_assignment_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.attendance_calendar_assignment_decisions','DELETE') THEN
  RAISE EXCEPTION 'Holiday calendars, entries and assignments must be append-only';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_holiday_calendars'::regclass AND tgname='attendance_holiday_calendar_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_holiday_calendar_decisions'::regclass AND tgname='attendance_holiday_calendar_decision_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_holiday_entries'::regclass AND tgname='attendance_holiday_entry_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_holiday_entry_decisions'::regclass AND tgname='attendance_holiday_entry_decision_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_calendar_assignments'::regclass AND tgname='attendance_calendar_assignment_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_calendar_assignment_decisions'::regclass AND tgname='attendance_calendar_assignment_decision_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Holiday calendar and assignment validation triggers are required';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_holiday_calendars'::regclass AND tgname='attendance_holiday_calendars_audit' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_calendar_assignments'::regclass AND tgname='attendance_calendar_assignments_audit' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Holiday calendars and assignments must be audited';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='manage_calendars')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='approve_calendars')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='manage_calendar_assignments')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='attendance' AND action='approve_calendar_assignments') THEN
  RAISE EXCEPTION 'Holiday calendar permissions are missing';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_policy_setting()'::regprocedure) INTO def;
 IF position('allow_overlapping_holidays' in def)=0 OR position('allow_overlapping_calendar_assignments' in def)=0 THEN
  RAISE EXCEPTION 'Holiday overlap settings must be supported by Attendance policy validation';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_holiday_entry_decision()'::regprocedure) INTO def;
 IF position('allow_overlapping_holidays' in def)=0 OR position('FOR UPDATE' in def)=0 OR position('created_by=NEW.decided_by' in def)=0 THEN
  RAISE EXCEPTION 'Holiday approval must enforce explicit overlap policy, serialization and maker-checker';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_calendar_assignment_decision()'::regprocedure) INTO def;
 IF position('allow_overlapping_calendar_assignments' in def)=0 OR position('FOR UPDATE' in def)=0 OR position('created_by=NEW.decided_by' in def)=0 OR position('has_permission(''hr'',''view'')' in def)=0 THEN
  RAISE EXCEPTION 'Calendar assignment approval must enforce explicit overlap policy, serialization and maker-checker';
 END IF;
 SELECT pg_get_viewdef('public.attendance_effective_holidays'::regclass,true) INTO view_def;
 IF position('decision' in view_def)=0 OR
  position('security_invoker' in (SELECT reloptions::text FROM pg_class WHERE oid='public.attendance_effective_holidays'::regclass))=0 OR
  NOT has_table_privilege('authenticated','public.attendance_effective_holidays','SELECT') THEN
  RAISE EXCEPTION 'Effective holidays view must expose approved entries using invoker security';
 END IF;
END;
$attendance_holidays$;
ROLLBACK;
