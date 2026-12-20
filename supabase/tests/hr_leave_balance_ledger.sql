\set ON_ERROR_STOP on
BEGIN;
DO $hr_balance$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_balance_entries'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_balance_adjustments'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_balance_adjustment_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'All leave balance tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.hr_leave_balance_entries','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_balance_entries','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_balance_entries','DELETE')
 OR has_table_privilege('authenticated','public.hr_leave_balance_adjustments','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_balance_adjustments','DELETE')
 OR has_table_privilege('authenticated','public.hr_leave_balance_adjustment_decisions','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_balance_adjustment_decisions','DELETE') THEN
  RAISE EXCEPTION 'Clients must not mutate ledger entries or adjustment history';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_decisions'::regclass AND tgname='hr_leave_approved_balance_usage' AND tgenabled='O')
 OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_balance_adjustment_decisions'::regclass AND tgname='hr_leave_balance_adjustment_post' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Leave usage and approved adjustments must post to the ledger';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND tablename='hr_leave_balance_entries' AND indexdef ILIKE '%UNIQUE%leave_request_id%') THEN
  RAISE EXCEPTION 'Leave usage ledger must be idempotent per request';
 END IF;
 SELECT pg_get_functiondef('private.hr_leave_entitlement_rule(date,text,text)'::regprocedure) INTO def;
 IF position('allow_manual_adjustments' in def)=0 OR position('allow_leave_deduction' in def)=0 OR position('allow_negative_balance' in def)=0 THEN
  RAISE EXCEPTION 'Entitlement policy flags must be explicit';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='view_leave_balances')
 OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_leave_balances')
 OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='approve_leave_balance_adjustments') THEN
  RAISE EXCEPTION 'Leave balance permissions are missing';
 END IF;
END;
$hr_balance$;
ROLLBACK;
