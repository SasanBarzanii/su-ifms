-- R1 forward-only correction: serialize identical reversal requests by the
-- original journal row lock, then re-read the idempotency key after waiting.
-- Existing rows and permissions are unchanged.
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
    || pg_catalog.lpad(pg_catalog.nextval('public.journal_entry_number_seq')::text, 6, '0');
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

ALTER FUNCTION public.create_journal_reversal(uuid, date, uuid, text, uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_journal_reversal(uuid, date, uuid, text, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.create_journal_reversal(uuid, date, uuid, text, uuid)
  TO authenticated;
