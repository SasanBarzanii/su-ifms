-- Preserve all existing financial references and sequence state. Pad only to
-- the historical minimum width: PostgreSQL lpad truncates longer strings.
-- This forward-only migration changes exactly one formatting expression per
-- latest authoritative writer; CREATE OR REPLACE preserves existing ACLs and owners.

CREATE FUNCTION private.format_financial_reference_sequence(p_value bigint,p_min_width integer)
RETURNS text
LANGUAGE sql IMMUTABLE STRICT SECURITY INVOKER
SET search_path=''
AS $function$
 SELECT pg_catalog.lpad(p_value::text,greatest(p_min_width,pg_catalog.length(p_value::text)),'0');
$function$;
ALTER FUNCTION private.format_financial_reference_sequence(bigint,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.format_financial_reference_sequence(bigint,integer)
 FROM PUBLIC,anon,authenticated,service_role;

-- Latest authoritative definition from 20261211100000_r1_accounting_authorization_closure.sql.
CREATE OR REPLACE FUNCTION public.create_journal_entry(
  p_entry_date date,
  p_description text,
  p_reference_number text,
  p_accounting_period_id uuid,
  p_lines jsonb,
  p_request_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_entry_id uuid;
  v_entry_number text;
  v_line jsonb;
  v_account_id uuid;
  v_debit numeric;
  v_credit numeric;
  v_total_debit numeric := 0;
  v_total_credit numeric := 0;
  v_line_number integer := 0;
  v_period_status text;
  v_period_start date;
  v_period_end date;
  v_account_active boolean;
  v_account_postable boolean;
  v_request_fingerprint bytea;
  v_existing_fingerprint bytea;
  v_existing_id uuid;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.';
  END IF;
  IF NOT public.has_permission('accounting', 'create') THEN
    RAISE EXCEPTION 'You do not have permission to create journal entries.';
  END IF;
  IF p_entry_date IS NULL THEN
    RAISE EXCEPTION 'Journal entry date is required.';
  END IF;
  IF p_description IS NULL OR btrim(p_description) = '' THEN
    RAISE EXCEPTION 'Journal entry description is required.';
  END IF;
  IF p_lines IS NULL OR jsonb_typeof(p_lines) <> 'array'
     OR jsonb_array_length(p_lines) < 2 THEN
    RAISE EXCEPTION 'At least two journal lines are required.';
  END IF;
  IF p_request_id IS NULL THEN
    RAISE EXCEPTION 'An idempotency request identifier is required.';
  END IF;

  v_request_fingerprint := extensions.digest(
    jsonb_build_object(
      'entry_date', p_entry_date,
      'description', btrim(p_description),
      'reference_number', NULLIF(btrim(p_reference_number), ''),
      'accounting_period_id', p_accounting_period_id,
      'lines', p_lines
    )::text,
    'sha256'
  );
  SELECT id, creation_request_fingerprint
    INTO v_existing_id, v_existing_fingerprint
    FROM public.journal_entries
   WHERE created_by = (SELECT auth.uid())
     AND creation_request_id = p_request_id;
  IF FOUND THEN
    IF v_existing_fingerprint IS DISTINCT FROM v_request_fingerprint THEN
      RAISE EXCEPTION 'The idempotency key was already used for a different journal request.';
    END IF;
    RETURN jsonb_build_object('journal_entry_id', v_existing_id, 'replayed', true);
  END IF;

  IF p_accounting_period_id IS NOT NULL THEN
    SELECT status, start_date, end_date
      INTO v_period_status, v_period_start, v_period_end
      FROM public.accounting_periods
     WHERE id = p_accounting_period_id
     FOR UPDATE;
    IF NOT FOUND OR v_period_status <> 'open' THEN
      RAISE EXCEPTION 'The selected accounting period is not open.';
    END IF;
    IF p_entry_date < v_period_start OR p_entry_date > v_period_end THEN
      RAISE EXCEPTION 'Journal entry date is outside the selected accounting period.';
    END IF;
  END IF;

  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number := v_line_number + 1;
    IF jsonb_typeof(v_line) <> 'object' THEN
      RAISE EXCEPTION 'Each journal line must be an object.';
    END IF;
    IF COALESCE(v_line->>'account_id', '') = '' THEN
      RAISE EXCEPTION 'Account is required on journal line %.', v_line_number;
    END IF;
    BEGIN
      v_account_id := (v_line->>'account_id')::uuid;
      v_debit := COALESCE((v_line->>'debit')::numeric, 0);
      v_credit := COALESCE((v_line->>'credit')::numeric, 0);
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid account or amount on journal line %.', v_line_number;
    END;

    -- numeric(20,2) storage rounds input. Reject values that would lose cents
    -- before the cast to the persisted column; this is an exact representability
    -- rule, not an accounting tolerance.
    IF trunc(v_debit, 2) <> v_debit OR trunc(v_credit, 2) <> v_credit THEN
      RAISE EXCEPTION 'Journal amounts may not contain more than two non-zero decimal places.';
    END IF;
    IF v_debit < 0 OR v_credit < 0 THEN
      RAISE EXCEPTION 'Negative amounts are not allowed.';
    END IF;
    IF (v_debit > 0 AND v_credit > 0) OR (v_debit = 0 AND v_credit = 0) THEN
      RAISE EXCEPTION 'Each line must have either a debit or a credit amount.';
    END IF;

    SELECT is_active, is_postable
      INTO v_account_active, v_account_postable
      FROM public.chart_of_accounts
     WHERE id = v_account_id
     FOR SHARE;
    IF NOT FOUND OR v_account_active IS DISTINCT FROM true
       OR v_account_postable IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'Journal line % references an inactive, non-postable, or unavailable account.', v_line_number;
    END IF;
    v_total_debit := v_total_debit + v_debit;
    v_total_credit := v_total_credit + v_credit;
  END LOOP;

  IF v_total_debit <= 0 OR v_total_debit <> v_total_credit THEN
    RAISE EXCEPTION 'Journal entry must have equal debit and credit totals greater than zero.';
  END IF;

  v_entry_number := 'JE-' || to_char(p_entry_date, 'YYYYMM') || '-'
    || private.format_financial_reference_sequence(nextval('public.journal_entry_number_seq'), 6);
  BEGIN
  INSERT INTO public.journal_entries (
    entry_number, entry_date, description, reference_number, status,
    accounting_period_id, created_by, creation_request_id,
    creation_request_fingerprint
  ) VALUES (
    v_entry_number, p_entry_date, btrim(p_description),
    NULLIF(btrim(p_reference_number), ''), 'draft',
    p_accounting_period_id, (SELECT auth.uid()), p_request_id,
    v_request_fingerprint
  ) RETURNING id INTO v_entry_id;

  v_line_number := 0;
  FOR v_line IN SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number := v_line_number + 1;
    INSERT INTO public.journal_entry_lines (
      journal_entry_id, line_number, account_id, description, debit, credit
    ) VALUES (
      v_entry_id, v_line_number, (v_line->>'account_id')::uuid,
      NULLIF(btrim(v_line->>'description'), ''),
      COALESCE((v_line->>'debit')::numeric, 0),
      COALESCE((v_line->>'credit')::numeric, 0)
    );
  END LOOP;
  RETURN jsonb_build_object('journal_entry_id', v_entry_id, 'replayed', false);
  EXCEPTION WHEN unique_violation THEN
    SELECT id, creation_request_fingerprint
      INTO v_existing_id, v_existing_fingerprint
      FROM public.journal_entries
     WHERE created_by = (SELECT auth.uid())
       AND creation_request_id = p_request_id;
    IF NOT FOUND OR v_existing_fingerprint IS DISTINCT FROM v_request_fingerprint THEN
      RAISE;
    END IF;
    RETURN jsonb_build_object('journal_entry_id', v_existing_id, 'replayed', true);
  END;
END;
$function$;

-- Latest authoritative definition from 20261213110000_r1_reversal_idempotency_concurrency.sql.
CREATE OR REPLACE FUNCTION public.create_journal_reversal(
  p_original_id uuid,
  p_entry_date date,
  p_accounting_period_id uuid,
  p_reason text,
  p_request_id uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_original public.journal_entries%ROWTYPE;
  v_period public.accounting_periods%ROWTYPE;
  v_existing_id uuid;
  v_existing_fingerprint bytea;
  v_fingerprint bytea;
  v_new_id uuid;
  v_line record;
  v_number text;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN RAISE EXCEPTION 'Authentication is required.'; END IF;
  IF NOT public.has_permission('accounting', 'reverse') THEN RAISE EXCEPTION 'Permission denied.'; END IF;
  IF p_original_id IS NULL OR p_entry_date IS NULL OR p_accounting_period_id IS NULL
     OR p_request_id IS NULL OR p_reason IS NULL OR btrim(p_reason) = '' THEN
    RAISE EXCEPTION 'Original journal, date, open period, reason and request identifier are required.';
  END IF;
  IF length(btrim(p_reason)) > 2000 THEN RAISE EXCEPTION 'The reversal reason is too long.'; END IF;

  v_fingerprint := extensions.digest(pg_catalog.jsonb_build_object(
    'original_id', p_original_id, 'entry_date', p_entry_date,
    'period_id', p_accounting_period_id, 'reason', btrim(p_reason)
  )::text, 'sha256');
  SELECT id, creation_request_fingerprint INTO v_existing_id, v_existing_fingerprint
    FROM public.journal_entries
   WHERE created_by = (SELECT auth.uid()) AND creation_request_id = p_request_id;
  IF FOUND THEN
    IF v_existing_fingerprint IS DISTINCT FROM v_fingerprint THEN
      RAISE EXCEPTION 'The idempotency key was already used for a different request.';
    END IF;
    RETURN pg_catalog.jsonb_build_object('journal_entry_id', v_existing_id, 'replayed', true);
  END IF;

  SELECT * INTO v_original FROM public.journal_entries
   WHERE id = p_original_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Only an unreversed posted original journal can be corrected.';
  END IF;

  -- Recheck after acquiring the original-row lock. Under READ COMMITTED this
  -- statement sees a concurrent transaction that committed while we waited.
  -- Identical requests replay the first correction; reused keys with a
  -- different payload remain rejected.
  SELECT id, creation_request_fingerprint INTO v_existing_id, v_existing_fingerprint
    FROM public.journal_entries
   WHERE created_by = (SELECT auth.uid()) AND creation_request_id = p_request_id;
  IF FOUND THEN
    IF v_existing_fingerprint IS DISTINCT FROM v_fingerprint THEN
      RAISE EXCEPTION 'The idempotency key was already used for a different request.';
    END IF;
    RETURN pg_catalog.jsonb_build_object('journal_entry_id', v_existing_id, 'replayed', true);
  END IF;

  IF v_original.status <> 'posted' OR v_original.reversal_of_id IS NOT NULL THEN
    RAISE EXCEPTION 'Only an unreversed posted original journal can be corrected.';
  END IF;
  SELECT * INTO v_period FROM public.accounting_periods
   WHERE id = p_accounting_period_id FOR UPDATE;
  IF NOT FOUND OR v_period.status <> 'open'
     OR p_entry_date < v_period.start_date OR p_entry_date > v_period.end_date THEN
    RAISE EXCEPTION 'The correction date must fall within the selected open period.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.journal_entries WHERE reversal_of_id = p_original_id) THEN
    RAISE EXCEPTION 'This original journal already has a full reversal.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.journal_entry_lines WHERE journal_entry_id = p_original_id)
     OR (SELECT sum(debit) FROM public.journal_entry_lines WHERE journal_entry_id = p_original_id)
        IS DISTINCT FROM
        (SELECT sum(credit) FROM public.journal_entry_lines WHERE journal_entry_id = p_original_id) THEN
    RAISE EXCEPTION 'The original journal does not have balanced persisted lines.';
  END IF;

  v_number := 'JE-' || pg_catalog.to_char(p_entry_date, 'YYYYMM') || '-'
    || private.format_financial_reference_sequence(pg_catalog.nextval('public.journal_entry_number_seq'), 6);
  INSERT INTO public.journal_entries (
    entry_number, entry_date, description, reference_number, status,
    accounting_period_id, created_by, creation_request_id,
    creation_request_fingerprint, reversal_of_id, reversal_reason
  ) VALUES (
    v_number, p_entry_date,
    'Full reversal of ' || v_original.entry_number || ': ' || btrim(p_reason),
    v_original.entry_number, 'draft', p_accounting_period_id,
    (SELECT auth.uid()), p_request_id, v_fingerprint,
    p_original_id, btrim(p_reason)
  ) RETURNING id INTO v_new_id;

  FOR v_line IN SELECT * FROM public.journal_entry_lines
    WHERE journal_entry_id = p_original_id ORDER BY line_number
  LOOP
    INSERT INTO public.journal_entry_lines (
      journal_entry_id, line_number, account_id, description, debit, credit
    ) VALUES (
      v_new_id, v_line.line_number, v_line.account_id,
      v_line.description, v_line.credit, v_line.debit
    );
  END LOOP;
  RETURN pg_catalog.jsonb_build_object('journal_entry_id', v_new_id, 'replayed', false);
EXCEPTION WHEN unique_violation THEN
  SELECT id, creation_request_fingerprint INTO v_existing_id, v_existing_fingerprint
    FROM public.journal_entries
   WHERE created_by = (SELECT auth.uid()) AND creation_request_id = p_request_id;
  IF FOUND AND v_existing_fingerprint = v_fingerprint THEN
    RETURN pg_catalog.jsonb_build_object('journal_entry_id', v_existing_id, 'replayed', true);
  END IF;
  RAISE;
END;
$function$;

-- Latest authoritative definition from 20261226030000_tuition_receipt_evidence_integrity.sql.
CREATE OR REPLACE FUNCTION public.record_tuition_payment(
  p_installment uuid,
  p_amount numeric,
  p_date date,
  p_method text,
  p_reference text,
  p_request_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  i public.tuition_installments%ROWTYPE;
  v_paid numeric;
  v_adjustments numeric;
  v_due numeric;
  v_id uuid;
  v_receipt text;
  v_existing public.tuition_payments%ROWTYPE;
  v_stored_amount numeric;
  v_method_policy_id uuid;
  v_currency_policy_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition', 'record_payments') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;
  IF p_request_id IS NULL OR p_installment IS NULL OR p_amount IS NULL
     OR p_amount::text IN ('NaN','Infinity','-Infinity')
     OR p_amount <= 0 OR p_amount >= 10000000000000000 OR scale(p_amount)>2 OR p_date IS NULL
     OR p_method IS NULL OR (p_reference IS NOT NULL AND length(p_reference) > 120) THEN
    RAISE EXCEPTION 'Invalid payment' USING ERRCODE = '22023';
  END IF;

  -- Serialize identical keys even if a retry supplies a different installment.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(auth.uid()::text || ':' || p_request_id::text, 0));
  SELECT * INTO v_existing FROM public.tuition_payments
  WHERE received_by=auth.uid() AND payment_request_id=p_request_id;
  IF FOUND THEN
    IF v_existing.installment_id IS DISTINCT FROM p_installment
       OR v_existing.amount IS DISTINCT FROM p_amount
       OR v_existing.payment_date IS DISTINCT FROM p_date
       OR v_existing.payment_method IS DISTINCT FROM p_method
       OR v_existing.reference_number IS DISTINCT FROM NULLIF(btrim(p_reference), '') THEN
      RAISE EXCEPTION 'Payment request already used with a different payload' USING ERRCODE='23505';
    END IF;
    RETURN v_existing.id;
  END IF;

  IF p_date>(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date THEN
    RAISE EXCEPTION 'Actual Tuition receipts cannot be dated in the future.' USING ERRCODE='PA003';
  END IF;

  v_method_policy_id := private.tuition_policy_setting_id(p_date);
  IF v_method_policy_id IS NULL
     OR NOT private.tuition_policy_option_allowed(v_method_policy_id, 'payment_methods', p_method) THEN
    RAISE EXCEPTION 'No effective approved Tuition payment-method policy permits this method on the payment date.'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO i FROM public.tuition_installments WHERE id = p_installment FOR UPDATE;
  IF i.id IS NULL THEN
    RAISE EXCEPTION 'Installment not found' USING ERRCODE = 'P0002';
  END IF;

  IF EXISTS(SELECT 1 FROM public.tuition_payments p WHERE p.installment_id=i.id AND private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at)) THEN
    RAISE EXCEPTION 'Review the legacy future-dated receipt before collecting this installment.' USING ERRCODE='PA004';
  END IF;

  SELECT a.currency_policy_setting_id INTO v_currency_policy_id
  FROM public.student_tuition_accounts AS a
  WHERE a.id = i.account_id;

  SELECT private.tuition_calculate_net_paid_for_installment(i.id) INTO v_paid;
  v_adjustments := private.tuition_effective_reductions(i.id,p_date);
  IF i.installment_type='increase' AND i.source_adjustment_id IS NULL THEN
    RAISE EXCEPTION 'Verify the source approval of this historical tuition increase before collecting it.' USING ERRCODE='22023';
  END IF;
  v_due := private.tuition_effective_installment_amount(i.id,p_date) - v_paid - v_adjustments;
  IF v_due <= 0 OR p_amount > v_due THEN
    RAISE EXCEPTION 'Payment exceeds outstanding balance' USING ERRCODE = '22023';
  END IF;

  v_receipt := 'SU-TU-' || to_char(p_date, 'YYYYMMDD') || '-'
    || private.format_financial_reference_sequence(nextval('public.tuition_receipt_number_seq'), 8);
  INSERT INTO public.tuition_payments(
    receipt_number, installment_id, amount, currency, payment_date,
    payment_method, reference_number, received_by,
    currency_policy_setting_id, payment_method_policy_setting_id, payment_request_id
  )
  VALUES (
    v_receipt, i.id, p_amount, i.currency, p_date,
    p_method, NULLIF(btrim(p_reference), ''), auth.uid(),
    v_currency_policy_id, v_method_policy_id, p_request_id
  )
  RETURNING id, amount INTO v_id, v_stored_amount;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_PAYMENT_RECEIVED', 'tuition', 'tuition_payments', v_id,
    'Tuition payment received',
    jsonb_build_object(
      'receipt_number', v_receipt,
      'installment_id', i.id,
      'amount', v_stored_amount::text,
      'payment_request_id', p_request_id,
      'currency', i.currency,
      'currency_policy_setting_id', v_currency_policy_id,
      'payment_date', p_date,
      'method', p_method,
      'payment_method_policy_setting_id', v_method_policy_id
    )
  );
  RETURN v_id;
END;
$function$;
