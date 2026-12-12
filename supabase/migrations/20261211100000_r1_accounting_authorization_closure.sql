-- R1: narrow client ACLs to the operations exposed by the authenticated app.
-- This is additive; historical migrations remain unchanged.

-- Authorization data is read-only to clients. RLS remains an additional filter.
REVOKE ALL PRIVILEGES ON TABLE public.permissions, public.roles,
  public.role_permissions, public.user_roles, public.profiles
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.permissions, public.roles,
  public.role_permissions, public.user_roles, public.profiles TO authenticated;
GRANT INSERT (user_id, full_name, preferred_language)
  ON TABLE public.profiles TO authenticated;
GRANT UPDATE (full_name, preferred_language)
  ON TABLE public.profiles TO authenticated;

-- COA business fields remain usable through the permission-checked API, while
-- identity and timestamp columns stay database-owned. FK restrictions remain
-- the final guard against deleting accounts with financial history.
REVOKE ALL PRIVILEGES ON TABLE public.chart_of_accounts FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.chart_of_accounts TO authenticated;
GRANT INSERT (account_code, account_name, account_name_ku, account_name_ar,
  account_type, normal_balance, parent_id, description, is_postable, is_active)
  ON TABLE public.chart_of_accounts TO authenticated;
GRANT UPDATE (account_code, account_name, account_name_ku, account_name_ar,
  account_type, normal_balance, parent_id, description, is_postable, is_active)
  ON TABLE public.chart_of_accounts TO authenticated;
GRANT DELETE ON TABLE public.chart_of_accounts TO authenticated;

-- Journal header writes use the validating RPC and status-only workflow routes.
ALTER TABLE public.journal_entries
  ADD COLUMN creation_request_id uuid NULL,
  ADD COLUMN creation_request_fingerprint bytea NULL,
  ADD CONSTRAINT journal_creation_request_pair_check CHECK (
    (creation_request_id IS NULL) = (creation_request_fingerprint IS NULL)
  );
CREATE UNIQUE INDEX journal_entries_creator_request_key
  ON public.journal_entries (created_by, creation_request_id)
  WHERE creation_request_id IS NOT NULL;

REVOKE ALL PRIVILEGES ON TABLE public.journal_entries FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.journal_entries TO authenticated;
GRANT UPDATE (status) ON TABLE public.journal_entries TO authenticated;
REVOKE UPDATE, USAGE, SELECT ON SEQUENCE public.journal_entry_number_seq
  FROM PUBLIC, anon, authenticated;

-- The SECURITY DEFINER routine is narrowly granted and derives identity and
-- permission from the request JWT. Its body uses schema-qualified objects and
-- an empty search_path, as defined in the baseline migration.
DROP FUNCTION public.create_journal_entry(date, text, text, uuid, jsonb);
CREATE FUNCTION public.create_journal_entry(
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
    || lpad(nextval('public.journal_entry_number_seq')::text, 6, '0');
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
ALTER FUNCTION public.create_journal_entry(date, text, text, uuid, jsonb, uuid) OWNER TO postgres;
ALTER FUNCTION public.create_journal_entry(date, text, text, uuid, jsonb, uuid) SECURITY DEFINER;
ALTER FUNCTION public.create_journal_entry(date, text, text, uuid, jsonb, uuid) SET search_path TO '';
REVOKE ALL ON FUNCTION public.create_journal_entry(date, text, text, uuid, jsonb, uuid)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.create_journal_entry(date, text, text, uuid, jsonb, uuid)
  TO authenticated;

-- Preserve the original RPC contract for trusted internal callers while the
-- application API uses the idempotent six-argument contract.
CREATE FUNCTION public.create_journal_entry(
  p_entry_date date,
  p_description text,
  p_reference_number text,
  p_accounting_period_id uuid,
  p_lines jsonb
)
RETURNS uuid
LANGUAGE sql
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT (public.create_journal_entry(
    p_entry_date, p_description, p_reference_number,
    p_accounting_period_id, p_lines, pg_catalog.gen_random_uuid()
  )->>'journal_entry_id')::uuid
$function$;
ALTER FUNCTION public.create_journal_entry(date, text, text, uuid, jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_journal_entry(date, text, text, uuid, jsonb)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.create_journal_entry(date, text, text, uuid, jsonb)
  TO authenticated;

-- Align RLS with the API transitions: create submits a draft, approve posts a
-- submitted entry. Table column grants prevent changing header data via PATCH.
DROP POLICY IF EXISTS journal_insert_permission ON public.journal_entries;
DROP POLICY IF EXISTS journal_update_permission ON public.journal_entries;
CREATE POLICY journal_update_permission ON public.journal_entries
  AS PERMISSIVE FOR UPDATE TO authenticated
  USING (
    (status = 'draft' AND has_permission('accounting', 'create'))
    OR (status = 'submitted' AND has_permission('accounting', 'approve'))
  )
  WITH CHECK (
    (status = 'submitted' AND has_permission('accounting', 'create'))
    OR (status = 'posted' AND has_permission('accounting', 'approve'))
  );

-- Journal-line insertion is only available within the atomic, validating RPC.
REVOKE INSERT ON TABLE public.journal_entry_lines FROM PUBLIC, anon, authenticated;
GRANT SELECT, UPDATE, DELETE ON TABLE public.journal_entry_lines TO authenticated;
REVOKE UPDATE ON TABLE public.journal_entry_lines FROM authenticated;
GRANT UPDATE (account_id, description, debit, credit)
  ON TABLE public.journal_entry_lines TO authenticated;

-- Remove direct period administration and restrict state changes to the
-- existing close/lock route. New period metadata is supplied through business
-- columns only; creator and closure metadata are trigger-owned.
REVOKE ALL PRIVILEGES ON TABLE public.accounting_periods FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.accounting_periods TO authenticated;
GRANT INSERT (period_name, financial_year, period_type, start_date, end_date)
  ON TABLE public.accounting_periods TO authenticated;
GRANT UPDATE (status) ON TABLE public.accounting_periods TO authenticated;

CREATE OR REPLACE FUNCTION public.enforce_new_accounting_period()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.status <> 'open' THEN
    RAISE EXCEPTION 'New accounting periods must start in open status.';
  END IF;
  IF NEW.closed_by IS NOT NULL OR NEW.closed_at IS NOT NULL THEN
    RAISE EXCEPTION 'New accounting periods cannot have closure metadata.';
  END IF;
  IF NEW.created_by IS NOT NULL AND NEW.created_by IS DISTINCT FROM (SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Period creator must match the authenticated user.';
  END IF;
  NEW.created_by := (SELECT auth.uid());
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.enforce_new_accounting_period() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.enforce_new_journal_entry()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.status <> 'draft' THEN
    RAISE EXCEPTION 'New journal entries must start in draft status.';
  END IF;
  IF NEW.approved_by IS NOT NULL OR NEW.posted_at IS NOT NULL THEN
    RAISE EXCEPTION 'New journal entries cannot have approval or posting metadata.';
  END IF;
  IF NEW.created_by IS NOT NULL AND NEW.created_by IS DISTINCT FROM (SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Journal creator must match the authenticated user.';
  END IF;
  NEW.created_by := (SELECT auth.uid());
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.enforce_new_journal_entry() OWNER TO postgres;

-- Revalidate persisted line accounts at the transition boundary. The row locks
-- serialize posting against account lifecycle changes during this transaction.
CREATE OR REPLACE FUNCTION public.enforce_journal_transition_accounts()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_line record;
  v_active boolean;
  v_postable boolean;
BEGIN
  IF NEW.status NOT IN ('submitted', 'posted') OR NEW.status = OLD.status THEN
    RETURN NEW;
  END IF;

  FOR v_line IN
    SELECT account_id
    FROM public.journal_entry_lines
    WHERE journal_entry_id = NEW.id
    ORDER BY line_number
  LOOP
    SELECT is_active, is_postable
    INTO v_active, v_postable
    FROM public.chart_of_accounts
    WHERE id = v_line.account_id
    FOR SHARE;

    IF NOT FOUND OR v_active IS DISTINCT FROM true OR v_postable IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'Journal entries may only transition with active, postable accounts.';
    END IF;
  END LOOP;
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.enforce_journal_transition_accounts() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.enforce_journal_transition_accounts() FROM PUBLIC, anon, authenticated, service_role;
DROP TRIGGER IF EXISTS enforce_journal_transition_accounts ON public.journal_entries;
CREATE TRIGGER enforce_journal_transition_accounts
  BEFORE UPDATE OF status ON public.journal_entries
  FOR EACH ROW EXECUTE FUNCTION public.enforce_journal_transition_accounts();

-- The lifecycle trigger locks the period row while validating a transition.
-- SECURITY DEFINER is needed because an authenticated actor with create/approve
-- is not thereby granted the separate close_period UPDATE policy. All table and
-- function references in the routine are schema-qualified.
ALTER FUNCTION public.enforce_journal_entry_balance() OWNER TO postgres;
ALTER FUNCTION public.enforce_journal_entry_balance() SECURITY DEFINER;
ALTER FUNCTION public.enforce_journal_entry_balance() SET search_path TO '';

-- Trigger-only routines must not be callable as PostgREST RPCs by clients.
REVOKE ALL ON FUNCTION public.enforce_accounting_period_lifecycle() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.enforce_new_accounting_period() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.enforce_new_journal_entry() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.enforce_journal_entry_balance() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.enforce_journal_lines_draft_only() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.record_accounting_audit() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.update_accounting_period_timestamp() FROM PUBLIC, anon, authenticated, service_role;
