\set ON_ERROR_STOP on
BEGIN;
DO $hr_leave_expiry$
DECLARE def text; constraint_def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_balance_lots'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_lot_movements'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_expiry_batches'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_expiry_batch_items'::regclass AND relrowsecurity AND relforcerowsecurity)
 OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_leave_expiry_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'All leave allocation and expiry tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.hr_leave_balance_lots','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_balance_lots','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_balance_lots','DELETE')
 OR has_table_privilege('authenticated','public.hr_leave_lot_movements','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_lot_movements','UPDATE')
 OR has_table_privilege('authenticated','public.hr_leave_lot_movements','DELETE')
 OR has_table_privilege('authenticated','public.hr_leave_expiry_batches','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_expiry_batch_items','INSERT')
 OR has_table_privilege('authenticated','public.hr_leave_expiry_decisions','INSERT') THEN
  RAISE EXCEPTION 'Clients must not directly mutate grant lots, allocations, expiry batches or decisions';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_balance_entries'::regclass AND tgname='hr_leave_balance_lot_track' AND tgenabled='O')
 OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_leave_expiry_decisions'::regclass AND tgname='hr_leave_expiry_post' AND tgenabled='O')
 OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.institutional_policy_settings'::regclass AND tgname='institutional_policy_validate_hr_leave_expiry' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Grant allocation, expiry posting and policy validation triggers must be enabled';
 END IF;
 SELECT pg_get_functiondef('private.validate_hr_leave_expiry_policy()'::regprocedure) INTO def;
 IF position('allocation_method' in def)=0 OR position('days_after_credit' in def)=0 OR position('earliest_expiry' in def)=0 OR position('oldest_credit' in def)=0 OR position('newest_credit' in def)=0 OR position('days_after_credit requires an explicit allocation_method' in def)=0 THEN
  RAISE EXCEPTION 'Expiry policy must require an explicit allocation method';
 END IF;
 SELECT pg_get_functiondef('private.track_hr_leave_balance_lot()'::regprocedure) INTO def;
 IF position('expiry_item_id' in def)=0 OR position('legacy_opening' in def)=0 OR position('expires_on' in def)=0
 OR position('v_method' in def)=0 OR position('earliest_expiry' in def)=0 OR position('oldest_credit' in def)=0 OR position('newest_credit' in def)=0
 OR position('OR v_method IS NULL THEN l.grant_date' in def)=0 OR position('An approved allocation_method must be configured' in def)=0 THEN
  RAISE EXCEPTION 'Grant allocation must preserve expiry lots and use an explicit configurable allocation method';
 END IF;
 SELECT pg_get_functiondef('private.create_hr_leave_expiry_batch(text,text,date,text)'::regprocedure) INTO def;
 IF position('expires_on<=p_as_of_date' in def)=0 OR position('legacy_opening' in def)=0
 OR position('available_units' in def)=0 THEN
  RAISE EXCEPTION 'Expiry batches must use recorded grant expiry dates and exclude legacy opening lots';
 END IF;
 SELECT pg_get_functiondef('private.post_hr_leave_expiry_decision()'::regprocedure) INTO def;
 IF position('cannot approve their own' in def)=0 OR position('availability changed' in def)=0
 OR position('Eligible grant lots changed' in def)=0 OR position('leave_expiry' in def)=0 THEN
  RAISE EXCEPTION 'Expiry approval must enforce maker-checker, stale snapshot protection and ledger posting';
 END IF;
 SELECT pg_get_constraintdef(oid) INTO constraint_def FROM pg_constraint
 WHERE conrelid='public.hr_leave_balance_entries'::regclass AND conname='hr_leave_balance_entries_origin_check';
 IF position('expiry_item_id' in constraint_def)=0 OR position('leave_expiry' in constraint_def)=0 THEN
  RAISE EXCEPTION 'Expiry ledger entries must have an explicit expiry batch item origin';
 END IF;
 SELECT pg_get_functiondef('public.hr_policy_options(date)'::regprocedure) INTO def;
 IF position('view_performance_reviews' in def)=0 OR position('view_separations' in def)=0
 OR position('manage_leave_expiry' in def)=0 OR position('approve_leave_expiry' in def)=0 THEN
  RAISE EXCEPTION 'Expiry policy access must preserve current HR separation and performance review access';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_leave_expiry')
 OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='approve_leave_expiry') THEN
  RAISE EXCEPTION 'Leave expiry permissions are missing';
 END IF;
 IF NOT has_function_privilege('authenticated','public.hr_leave_expiry_batch_create(text,text,date,text)','EXECUTE')
 OR NOT has_function_privilege('authenticated','public.hr_leave_expiry_decision_create(uuid,text,text)','EXECUTE') THEN
  RAISE EXCEPTION 'Authenticated clients must use the guarded expiry RPCs';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND tablename='hr_leave_expiry_decisions' AND indexdef ILIKE '%UNIQUE%batch_id%')
 OR NOT EXISTS(SELECT 1 FROM pg_indexes WHERE schemaname='public' AND tablename='hr_leave_lot_movements' AND indexdef ILIKE '%UNIQUE%lot_id%balance_entry_id%') THEN
  RAISE EXCEPTION 'Expiry decisions and lot movements must be idempotent';
 END IF;
END;
$hr_leave_expiry$;
ROLLBACK;
