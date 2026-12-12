-- Phase 6: full posted-journal correction and serialized period transitions.
-- Policy status: project-owner-directed provisional engineering baseline;
-- this migration does not represent University-approved accounting policy.

ALTER TABLE public.accounting_periods
  ADD COLUMN status_changed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  ADD COLUMN status_changed_at timestamptz,
  ADD COLUMN status_reason text;

-- Financial periods are calendar-date ranges. Prevent overlap regardless of
-- status because there is no approved archival/superseded status model.
ALTER TABLE public.accounting_periods
  ADD CONSTRAINT accounting_periods_no_overlap
  EXCLUDE USING gist (daterange(start_date, end_date, '[]') WITH &&);

ALTER TABLE public.journal_entries
  ADD COLUMN reversal_of_id uuid NULL REFERENCES public.journal_entries(id) ON DELETE RESTRICT,
  ADD COLUMN reversal_reason text NULL,
  ADD CONSTRAINT journal_reversal_reason_pair CHECK (
    (reversal_of_id IS NULL AND reversal_reason IS NULL)
    OR (reversal_of_id IS NOT NULL AND length(btrim(reversal_reason)) > 0)
  ),
  ADD CONSTRAINT journal_one_full_reversal UNIQUE (reversal_of_id);

INSERT INTO public.permissions (module, action, description)
VALUES
  ('accounting', 'reverse', 'Create a full corrective journal linked to a posted original.'),
  ('accounting', 'reopen_period', 'Reopen a closed or locked accounting period with a recorded reason.')
ON CONFLICT (module, action) DO NOTHING;

REVOKE UPDATE ON TABLE public.accounting_periods FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.transition_accounting_period(
  p_period_id uuid,
  p_target_status text,
  p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_period public.accounting_periods%ROWTYPE;
  v_can_close boolean;
  v_can_reopen boolean;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.';
  END IF;
  v_can_close := public.has_permission('accounting', 'close_period');
  v_can_reopen := public.has_permission('accounting', 'reopen_period');
  SELECT * INTO v_period FROM public.accounting_periods
   WHERE id = p_period_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Accounting period not found.'; END IF;

  IF p_target_status = 'closed' AND v_period.status = 'open' THEN
    IF NOT v_can_close THEN RAISE EXCEPTION 'Permission denied.'; END IF;
    IF EXISTS (SELECT 1 FROM public.journal_entries
      WHERE accounting_period_id = p_period_id AND status IN ('draft', 'submitted')) THEN
      RAISE EXCEPTION 'Pending journals prevent period closure.';
    END IF;
  ELSIF p_target_status = 'locked' AND v_period.status = 'closed' THEN
    IF NOT v_can_close THEN RAISE EXCEPTION 'Permission denied.'; END IF;
  ELSIF p_target_status = 'open' AND v_period.status IN ('closed', 'locked') THEN
    IF NOT v_can_reopen THEN RAISE EXCEPTION 'Permission denied.'; END IF;
    IF p_reason IS NULL OR btrim(p_reason) = '' THEN
      RAISE EXCEPTION 'A reason is required to reopen an accounting period.';
    END IF;
    IF length(btrim(p_reason)) > 2000 THEN
      RAISE EXCEPTION 'The period transition reason is too long.';
    END IF;
  ELSE
    RAISE EXCEPTION 'The requested accounting period transition is not allowed.';
  END IF;

  UPDATE public.accounting_periods
     SET status = p_target_status,
         status_changed_by = (SELECT auth.uid()),
         status_changed_at = pg_catalog.clock_timestamp(),
         status_reason = NULLIF(btrim(p_reason), ''),
         closed_by = CASE WHEN p_target_status = 'closed' THEN (SELECT auth.uid())
                          WHEN p_target_status = 'open' THEN NULL ELSE closed_by END,
         closed_at = CASE WHEN p_target_status = 'closed' THEN pg_catalog.clock_timestamp()
                          WHEN p_target_status = 'open' THEN NULL ELSE closed_at END
   WHERE id = p_period_id;
  RETURN pg_catalog.jsonb_build_object('period_id', p_period_id, 'status', p_target_status);
END;
$function$;
ALTER FUNCTION public.transition_accounting_period(uuid, text, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.transition_accounting_period(uuid, text, text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.transition_accounting_period(uuid, text, text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.enforce_accounting_period_lifecycle()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.period_name IS DISTINCT FROM OLD.period_name
     OR NEW.financial_year IS DISTINCT FROM OLD.financial_year
     OR NEW.period_type IS DISTINCT FROM OLD.period_type
     OR NEW.start_date IS DISTINCT FROM OLD.start_date
     OR NEW.end_date IS DISTINCT FROM OLD.end_date
     OR NEW.created_by IS DISTINCT FROM OLD.created_by
     OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN
    RAISE EXCEPTION 'Period identity and dates cannot be changed through a status transition.';
  END IF;
  IF NEW.status = OLD.status THEN
    IF NEW.closed_by IS DISTINCT FROM OLD.closed_by OR NEW.closed_at IS DISTINCT FROM OLD.closed_at
       OR NEW.status_changed_by IS DISTINCT FROM OLD.status_changed_by
       OR NEW.status_changed_at IS DISTINCT FROM OLD.status_changed_at
       OR NEW.status_reason IS DISTINCT FROM OLD.status_reason THEN
      RAISE EXCEPTION 'Period transition metadata is database-managed.';
    END IF;
    RETURN NEW;
  END IF;
  IF OLD.status = 'open' AND NEW.status = 'closed' THEN
    IF NOT public.has_permission('accounting', 'close_period') OR
       EXISTS (SELECT 1 FROM public.journal_entries
         WHERE accounting_period_id = OLD.id AND status IN ('draft','submitted')) THEN
      RAISE EXCEPTION 'Period cannot be closed with current authority or pending journals.';
    END IF;
    IF NEW.status_changed_by IS DISTINCT FROM (SELECT auth.uid()) OR NEW.status_changed_at IS NULL THEN
      RAISE EXCEPTION 'Period transition actor and time are required.';
    END IF;
    RETURN NEW;
  ELSIF OLD.status = 'closed' AND NEW.status = 'locked' THEN
    IF NOT public.has_permission('accounting', 'close_period') OR
       NEW.status_changed_by IS DISTINCT FROM (SELECT auth.uid()) OR NEW.status_changed_at IS NULL THEN
      RAISE EXCEPTION 'Period cannot be locked with current authority.';
    END IF;
    RETURN NEW;
  ELSIF OLD.status IN ('closed','locked') AND NEW.status = 'open' THEN
    IF NOT public.has_permission('accounting', 'reopen_period') OR
       NEW.status_changed_by IS DISTINCT FROM (SELECT auth.uid()) OR NEW.status_changed_at IS NULL OR
       NEW.status_reason IS NULL OR btrim(NEW.status_reason) = '' OR
       NEW.closed_by IS NOT NULL OR NEW.closed_at IS NOT NULL THEN
      RAISE EXCEPTION 'Reopening requires permission, actor, timestamp and reason.';
    END IF;
    RETURN NEW;
  END IF;
  RAISE EXCEPTION 'Invalid accounting period transition: % to %.', OLD.status, NEW.status;
END;
$function$;
ALTER FUNCTION public.enforce_accounting_period_lifecycle() OWNER TO postgres;
ALTER FUNCTION public.enforce_accounting_period_lifecycle() SECURITY DEFINER;
ALTER FUNCTION public.enforce_accounting_period_lifecycle() SET search_path TO '';
REVOKE ALL ON FUNCTION public.enforce_accounting_period_lifecycle() FROM PUBLIC, anon, authenticated, service_role;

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
  IF NOT FOUND OR v_original.status <> 'posted' OR v_original.reversal_of_id IS NOT NULL THEN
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

CREATE OR REPLACE FUNCTION public.enforce_journal_entry_balance()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_debit numeric; v_credit numeric; v_period_status text;
        v_period_start date; v_period_end date;
BEGIN
  IF NEW.status = 'reversed' THEN RAISE EXCEPTION 'Use the authorized full-reversal workflow.'; END IF;
  IF TG_OP = 'UPDATE' AND OLD.status IN ('posted','reversed') THEN
    RAISE EXCEPTION 'Posted or reversed journals cannot be modified.';
  END IF;
  IF TG_OP = 'UPDATE' AND (NEW.reversal_of_id IS DISTINCT FROM OLD.reversal_of_id
      OR NEW.reversal_reason IS DISTINCT FROM OLD.reversal_reason) THEN
    RAISE EXCEPTION 'Correction linkage and reason are immutable.';
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'draft' AND NEW.status = 'draft' THEN
    IF NEW.id IS DISTINCT FROM OLD.id OR NEW.created_by IS DISTINCT FROM OLD.created_by
       OR NEW.created_at IS DISTINCT FROM OLD.created_at OR NEW.approved_by IS DISTINCT FROM OLD.approved_by
       OR NEW.posted_at IS DISTINCT FROM OLD.posted_at THEN
      RAISE EXCEPTION 'Protected journal entry fields cannot be changed.';
    END IF;
    NEW.updated_at := pg_catalog.now();
    RETURN NEW;
  END IF;
  IF TG_OP = 'UPDATE' AND OLD.status = 'draft' AND NEW.status = 'submitted' THEN
    IF NEW.id IS DISTINCT FROM OLD.id OR NEW.entry_number IS DISTINCT FROM OLD.entry_number
       OR NEW.entry_date IS DISTINCT FROM OLD.entry_date OR NEW.description IS DISTINCT FROM OLD.description
       OR NEW.reference_number IS DISTINCT FROM OLD.reference_number OR NEW.created_by IS DISTINCT FROM OLD.created_by
       OR NEW.accounting_period_id IS DISTINCT FROM OLD.accounting_period_id
       OR NEW.created_at IS DISTINCT FROM OLD.created_at OR NEW.reversal_of_id IS DISTINCT FROM OLD.reversal_of_id
       OR NEW.reversal_reason IS DISTINCT FROM OLD.reversal_reason
       OR NEW.approved_by IS NOT NULL OR NEW.posted_at IS NOT NULL THEN
      RAISE EXCEPTION 'Journal details and protected metadata cannot change during submission.';
    END IF;
    IF NOT public.has_permission('accounting', 'create') THEN RAISE EXCEPTION 'Permission denied.'; END IF;
  ELSIF TG_OP = 'UPDATE' AND OLD.status = 'submitted' AND NEW.status = 'posted' THEN
    IF NOT public.has_permission('accounting', 'approve') THEN RAISE EXCEPTION 'Permission denied.'; END IF;
    IF NEW.id IS DISTINCT FROM OLD.id OR NEW.entry_number IS DISTINCT FROM OLD.entry_number
       OR NEW.entry_date IS DISTINCT FROM OLD.entry_date OR NEW.description IS DISTINCT FROM OLD.description
       OR NEW.reference_number IS DISTINCT FROM OLD.reference_number OR NEW.created_by IS DISTINCT FROM OLD.created_by
       OR NEW.accounting_period_id IS DISTINCT FROM OLD.accounting_period_id
       OR NEW.created_at IS DISTINCT FROM OLD.created_at OR NEW.reversal_of_id IS DISTINCT FROM OLD.reversal_of_id
       OR NEW.reversal_reason IS DISTINCT FROM OLD.reversal_reason THEN
      RAISE EXCEPTION 'Submitted journal details cannot change during posting.';
    END IF;
    IF NEW.reversal_of_id IS NOT NULL AND NEW.created_by = (SELECT auth.uid()) THEN
      RAISE EXCEPTION 'The creator of a correction cannot approve and post it.';
    END IF;
    NEW.approved_by := (SELECT auth.uid());
    NEW.posted_at := pg_catalog.now();
  ELSE
    RAISE EXCEPTION 'Invalid journal status transition: % to %.', OLD.status, NEW.status;
  END IF;
  IF NEW.status IN ('submitted','posted') THEN
    SELECT status, start_date, end_date INTO v_period_status, v_period_start, v_period_end
      FROM public.accounting_periods WHERE id = NEW.accounting_period_id FOR UPDATE;
    IF NOT FOUND OR v_period_status <> 'open' OR NEW.entry_date < v_period_start OR NEW.entry_date > v_period_end THEN
      RAISE EXCEPTION 'Journal transition requires an open period containing the entry date.';
    END IF;
    SELECT COALESCE(sum(debit),0), COALESCE(sum(credit),0) INTO v_debit, v_credit
      FROM public.journal_entry_lines WHERE journal_entry_id = NEW.id;
    IF v_debit <= 0 OR v_debit <> v_credit THEN RAISE EXCEPTION 'Journal entry must be balanced.'; END IF;
  END IF;
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.enforce_journal_entry_balance() OWNER TO postgres;
ALTER FUNCTION public.enforce_journal_entry_balance() SECURITY DEFINER;
ALTER FUNCTION public.enforce_journal_entry_balance() SET search_path TO '';
REVOKE ALL ON FUNCTION public.enforce_journal_entry_balance() FROM PUBLIC, anon, authenticated, service_role;
