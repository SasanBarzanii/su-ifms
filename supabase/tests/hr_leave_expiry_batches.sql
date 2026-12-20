\set ON_ERROR_STOP on
BEGIN;
DO $hr_expiry$
DECLARE def text; constraint_def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_expiry_batches'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_expiry_batch_items'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_expiry_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'All leave expiry tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.hr_leave_expiry_batches','INSERT')
  OR has_table_privilege('authenticated','public.hr_leave_expiry_batches','UPDATE')
  OR has_table_privilege('authenticated','public.hr_leave_expiry_batches','DELETE')
  OR has_table_privilege('authenticated','public.hr_leave_expiry_batch_items','INSERT')
  OR has_table_privilege('authenticated','public.hr_leave_expiry_batch_items','UPDATE')
  OR has_table_privilege('authenticated','public.hr_leave_expiry_batch_items','DELETE')
  OR has_table_privilege('authenticated','public.hr_leave_expiry_decisions','INSERT')
  OR has_table_privilege('authenticated','public.hr_leave_expiry_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.hr_leave_expiry_decisions','DELETE') THEN
  RAISE EXCEPTION 'Clients must not directly mutate leave expiry batches, snapshots or decisions';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_expiry_decisions'::regclass AND tgname='hr_leave_expiry_post' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Approved expiry batches must post through the decision trigger';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_expiry_batches'::regclass AND tgname='hr_leave_expiry_batches_append_only' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_expiry_batch_items'::regclass AND tgname='hr_leave_expiry_items_append_only' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_expiry_decisions'::regclass AND tgname='hr_leave_expiry_decisions_append_only' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Leave expiry history must be append-only';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.institutional_policy_settings'::regclass AND tgname='institutional_policy_validate_hr_leave_expiry' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Leave expiry policy validation trigger is missing';
 END IF;
 IF NOT has_function_privilege('authenticated','private.create_hr_leave_expiry_batch(text,text,date,date,date,text)','EXECUTE') THEN
  RAISE EXCEPTION 'Authenticated users must use the guarded leave expiry batch RPC';
 END IF;
 SELECT pg_get_functiondef('private.create_hr_leave_expiry_batch(text,text,date,date,date,text)'::regprocedure) INTO def;
 IF position('expiry_mode' in def)=0 OR position('total_balance' in def)=0 OR position('policy_setting_id' in def)=0 OR position('carry_forward_mode' in def)=0
  OR position('FOR UPDATE' in def)=0 OR position('expiry_date' in def)=0 THEN
  RAISE EXCEPTION 'Expiry batch creation must use explicit policy, period and employee snapshots';
 END IF;
 SELECT pg_get_constraintdef(oid) INTO constraint_def FROM pg_constraint
 WHERE conrelid='public.hr_leave_balance_entries'::regclass AND conname='hr_leave_balance_entries_entry_type_check';
 IF position('leave_expiry' in constraint_def)=0 THEN RAISE EXCEPTION 'Leave ledger must support expiry entries'; END IF;
 SELECT pg_get_constraintdef(oid) INTO constraint_def FROM pg_constraint
 WHERE conrelid='public.hr_leave_balance_entries'::regclass AND conname='hr_leave_balance_entries_origin_check';
 IF position('expiry_item_id' in constraint_def)=0 THEN RAISE EXCEPTION 'Expiry ledger entries must reference their immutable batch item'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND tablename='hr_leave_balance_entries' AND indexdef ILIKE '%UNIQUE%expiry_item_id%') THEN
  RAISE EXCEPTION 'Leave expiry ledger posting must be idempotent per batch item';
 END IF;
 SELECT pg_get_functiondef('private.validate_hr_leave_expiry_policy()'::regprocedure) INTO def;
 IF position('expiry_mode' in def)=0 OR position('total_balance' in def)=0 OR position('eligible_employment_types' in def)=0 THEN
  RAISE EXCEPTION 'Expiry policy mode, scope and employee eligibility must be validated';
 END IF;
 SELECT pg_get_functiondef('private.post_hr_leave_expiry_decision()'::regprocedure) INTO def;
 IF position('employment_status_snapshot' in def)=0 OR position('opening_balance' in def)=0 OR position('expiry_item_id' in def)=0 THEN
  RAISE EXCEPTION 'Expiry approval must recheck employee snapshots and post linked ledger entries';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_leave_expiry')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='approve_leave_expiry') THEN
  RAISE EXCEPTION 'Leave expiry permissions are missing';
 END IF;
 SELECT pg_get_functiondef('public.hr_policy_options(date)'::regprocedure) INTO def;
 IF position('manage_leave_expiry' in def)=0 OR position('approve_leave_expiry' in def)=0 THEN
  RAISE EXCEPTION 'Leave expiry permissions must be able to read HR policy options';
 END IF;
END;
$hr_expiry$;
ROLLBACK;
