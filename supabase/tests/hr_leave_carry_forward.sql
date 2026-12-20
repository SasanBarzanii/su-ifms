\set ON_ERROR_STOP on
BEGIN;
DO $hr_carry_forward$
DECLARE def text; constraint_def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_carry_forward_batches'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_carry_forward_batch_items'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_carry_forward_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'All carry-forward tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.hr_leave_carry_forward_batches','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_carry_forward_batches','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_carry_forward_batches','DELETE')
 OR has_table_privilege('authenticated','public.hr_leave_carry_forward_batch_items','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_carry_forward_batch_items','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_carry_forward_batch_items','DELETE')
 OR has_table_privilege('authenticated','public.hr_leave_carry_forward_decisions','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_carry_forward_decisions','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_carry_forward_decisions','DELETE') THEN
  RAISE EXCEPTION 'Clients must not directly mutate carry-forward batches, snapshots or decisions';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_carry_forward_decisions'::regclass AND tgname='hr_leave_carry_forward_post' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Approved carry-forward batches must post through the decision trigger';
 END IF;
 IF NOT has_function_privilege('authenticated','private.create_hr_leave_carry_forward_batch(text,text,date,date,text)','EXECUTE') THEN
  RAISE EXCEPTION 'Authenticated users must call the guarded carry-forward RPC';
 END IF;
 SELECT pg_get_functiondef('private.create_hr_leave_carry_forward_batch(text,text,date,date,text)'::regprocedure) INTO def;
 IF position('total_balance' in def)=0 OR position('carry_forward_mode' in def)=0
 OR position('opening_balance' in def)=0 OR position('pg_advisory_xact_lock' in def)=0 OR position('allow_negative_balance' in def)=0 THEN
  RAISE EXCEPTION 'Carry-forward must use explicit total-balance policy and serialized snapshots';
 END IF;
 SELECT pg_get_constraintdef(oid) INTO constraint_def FROM pg_constraint
 WHERE conrelid='public.hr_leave_balance_entries'::regclass AND conname='hr_leave_balance_entries_entry_type_check';
 IF position('carry_forward_adjustment' in constraint_def)=0 THEN RAISE EXCEPTION 'Leave ledger must support carry-forward adjustment entries'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND tablename='hr_leave_balance_entries' AND indexdef ILIKE '%UNIQUE%carry_forward_item_id%') THEN
  RAISE EXCEPTION 'Carry-forward ledger posting must be idempotent per batch item';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_leave_carry_forward')
 OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='approve_leave_carry_forward') THEN
  RAISE EXCEPTION 'Carry-forward permissions are missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.institutional_policy_settings'::regclass AND tgname='institutional_policy_validate_hr_carry_forward' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Carry-forward policy validation trigger must be enabled';
 END IF;
END;
$hr_carry_forward$;
ROLLBACK;
