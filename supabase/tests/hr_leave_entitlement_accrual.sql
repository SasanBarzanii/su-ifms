\set ON_ERROR_STOP on
BEGIN;
DO $hr_accrual$
DECLARE def text; constraint_def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_accrual_batches'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_accrual_batch_items'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_accrual_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'All leave accrual tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.hr_leave_accrual_batches','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_accrual_batches','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_accrual_batches','DELETE')
 OR has_table_privilege('authenticated','public.hr_leave_accrual_batch_items','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_accrual_batch_items','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_accrual_batch_items','DELETE')
 OR has_table_privilege('authenticated','public.hr_leave_accrual_decisions','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_accrual_decisions','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_accrual_decisions','DELETE') THEN
  RAISE EXCEPTION 'Clients must not mutate accrual batches, snapshots or decisions directly';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_accrual_decisions'::regclass AND tgname='hr_leave_accrual_post' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Approved accrual batches must post through the decision trigger';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND tablename='hr_leave_balance_entries' AND indexdef ILIKE '%UNIQUE%accrual_item_id%') THEN
  RAISE EXCEPTION 'Accrual ledger posting must be idempotent per employee and batch';
 END IF;
 SELECT pg_get_functiondef('private.create_hr_leave_accrual_batch(text,text,date,date,text)'::regprocedure) INTO def;
 IF position('fixed_per_period' in def)=0 OR position('eligible_employment_types' in def)=0
 OR position('eligible_employment_statuses' in def)=0 OR position('prorate_partial_periods' in def)=0
 OR position('maximum_balance' in def)=0 OR position('eligibility_basis' in def)=0 OR position('proration_basis' in def)=0 THEN
  RAISE EXCEPTION 'Accrual calculation must use explicitly configured policy fields';
 END IF;
 SELECT pg_get_constraintdef(oid) INTO constraint_def FROM pg_constraint
 WHERE conrelid='public.hr_leave_balance_entries'::regclass AND conname='hr_leave_balance_entries_entry_type_check';
 IF position('entitlement_accrual' in constraint_def)=0 THEN RAISE EXCEPTION 'Leave ledger must support entitlement accrual entries'; END IF;
 IF NOT has_function_privilege('authenticated','private.create_hr_leave_accrual_batch(text,text,date,date,text)','EXECUTE') THEN RAISE EXCEPTION 'Authenticated users must call the guarded accrual batch RPC'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_leave_accruals')
 OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='approve_leave_accruals') THEN
  RAISE EXCEPTION 'Leave accrual permissions are missing';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.institutional_policy_settings'::regclass AND tgname='institutional_policy_validate_hr_options' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Approved HR policy validation must remain enabled';
 END IF;
END;
$hr_accrual$;
ROLLBACK;
