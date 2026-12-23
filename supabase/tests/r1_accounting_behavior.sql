-- Behavioral R1 regression. Run only against a fresh disposable local Supabase database.
-- Every synthetic row is rolled back at the end.
\set ON_ERROR_STOP on
BEGIN;

DO $function_security_contract$
DECLARE
  v_owner text;
  v_path text[];
  v_lifecycle_owner text;
  v_lifecycle_path text[];
BEGIN
  SELECT pg_get_userbyid(proowner), proconfig
    INTO v_owner, v_path
    FROM pg_proc
   WHERE oid = 'public.create_journal_entry(date,text,text,uuid,jsonb)'::regprocedure
     AND prosecdef;
  IF v_owner <> 'postgres' OR NOT (v_path @> ARRAY['search_path=""']) THEN
    RAISE EXCEPTION 'journal RPC must be postgres-owned SECURITY DEFINER with an empty search_path';
  END IF;
  IF has_function_privilege('anon', 'public.create_journal_entry(date,text,text,uuid,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous/PUBLIC execution of journal RPC is present';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl
    WHERE p.oid = 'public.create_journal_entry(date,text,text,uuid,jsonb)'::regprocedure
      AND acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'
  ) THEN
    -- acldefault can express owner defaults, but this function has an explicit ACL.
    NULL;
  ELSE
    RAISE EXCEPTION 'PUBLIC retains explicit EXECUTE on journal RPC';
  END IF;
  SELECT pg_get_userbyid(proowner), proconfig
    INTO v_lifecycle_owner, v_lifecycle_path
    FROM pg_proc
   WHERE oid = 'public.enforce_journal_entry_balance()'::regprocedure
     AND prosecdef;
  IF v_lifecycle_owner <> 'postgres'
     OR NOT (v_lifecycle_path @> ARRAY['search_path=""'])
     OR has_function_privilege('authenticated', 'public.enforce_journal_entry_balance()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.enforce_journal_entry_balance()', 'EXECUTE') THEN
    RAISE EXCEPTION 'journal transition trigger function security contract is invalid';
  END IF;
END;
$function_security_contract$;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at
) VALUES
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'authenticated', 'authenticated', 'r1-create@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'authenticated', 'authenticated', 'r1-approve@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'authenticated', 'authenticated', 'r1-read@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now());

INSERT INTO public.permissions (module, action, description) VALUES
  ('accounting', 'view', 'Synthetic R1 test'),
  ('accounting', 'create', 'Synthetic R1 test'),
  ('accounting', 'edit', 'Synthetic R1 test'),
  ('accounting', 'approve', 'Synthetic R1 test'),
  ('accounting', 'reverse', 'Synthetic R1 test'),
  ('accounting', 'close_period', 'Synthetic R1 test'),
  ('accounting', 'reopen_period', 'Synthetic R1 test'),
  ('accounting', 'delete', 'Synthetic R1 test'),
  ('audit', 'view', 'Synthetic R1 test')
ON CONFLICT (module, action) DO NOTHING;
INSERT INTO public.roles (name, description) VALUES
  ('r1-create-test-role', 'Synthetic R1 test'),
  ('r1-approve-test-role', 'Synthetic R1 test'),
  ('r1-read-test-role', 'Synthetic R1 test');
INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r JOIN public.permissions p ON
  (r.name = 'r1-create-test-role' AND (p.module, p.action) IN (('accounting','view'),('accounting','create'),('accounting','edit'),('accounting','approve'),('accounting','delete'),('accounting','reverse'),('accounting','close_period'),('accounting','reopen_period'),('audit','view')))
  OR (r.name = 'r1-approve-test-role' AND (p.module, p.action) IN (('accounting','view'),('accounting','approve')))
  OR (r.name = 'r1-read-test-role' AND (p.module, p.action) = ('accounting','view'));
INSERT INTO public.user_roles (user_id, role_id)
SELECT u.id, r.id FROM (VALUES
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid, 'r1-create-test-role'::text),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc'::uuid, 'r1-approve-test-role'::text),
  ('dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid, 'r1-read-test-role'::text)
) fixture(user_id, role_name) JOIN public.roles r ON r.name = fixture.role_name
JOIN auth.users u ON u.id = fixture.user_id;

INSERT INTO public.chart_of_accounts (
  id, account_code, account_name, account_type, normal_balance, is_postable, is_active
) VALUES
  ('11111111-1111-4111-8111-111111111111', 'R1-TEST-DR', 'Synthetic debit account', 'asset', 'debit', true, true),
  ('22222222-2222-4222-8222-222222222222', 'R1-TEST-CR', 'Synthetic credit account', 'revenue', 'credit', true, true),
  ('33333333-3333-4333-8333-333333333333', 'R1-TEST-INACTIVE', 'Synthetic inactive account', 'asset', 'debit', true, false);
INSERT INTO public.accounting_periods (
  id, period_name, financial_year, period_type, start_date, end_date, status
) VALUES (
  'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee', 'R1 synthetic test period', 'R1-TEST', 'monthly',
  DATE '2026-01-01', DATE '2026-12-31', 'open'
);

DO $period_overlap_denial$
DECLARE v_denied boolean := false;
BEGIN
  BEGIN
    INSERT INTO public.accounting_periods (
      period_name, financial_year, period_type, start_date, end_date, status
    ) VALUES ('R1 overlapping test', 'R1-TEST', 'monthly', DATE '2026-12-31', DATE '2027-01-31', 'open');
  EXCEPTION WHEN exclusion_violation THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'overlapping financial period was accepted'; END IF;
END;
$period_overlap_denial$;
INSERT INTO public.accounting_periods (
  id, period_name, financial_year, period_type, start_date, end_date, status
) VALUES (
  'ffffffff-ffff-4fff-8fff-ffffffffffff', 'R1 synthetic empty period', 'R1-TEST', 'annual',
  DATE '2027-01-01', DATE '2027-12-31', 'open'
);

-- A real authenticated database role may call the narrow RPC but may not insert
-- headers/lines directly or inject trigger-owned identity metadata.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
DO $direct_write_denials$
DECLARE v_denied boolean;
BEGIN
  v_denied := false;
  BEGIN
    INSERT INTO public.journal_entries (entry_number, entry_date, description, created_by)
    VALUES ('R1-DIRECT-DENIED', DATE '2026-06-01', 'bypass', auth.uid());
  EXCEPTION WHEN insufficient_privilege THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'authenticated direct journal header insertion succeeded'; END IF;

  v_denied := false;
  BEGIN
    INSERT INTO public.journal_entry_lines (journal_entry_id, line_number, account_id, debit, credit)
    VALUES (gen_random_uuid(), 1, '11111111-1111-4111-8111-111111111111', 1, 0);
  EXCEPTION WHEN insufficient_privilege THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'authenticated direct journal-line insertion succeeded'; END IF;

  v_denied := false;
  BEGIN
    INSERT INTO public.chart_of_accounts (account_code, account_name, account_type, normal_balance, created_by)
    VALUES ('R1-SPOOF', 'spoof', 'asset', 'debit', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc');
  EXCEPTION WHEN insufficient_privilege THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'authenticated COA creator metadata spoof succeeded'; END IF;

  v_denied := false;
  BEGIN
    INSERT INTO public.permissions (module, action) VALUES ('r1-test', 'spoof');
  EXCEPTION WHEN insufficient_privilege THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'authenticated permission authority mutation succeeded'; END IF;
END;
$direct_write_denials$;

DO $journal_create_and_validation$
DECLARE
  v_id uuid;
  v_created_by uuid;
  v_lines integer;
  v_denied boolean;
  v_message text;
BEGIN
  v_id := public.create_journal_entry(
    DATE '2026-06-15', 'Synthetic balanced test', 'R1-REF',
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
    jsonb_build_array(
      jsonb_build_object('account_id','11111111-1111-4111-8111-111111111111','debit','10.25','credit','0'),
      jsonb_build_object('account_id','22222222-2222-4222-8222-222222222222','debit','0','credit','10.25')
    )
  );
  PERFORM set_config('test.r1_journal_id', v_id::text, true);
  SELECT created_by INTO v_created_by FROM public.journal_entries WHERE id = v_id;
  SELECT count(*) INTO v_lines FROM public.journal_entry_lines WHERE journal_entry_id = v_id;
  IF v_created_by <> auth.uid() OR v_lines <> 2 THEN
    RAISE EXCEPTION 'journal RPC did not create exactly two lines with authenticated creator metadata';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.create_journal_entry(
      DATE '2026-06-15', 'Synthetic imbalance', NULL,
      'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
      jsonb_build_array(
        jsonb_build_object('account_id','11111111-1111-4111-8111-111111111111','debit','10.00','credit','0'),
        jsonb_build_object('account_id','22222222-2222-4222-8222-222222222222','debit','0','credit','9.99')
      )
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message NOT LIKE '%equal debit and credit%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'unbalanced journal RPC succeeded'; END IF;

  v_denied := false;
  BEGIN
    PERFORM public.create_journal_entry(
      DATE '2026-06-15', 'Synthetic precision loss', NULL,
      'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
      jsonb_build_array(
        jsonb_build_object('account_id','11111111-1111-4111-8111-111111111111','debit','1.001','credit','0'),
        jsonb_build_object('account_id','22222222-2222-4222-8222-222222222222','debit','0','credit','1.001')
      )
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message NOT LIKE '%more than two%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'journal RPC silently rounded amounts beyond stored precision'; END IF;

  v_denied := false;
  BEGIN
    PERFORM public.create_journal_entry(
      DATE '2026-06-15', 'Synthetic inactive account', NULL,
      'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
      jsonb_build_array(
        jsonb_build_object('account_id','33333333-3333-4333-8333-333333333333','debit','1.00','credit','0'),
        jsonb_build_object('account_id','22222222-2222-4222-8222-222222222222','debit','0','credit','1.00')
      )
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message NOT LIKE '%inactive, non-postable%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'journal RPC accepted inactive account'; END IF;

  v_denied := false;
  BEGIN
    PERFORM public.create_journal_entry(
      DATE '2027-01-01', 'Synthetic out-of-period', NULL,
      'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
      jsonb_build_array(
        jsonb_build_object('account_id','11111111-1111-4111-8111-111111111111','debit','1.00','credit','0'),
        jsonb_build_object('account_id','22222222-2222-4222-8222-222222222222','debit','0','credit','1.00')
      )
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message NOT LIKE '%outside the selected accounting period%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'journal RPC accepted date outside selected period'; END IF;
END;
$journal_create_and_validation$;

DO $journal_request_idempotency$
DECLARE
  v_request_id uuid := 'abababab-abab-4bab-8bab-abababababab';
  v_first jsonb;
  v_replay jsonb;
  v_denied boolean := false;
  v_message text;
BEGIN
  v_first := public.create_journal_entry(
    DATE '2026-06-15', 'Idempotent synthetic journal', 'R1-IDEMPOTENT',
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
    jsonb_build_array(
      jsonb_build_object('account_id','11111111-1111-4111-8111-111111111111','debit','2.50','credit','0'),
      jsonb_build_object('account_id','22222222-2222-4222-8222-222222222222','debit','0','credit','2.50')
    ),
    v_request_id
  );
  v_replay := public.create_journal_entry(
    DATE '2026-06-15', 'Idempotent synthetic journal', 'R1-IDEMPOTENT',
    'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
    jsonb_build_array(
      jsonb_build_object('account_id','11111111-1111-4111-8111-111111111111','debit','2.50','credit','0'),
      jsonb_build_object('account_id','22222222-2222-4222-8222-222222222222','debit','0','credit','2.50')
    ),
    v_request_id
  );
  IF v_first->>'journal_entry_id' <> v_replay->>'journal_entry_id'
     OR v_first->>'replayed' <> 'false' OR v_replay->>'replayed' <> 'true' THEN
    RAISE EXCEPTION 'same-key journal retry did not return the original result';
  END IF;
  BEGIN
    PERFORM public.create_journal_entry(
      DATE '2026-06-15', 'Different payload', 'R1-IDEMPOTENT',
      'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
      jsonb_build_array(
        jsonb_build_object('account_id','11111111-1111-4111-8111-111111111111','debit','3.50','credit','0'),
        jsonb_build_object('account_id','22222222-2222-4222-8222-222222222222','debit','0','credit','3.50')
      ),
      v_request_id
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message NOT LIKE '%already used for a different journal request%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'idempotency key reuse with a different payload succeeded'; END IF;
  IF (SELECT count(*) FROM public.journal_entries WHERE creation_request_id = v_request_id) <> 1 THEN
    RAISE EXCEPTION 'idempotency request created duplicate journal rows';
  END IF;
END;
$journal_request_idempotency$;

-- A read-only authenticated role cannot create or submit. RLS denial may return
-- zero affected rows; both outcomes leave state unchanged.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', true);
DO $unauthorized_transitions$
DECLARE
  v_id uuid;
  v_rows integer;
  v_denied boolean;
BEGIN
  v_id := current_setting('test.r1_journal_id')::uuid;
  v_denied := false;
  BEGIN
    PERFORM public.create_journal_entry(
      DATE '2026-06-15', 'Unauthorized create', NULL,
      'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
      jsonb_build_array(
        jsonb_build_object('account_id','11111111-1111-4111-8111-111111111111','debit','1.00','credit','0'),
        jsonb_build_object('account_id','22222222-2222-4222-8222-222222222222','debit','0','credit','1.00')
      )
    );
  EXCEPTION WHEN OTHERS THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'read-only user created a journal'; END IF;
  UPDATE public.journal_entries SET status = 'submitted' WHERE id = v_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 0 THEN RAISE EXCEPTION 'read-only user submitted a journal'; END IF;
  v_denied := false;
  BEGIN
    PERFORM public.transition_accounting_period('ffffffff-ffff-4fff-8fff-ffffffffffff', 'closed', NULL);
  EXCEPTION WHEN OTHERS THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'user without close permission transitioned a period'; END IF;
END;
$unauthorized_transitions$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
DO $submission$
DECLARE v_id uuid; v_rows integer; v_period uuid;
BEGIN
  v_id := current_setting('test.r1_journal_id')::uuid;
  SELECT accounting_period_id INTO v_period FROM public.journal_entries WHERE id = v_id;
  IF v_period <> 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee'::uuid
     OR NOT EXISTS (SELECT 1 FROM public.accounting_periods WHERE id = v_period AND status = 'open') THEN
    RAISE EXCEPTION 'authenticated actor cannot see the assigned open accounting period';
  END IF;
  UPDATE public.journal_entries SET status = 'submitted' WHERE id = v_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 1 THEN RAISE EXCEPTION 'authorized create actor could not submit draft'; END IF;
  BEGIN
    UPDATE public.journal_entries SET status = 'submitted' WHERE id = v_id;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 0 THEN RAISE EXCEPTION 'replayed submission changed a non-draft entry'; END IF;
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Invalid journal status transition: submitted to submitted.' THEN RAISE; END IF;
  END;
  IF NOT public.has_permission('accounting','approve') THEN
    RAISE EXCEPTION 'Combined-role journal creator fixture lacks approval permission';
  END IF;
  BEGIN
    UPDATE public.journal_entries SET status='posted' WHERE id=v_id;
    RAISE EXCEPTION 'The maker also posted an ordinary journal';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'journal_independent_poster_required' THEN RAISE; END IF;
  END;
END;
$submission$;

RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', true);
DO $posting_and_ledger$
DECLARE
  v_id uuid;
  v_rows integer;
  v_summary jsonb;
  v_expected_debit numeric;
  v_expected_credit numeric;
  v_page record;
BEGIN
  v_id := current_setting('test.r1_journal_id')::uuid;
  UPDATE public.journal_entries SET status = 'posted' WHERE id = v_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 1 THEN RAISE EXCEPTION 'authorized approver could not post submitted entry'; END IF;

  -- Reconcile persisted posted lines against the database-aggregated GL and
  -- fetch a bounded account page under the same authenticated view role.
  v_summary := public.get_general_ledger_summary(NULL, NULL);
  SELECT COALESCE(sum(l.debit), 0), COALESCE(sum(l.credit), 0)
    INTO v_expected_debit, v_expected_credit
    FROM public.journal_entries j
    JOIN public.journal_entry_lines l ON l.journal_entry_id = j.id
   WHERE j.status = 'posted';
  IF (v_summary->>'debit_total')::numeric <> v_expected_debit
     OR (v_summary->>'credit_total')::numeric <> v_expected_credit
     OR (v_summary->>'debit_total')::numeric <> (v_summary->>'credit_total')::numeric THEN
    RAISE EXCEPTION 'General Ledger summary does not reconcile to persisted posted lines';
  END IF;
  SELECT * INTO v_page FROM public.get_general_ledger_activity_page(
    '11111111-1111-4111-8111-111111111111', NULL, NULL, 2, 0
  );
  IF (SELECT count(*) FROM public.get_general_ledger_activity_page(
    '11111111-1111-4111-8111-111111111111', NULL, NULL, 2, 0
  )) <> 1 OR v_page.debit <> '10.25' OR v_page.credit <> '0.00' THEN
    RAISE EXCEPTION 'bounded General Ledger activity page differs from posted journal history';
  END IF;

END;
$posting_and_ledger$;

-- Classification locks are independent of application validation and preserve
-- ordinary labeling changes for posted accounts.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
DO $posted_account_classification$
DECLARE v_id uuid:='22222222-2222-4222-8222-222222222222'; v_rows integer;
BEGIN
  IF NOT public.has_permission('accounting','edit') THEN
    RAISE EXCEPTION 'Posted-account test fixture lacks edit permission';
  END IF;
  IF NOT (SELECT posting_classification_anchor FROM public.chart_of_accounts WHERE id=v_id) THEN
    RAISE EXCEPTION 'Posting did not anchor the account classification';
  END IF;
  BEGIN
    UPDATE public.chart_of_accounts SET account_type='liability' WHERE id=v_id;
    RAISE EXCEPTION 'A posted revenue account could be reclassified';
  EXCEPTION WHEN check_violation THEN
    IF SQLERRM <> 'posted_account_classification_locked' THEN RAISE; END IF;
  END;
  BEGIN
    UPDATE public.chart_of_accounts SET account_code='R1-HISTORIC-RENAME' WHERE id=v_id;
    RAISE EXCEPTION 'A posted account code changed';
  EXCEPTION WHEN check_violation THEN
    IF SQLERRM <> 'posted_account_classification_locked' THEN RAISE; END IF;
  END;
  UPDATE public.chart_of_accounts SET description='Synthetic permitted label metadata' WHERE id=v_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 1 THEN RAISE EXCEPTION 'Non-financial metadata edits no longer work'; END IF;
  UPDATE public.chart_of_accounts SET account_type='expense'
   WHERE id='33333333-3333-4333-8333-333333333333';
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 1 THEN RAISE EXCEPTION 'Unused accounts could not be reclassified'; END IF;
END;
$posted_account_classification$;


RESET ROLE;

-- A read-only actor cannot invoke the corrective workflow through its narrow
-- SECURITY DEFINER RPC, and the denial creates no reversal row.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', true);
DO $unauthorized_reversal$
DECLARE v_denied boolean := false; v_message text; v_original uuid;
BEGIN
  v_original := current_setting('test.r1_journal_id')::uuid;
  BEGIN
    PERFORM public.create_journal_reversal(
      v_original, DATE '2026-06-20', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
      'Unauthorized synthetic correction', 'abababab-abab-4bab-8bab-abababababab'
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message NOT LIKE '%Permission denied%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied OR EXISTS (SELECT 1 FROM public.journal_entries WHERE reversal_of_id = v_original) THEN
    RAISE EXCEPTION 'actor without accounting.reverse created a correction';
  END IF;
END;
$unauthorized_reversal$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
DO $create_full_reversal$
DECLARE v_original uuid; v_result jsonb; v_replay jsonb; v_denied boolean := false; v_message text;
        v_reversal uuid; v_original_status text;
BEGIN
  v_original := current_setting('test.r1_journal_id')::uuid;
  SELECT status INTO v_original_status FROM public.journal_entries WHERE id = v_original;
  v_result := public.create_journal_reversal(
    v_original, DATE '2026-06-20', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
    'Synthetic correction reason', 'cdcdcdcd-cdcd-4dcd-8dcd-cdcdcdcdcdcd'
  );
  v_reversal := (v_result->>'journal_entry_id')::uuid;
  PERFORM set_config('test.r1_reversal_id', v_reversal::text, true);
  IF v_result->>'replayed' <> 'false' OR v_original_status <> 'posted'
     OR (SELECT status FROM public.journal_entries WHERE id = v_original) <> 'posted'
     OR (SELECT reversal_of_id FROM public.journal_entries WHERE id = v_reversal) <> v_original THEN
    RAISE EXCEPTION 'reversal did not preserve and link the posted original';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.journal_entry_lines original_line
    JOIN public.journal_entry_lines reversal_line
      ON reversal_line.journal_entry_id = v_reversal
     AND reversal_line.line_number = original_line.line_number
    WHERE original_line.journal_entry_id = v_original
      AND (reversal_line.debit <> original_line.credit OR reversal_line.credit <> original_line.debit
           OR reversal_line.account_id <> original_line.account_id)
  ) OR (SELECT count(*) FROM public.journal_entry_lines WHERE journal_entry_id = v_reversal) < 2 THEN
    RAISE EXCEPTION 'corrective lines are not exact opposite persisted lines';
  END IF;
  v_replay := public.create_journal_reversal(
    v_original, DATE '2026-06-20', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
    'Synthetic correction reason', 'cdcdcdcd-cdcd-4dcd-8dcd-cdcdcdcdcdcd'
  );
  IF v_replay->>'journal_entry_id' <> v_reversal::text OR v_replay->>'replayed' <> 'true' THEN
    RAISE EXCEPTION 'reversal retry did not return its original result';
  END IF;
  BEGIN
    PERFORM public.create_journal_reversal(
      v_original, DATE '2026-06-20', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
      'Second request', 'dededede-dede-4ded-8ded-dededededede'
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message NOT LIKE '%already has a full reversal%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'duplicate full reversal was accepted'; END IF;
END;
$create_full_reversal$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
DO $submit_reversal$
DECLARE v_id uuid; v_rows integer;
BEGIN
  v_id := current_setting('test.r1_reversal_id')::uuid;
  UPDATE public.journal_entries SET status = 'submitted' WHERE id = v_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 1 THEN RAISE EXCEPTION 'reversal creator could not submit the corrective draft'; END IF;
  BEGIN
    UPDATE public.journal_entries SET status='posted' WHERE id=v_id;
    RAISE EXCEPTION 'The maker also posted its corrective journal';
  EXCEPTION WHEN insufficient_privilege THEN
    IF SQLERRM <> 'journal_independent_poster_required' THEN RAISE; END IF;
  END;
END;
$submit_reversal$;
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'cccccccc-cccc-4ccc-8ccc-cccccccccccc', true);
DO $post_reversal_and_period$
DECLARE v_id uuid; v_rows integer; v_denied boolean := false;
BEGIN
  v_id := current_setting('test.r1_reversal_id')::uuid;
  UPDATE public.journal_entries SET status = 'posted' WHERE id = v_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 1 OR (SELECT status FROM public.journal_entries WHERE id = v_id) <> 'posted' THEN
    RAISE EXCEPTION 'different authorized approver could not post the corrective journal';
  END IF;
  IF (SELECT approved_by FROM public.journal_entries WHERE id = v_id) <> auth.uid() THEN
    RAISE EXCEPTION 'corrective posting actor metadata is incorrect';
  END IF;
END;
$post_reversal_and_period$;
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
DO $period_reopen$
DECLARE v_denied boolean := false; v_message text;
BEGIN
  PERFORM public.transition_accounting_period('ffffffff-ffff-4fff-8fff-ffffffffffff', 'closed', NULL);
  PERFORM public.transition_accounting_period('ffffffff-ffff-4fff-8fff-ffffffffffff', 'locked', NULL);
  PERFORM set_config('request.jwt.claim.sub', 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', true);
  v_denied := false;
  BEGIN
    PERFORM public.transition_accounting_period(
      'ffffffff-ffff-4fff-8fff-ffffffffffff', 'open', 'Unauthorized synthetic reason'
    );
  EXCEPTION WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS v_message = MESSAGE_TEXT;
    IF v_message NOT LIKE '%Permission denied%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied OR (SELECT status FROM public.accounting_periods
      WHERE id = 'ffffffff-ffff-4fff-8fff-ffffffffffff') <> 'locked' THEN
    RAISE EXCEPTION 'actor without accounting.reopen_period changed a period';
  END IF;
  PERFORM set_config('request.jwt.claim.sub', 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', true);
  v_denied := false;
  BEGIN
    PERFORM public.transition_accounting_period('ffffffff-ffff-4fff-8fff-ffffffffffff', 'open', NULL);
  EXCEPTION WHEN OTHERS THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'period reopened without a mandatory reason'; END IF;
  PERFORM public.transition_accounting_period('ffffffff-ffff-4fff-8fff-ffffffffffff', 'open', 'Synthetic test reason');
  IF (SELECT status FROM public.accounting_periods WHERE id = 'ffffffff-ffff-4fff-8fff-ffffffffffff') <> 'open'
     OR (SELECT status_reason FROM public.accounting_periods WHERE id = 'ffffffff-ffff-4fff-8fff-ffffffffffff') <> 'Synthetic test reason' THEN
    RAISE EXCEPTION 'period reopen state or reason was not retained';
  END IF;
END;
$period_reopen$;
RESET ROLE;

DO $final_integrity$
DECLARE v_id uuid; v_events integer; v_debit numeric; v_credit numeric; v_denied boolean;
BEGIN
  v_id := current_setting('test.r1_journal_id')::uuid;
  IF (SELECT status FROM public.journal_entries WHERE id = v_id) <> 'posted' THEN
    RAISE EXCEPTION 'original journal was changed by the correction workflow';
  END IF;
  SELECT sum(debit), sum(credit) INTO v_debit, v_credit
    FROM public.journal_entry_lines WHERE journal_entry_id = v_id;
  IF v_debit <> 10.25 OR v_credit <> 10.25 THEN
    RAISE EXCEPTION 'persisted journal amounts do not match exact expected totals';
  END IF;
  SELECT count(*) INTO v_events FROM public.audit_logs
   WHERE table_name = 'journal_entries' AND record_id = v_id
     AND action IN ('INSERT','UPDATE');
  IF v_events <> 3 THEN RAISE EXCEPTION 'expected 3 header audit events, found %', v_events; END IF;
  IF (SELECT count(*) FROM public.audit_logs WHERE table_name = 'journal_entries'
       AND record_id = v_id AND user_id = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb') <> 2
     OR (SELECT count(*) FROM public.audit_logs WHERE table_name = 'journal_entries'
       AND record_id = v_id AND user_id = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc') <> 1 THEN
    RAISE EXCEPTION 'journal audit actor attribution is incorrect';
  END IF;
  v_denied := false;
  BEGIN
    DELETE FROM public.chart_of_accounts WHERE id = '11111111-1111-4111-8111-111111111111';
  EXCEPTION WHEN foreign_key_violation THEN v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'account with journal history was destructively removed'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.chart_of_accounts WHERE id = '11111111-1111-4111-8111-111111111111') THEN
    RAISE EXCEPTION 'historical account disappeared after denied deletion';
  END IF;
END;
$final_integrity$;

ROLLBACK;
