-- Source adapters expose only established financial events and the facts needed for accounting.
CREATE VIEW private.tuition_journal_events AS
SELECT 'tuition_receipt'::text AS kind, p.id AS event_id, p.payment_date AS event_date,
       p.currency::text AS currency, p.amount, p.payment_method::text AS dimension,
       p.receipt_number::text AS reference, NULL::uuid AS receipt_id
FROM public.tuition_payments p
UNION ALL
SELECT CASE e.event_type WHEN 'refund' THEN 'tuition_refund' ELSE 'tuition_reversal' END,
       e.id, CASE WHEN e.predates_settlement_workflow
         OR private.tuition_payment_correction_effective_stage(e.policy_setting_id, e.event_type) = 'approval'
       THEN e.event_date ELSE s.event_at::date END,
       e.currency, e.amount, COALESCE(e.refund_method, p.payment_method),
       p.receipt_number, p.id
FROM public.tuition_payment_correction_events e
JOIN public.tuition_payments p ON p.id = e.payment_id
LEFT JOIN public.tuition_payment_correction_settlement_events s
  ON s.correction_event_id = e.id AND s.action = 'settlement_confirmed'
WHERE e.event_type IN ('refund', 'payment_reversal')
  AND (e.predates_settlement_workflow OR s.id IS NOT NULL
       OR private.tuition_payment_correction_effective_stage(e.policy_setting_id, e.event_type) = 'approval');

CREATE VIEW private.grant_journal_events AS SELECT * FROM private.tuition_journal_events WHERE false;
CREATE VIEW private.expense_journal_events AS SELECT * FROM private.tuition_journal_events WHERE false;
CREATE VIEW private.asset_journal_events AS SELECT * FROM private.tuition_journal_events WHERE false;
CREATE VIEW private.financial_journal_events AS
  SELECT * FROM private.tuition_journal_events
  UNION ALL SELECT * FROM private.grant_journal_events
  UNION ALL SELECT * FROM private.expense_journal_events
  UNION ALL SELECT * FROM private.asset_journal_events;
REVOKE ALL ON private.tuition_journal_events, private.grant_journal_events, private.expense_journal_events,
  private.asset_journal_events, private.financial_journal_events FROM PUBLIC, anon, authenticated, service_role;

CREATE TABLE private.financial_journal_currency (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton),
  currency varchar(3) NOT NULL REFERENCES public.currencies(currency_code)
);

CREATE TABLE private.financial_journal_links (
  kind text NOT NULL,
  event_id uuid NOT NULL,
  event_date date NOT NULL,
  source_currency varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
  source_amount numeric NOT NULL CHECK (source_amount > 0),
  journal_currency varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
  journal_amount numeric(20,2) NOT NULL CHECK (journal_amount > 0),
  mapping_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id),
  debit_account_id uuid NOT NULL REFERENCES public.chart_of_accounts(id),
  credit_account_id uuid NOT NULL REFERENCES public.chart_of_accounts(id),
  exchange_rate_id uuid REFERENCES public.exchange_rates(id),
  journal_id uuid NOT NULL UNIQUE REFERENCES public.journal_entries(id),
  receipt_journal_id uuid REFERENCES public.journal_entries(id),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (kind, event_id),
  CHECK (debit_account_id <> credit_account_id)
);
CREATE INDEX financial_journal_links_receipt_idx ON private.financial_journal_links (receipt_journal_id)
WHERE receipt_journal_id IS NOT NULL;
ALTER TABLE private.financial_journal_currency ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.financial_journal_currency FORCE ROW LEVEL SECURITY;
ALTER TABLE private.financial_journal_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.financial_journal_links FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.financial_journal_currency, private.financial_journal_links FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.financial_journal_policy_key(p_kind text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT CASE
    WHEN p_kind IN ('tuition_receipt', 'tuition_refund', 'tuition_reversal') THEN 'tuition.accounting_mappings'
    WHEN p_kind IN ('expense_recognition', 'expense_payment') THEN 'expenses.accounting_mappings'
    WHEN p_kind = 'grant_disbursement' THEN 'student_grants.accounting_mappings'
    WHEN p_kind IN ('asset_acquisition', 'asset_depreciation', 'asset_disposal') THEN 'assets.accounting_mappings'
  END
$$;

CREATE FUNCTION private.validate_financial_journal_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  config jsonb;
  mapping jsonb;
  base text;
  exchange public.exchange_rates%ROWTYPE;
BEGIN
  IF NEW.setting_key NOT IN ('tuition.accounting_mappings', 'expenses.accounting_mappings',
                             'student_grants.accounting_mappings', 'assets.accounting_mappings')
     OR NEW.status <> 'active' OR (TG_OP = 'UPDATE' AND OLD.status = 'active') THEN
    RETURN NEW;
  END IF;
  IF NEW.value_type <> 'json' THEN
    RAISE EXCEPTION 'Accounting mappings must be JSON.' USING ERRCODE = '23514';
  END IF;
  config := NEW.value_text::jsonb;
  base := config->>'ledger_currency';
  IF NOT EXISTS (SELECT 1 FROM public.currencies c WHERE c.currency_code = base)
     OR EXISTS (SELECT 1 FROM private.financial_journal_currency c WHERE c.currency <> base)
     OR jsonb_typeof(config->'mappings') IS DISTINCT FROM 'array'
     OR COALESCE(config->>'posting_date_rule','') NOT IN ('source_date', 'open_period_date') THEN
    RAISE EXCEPTION 'Configure the ledger currency, posting date rule and account mappings.' USING ERRCODE = '23514';
  END IF;
  IF jsonb_array_length(config->'mappings') NOT BETWEEN 1 AND 200 THEN
    RAISE EXCEPTION 'Configure between one and 200 account mappings.' USING ERRCODE = '23514';
  END IF;

  FOR mapping IN SELECT value FROM jsonb_array_elements(config->'mappings') LOOP
    IF private.financial_journal_policy_key(mapping->>'event') IS DISTINCT FROM NEW.setting_key
       OR NOT EXISTS (SELECT 1 FROM public.currencies c WHERE c.currency_code = mapping->>'currency')
       OR (mapping ? 'dimension' AND (jsonb_typeof(mapping->'dimension') <> 'string'
            OR length(btrim(mapping->>'dimension')) NOT BETWEEN 1 AND 120))
       OR (mapping->>'debit_account_id') IS NULL OR (mapping->>'credit_account_id') IS NULL
       OR (mapping->>'debit_account_id')::uuid = (mapping->>'credit_account_id')::uuid THEN
      RAISE EXCEPTION 'Each mapping requires a recognized event, currency and distinct accounts.' USING ERRCODE = '23514';
    END IF;
    PERFORM 1 FROM public.chart_of_accounts WHERE is_active AND is_postable
      AND id IN ((mapping->>'debit_account_id')::uuid, (mapping->>'credit_account_id')::uuid)
      ORDER BY id FOR SHARE;
    IF (SELECT count(*) FROM public.chart_of_accounts WHERE is_active AND is_postable
          AND id IN ((mapping->>'debit_account_id')::uuid, (mapping->>'credit_account_id')::uuid)) <> 2 THEN
      RAISE EXCEPTION 'Accounting mappings require active, postable accounts.' USING ERRCODE = '23514';
    END IF;
    IF mapping->>'currency' <> base THEN
      SELECT * INTO exchange FROM public.exchange_rates WHERE id = (mapping->>'exchange_rate_id')::uuid;
      IF base <> 'IQD' OR exchange.id IS NULL OR exchange.currency_code <> mapping->>'currency'
         OR exchange.effective_date > NEW.effective_from
         OR COALESCE(mapping->>'rounding','') NOT IN ('exact', 'round_2') THEN
        RAISE EXCEPTION 'Foreign currency mappings require an approved rate and rounding rule.' USING ERRCODE = '23514';
      END IF;
    ELSIF mapping->>'exchange_rate_id' IS NOT NULL OR mapping->>'rounding' IS NOT NULL THEN
      RAISE EXCEPTION 'Do not configure conversion for the ledger currency.' USING ERRCODE = '23514';
    END IF;
  END LOOP;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(config->'mappings') m
    GROUP BY m->>'event', m->>'currency', m->>'dimension' HAVING count(*) > 1) THEN
    RAISE EXCEPTION 'Event, currency and dimension mappings must be unique.' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER validate_financial_journal_policy
BEFORE INSERT OR UPDATE ON public.institutional_policy_settings
FOR EACH ROW EXECUTE FUNCTION private.validate_financial_journal_policy();

CREATE FUNCTION private.financial_journal_can_view(p_kind text)
RETURNS boolean LANGUAGE sql STABLE SET search_path = '' AS $$
  SELECT CASE private.financial_journal_policy_key(p_kind)
    WHEN 'tuition.accounting_mappings' THEN public.has_permission('tuition','view')
      AND public.has_permission('student_finance','view')
      AND (p_kind = 'tuition_receipt' OR public.has_permission('tuition','approve_payment_corrections'))
    WHEN 'expenses.accounting_mappings' THEN public.has_permission('expenses','view')
    WHEN 'student_grants.accounting_mappings' THEN public.has_permission('student_grants','view')
      AND public.has_permission('student_finance','view')
    WHEN 'assets.accounting_mappings' THEN public.has_permission('assets','view')
    ELSE false END
$$;

CREATE FUNCTION private.generate_source_journal(p_kind text, p_event_id uuid, p_journal_date date)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  existing uuid;
  source_event record;
  policy public.institutional_policy_settings%ROWTYPE;
  configuration jsonb;
  mapping jsonb;
  ledger_currency text;
  debit_account uuid;
  credit_account uuid;
  exchange public.exchange_rates%ROWTYPE;
  booked numeric;
  journal_date date;
  period_id uuid;
  journal_id uuid;
  original_id uuid;
BEGIN
  IF actor IS NULL OR NOT public.has_permission('accounting','view')
     OR NOT public.has_permission('accounting','create') OR NOT private.financial_journal_can_view(p_kind) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'source_forbidden';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_kind || ':' || p_event_id::text, 0));
  SELECT l.journal_id INTO existing FROM private.financial_journal_links l
  WHERE l.kind = p_kind AND l.event_id = p_event_id;
  IF FOUND THEN RETURN existing; END IF;

  SELECT * INTO source_event FROM private.financial_journal_events e WHERE e.kind = p_kind AND e.event_id = p_event_id;
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'source_missing'; END IF;

  IF source_event.receipt_id IS NOT NULL THEN
    SELECT j.id INTO original_id FROM private.financial_journal_links l
    JOIN public.journal_entries j ON j.id = l.journal_id
    WHERE l.kind = 'tuition_receipt' AND l.event_id = source_event.receipt_id AND j.status = 'posted'
    FOR UPDATE OF j;
    IF original_id IS NULL OR EXISTS (SELECT 1 FROM public.journal_entries WHERE reversal_of_id = original_id) THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_original_required';
    END IF;
  END IF;

  SELECT * INTO policy FROM public.institutional_policy_settings s
  WHERE s.setting_key = private.financial_journal_policy_key(p_kind)
    AND s.status IN ('active', 'superseded') AND s.approved_at IS NOT NULL
    AND source_event.event_date BETWEEN s.effective_from AND COALESCE(s.effective_to, 'infinity'::date)
  ORDER BY s.effective_from DESC, s.version DESC LIMIT 1 FOR SHARE;
  IF NOT FOUND OR policy.value_type <> 'json' THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_mapping_required';
  END IF;
  configuration := policy.value_text::jsonb;
  ledger_currency := configuration->>'ledger_currency';
  IF jsonb_typeof(configuration->'mappings') IS DISTINCT FROM 'array' OR ledger_currency IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_mapping_required';
  END IF;
  SELECT m INTO mapping FROM jsonb_array_elements(configuration->'mappings') m
  WHERE m->>'event' = p_kind AND m->>'currency' = source_event.currency
    AND (NOT m ? 'dimension' OR m->>'dimension' = source_event.dimension)
  ORDER BY (m ? 'dimension') DESC LIMIT 1;
  debit_account := (mapping->>'debit_account_id')::uuid;
  credit_account := (mapping->>'credit_account_id')::uuid;
  IF debit_account IS NULL OR credit_account IS NULL OR debit_account = credit_account THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_mapping_required';
  END IF;


  journal_date := COALESCE(p_journal_date, source_event.event_date);
  IF journal_date < source_event.event_date OR journal_date > CURRENT_DATE
     OR (CASE configuration->>'posting_date_rule'
          WHEN 'source_date' THEN journal_date <> source_event.event_date
          WHEN 'open_period_date' THEN false ELSE true END) THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_posting_date';
  END IF;
  SELECT CASE WHEN count(*) = 1 THEN (array_agg(id))[1] END INTO period_id
  FROM public.accounting_periods WHERE journal_date BETWEEN start_date AND end_date AND status = 'open';
  IF period_id IS NULL THEN RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_open_period'; END IF;
  PERFORM 1 FROM public.accounting_periods WHERE id = period_id AND status = 'open' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_open_period'; END IF;

  PERFORM 1 FROM public.chart_of_accounts WHERE id IN (debit_account, credit_account)
    AND is_active AND is_postable ORDER BY id FOR SHARE;
  IF (SELECT count(*) FROM public.chart_of_accounts WHERE id IN (debit_account, credit_account)
      AND is_active AND is_postable) <> 2 THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_account_unavailable';
  END IF;

  booked := source_event.amount;
  IF ledger_currency <> source_event.currency THEN
    SELECT * INTO exchange FROM public.exchange_rates WHERE id = (mapping->>'exchange_rate_id')::uuid;
    IF ledger_currency <> 'IQD' OR exchange.id IS NULL OR exchange.currency_code <> source_event.currency
       OR exchange.effective_date > source_event.event_date OR COALESCE(mapping->>'rounding','') NOT IN ('exact', 'round_2') THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_rate_required';
    END IF;
    booked := booked * exchange.rate_to_iqd;
    IF mapping->>'rounding' = 'round_2' THEN booked := round(booked, 2); END IF;
  END IF;
  IF booked <= 0 OR booked >= 1000000000000000000 OR trunc(booked, 2) <> booked THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_amount_precision';
  END IF;
  INSERT INTO private.financial_journal_currency (currency) VALUES (ledger_currency) ON CONFLICT DO NOTHING;
  IF EXISTS (SELECT 1 FROM private.financial_journal_currency WHERE currency <> ledger_currency) THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_ledger_currency';
  END IF;

  SELECT (public.create_journal_entry(journal_date, source_event.reference, source_event.reference, period_id,
      jsonb_build_array(jsonb_build_object('account_id', debit_account, 'debit', booked),
                       jsonb_build_object('account_id', credit_account, 'credit', booked)), gen_random_uuid())
    ->>'journal_entry_id')::uuid INTO journal_id;
  INSERT INTO private.financial_journal_links
    (kind, event_id, event_date, source_currency, source_amount, journal_currency, journal_amount,
     mapping_id, debit_account_id, credit_account_id, exchange_rate_id, journal_id, receipt_journal_id, created_by)
  VALUES (p_kind, p_event_id, source_event.event_date, source_event.currency, source_event.amount, ledger_currency, booked,
     policy.id, debit_account, credit_account, exchange.id, journal_id, original_id, actor);
  INSERT INTO public.audit_logs (user_id, action, module, table_name, record_id, description, new_values)
  VALUES (actor, 'generate_source_journal', 'accounting', 'journal_entries', journal_id, 'Generated journal draft from financial source event.',
    jsonb_build_object('source_event_type', p_kind, 'source_event_id', p_event_id, 'mapping_id', policy.id, 'exchange_rate_id', exchange.id));
  RETURN journal_id;
END;
$$;

CREATE FUNCTION private.guard_source_journal()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF TG_TABLE_NAME = 'journal_entries' THEN
    IF NEW.reversal_of_id IS NOT NULL AND EXISTS (
        SELECT 1 FROM private.financial_journal_links WHERE receipt_journal_id = NEW.reversal_of_id) THEN
      RAISE EXCEPTION 'A journal with linked source corrections cannot be reversed in full.' USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
  END IF;
  IF EXISTS (SELECT 1 FROM private.financial_journal_links
       WHERE journal_id IN (CASE WHEN TG_OP <> 'INSERT' THEN OLD.journal_entry_id END,
                            CASE WHEN TG_OP <> 'DELETE' THEN NEW.journal_entry_id END)) THEN
    RAISE EXCEPTION 'Source journal lines are fixed by the approved accounting mapping.' USING ERRCODE = '23514';
  END IF;
  IF TG_OP = 'DELETE' THEN RETURN OLD; END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER guard_source_journal_reversal BEFORE INSERT ON public.journal_entries
FOR EACH ROW EXECUTE FUNCTION private.guard_source_journal();
CREATE TRIGGER guard_source_journal_lines BEFORE INSERT OR UPDATE OR DELETE ON public.journal_entry_lines
FOR EACH ROW EXECUTE FUNCTION private.guard_source_journal();

CREATE FUNCTION private.reconcile_source_journals(p_kind text, p_start date, p_end date, p_offset integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('accounting','view')
     OR NOT private.financial_journal_can_view(p_kind) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'source_forbidden';
  END IF;
  IF p_start IS NULL OR p_end IS NULL OR p_end NOT BETWEEN p_start AND p_start + 366
     OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 100000 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'source_date_range';
  END IF;
  RETURN (
    WITH events AS (
      SELECT * FROM private.financial_journal_events e
      WHERE e.kind = p_kind AND e.event_date BETWEEN p_start AND p_end
      ORDER BY e.event_date DESC, e.event_id LIMIT 51 OFFSET p_offset
    )
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'event_id', e.event_id, 'event_date', e.event_date, 'reference', e.reference,
      'source_amount', e.amount::text, 'source_currency', e.currency,
      'journal_amount', l.journal_amount::text, 'journal_currency', l.journal_currency,
      'journal_id', j.id, 'journal_number', j.entry_number, 'journal_date', j.entry_date,
      'reversal_id', r.id, 'reversal_status', r.status,
      'mapping_version', policy.version,
      'status', CASE WHEN j.id IS NULL THEN 'unlinked'
        WHEN e.amount <> l.source_amount OR e.currency <> l.source_currency OR e.event_date <> l.event_date
          OR totals.line_count <> 2 OR totals.debit IS DISTINCT FROM l.journal_amount
          OR totals.credit IS DISTINCT FROM l.journal_amount THEN 'mismatch'
        WHEN r.status = 'posted' THEN 'reversed' ELSE j.status END
    ) ORDER BY e.event_date DESC, e.event_id), '[]'::jsonb)
    FROM events e
    LEFT JOIN private.financial_journal_links l ON l.kind = e.kind AND l.event_id = e.event_id
    LEFT JOIN public.journal_entries j ON j.id = l.journal_id
    LEFT JOIN public.journal_entries r ON r.reversal_of_id = j.id
    LEFT JOIN public.institutional_policy_settings policy ON policy.id = l.mapping_id
    LEFT JOIN LATERAL (
      SELECT count(*) AS line_count, sum(line.debit) FILTER (WHERE account_id = l.debit_account_id) AS debit,
        sum(line.credit) FILTER (WHERE account_id = l.credit_account_id) AS credit
      FROM public.journal_entry_lines line WHERE line.journal_entry_id = j.id
    ) totals ON true
  );
END;
$$;

CREATE FUNCTION public.generate_source_journal(p_kind text, p_event_id uuid, p_journal_date date DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path = '' AS $$
  SELECT private.generate_source_journal(p_kind, p_event_id, p_journal_date)
$$;
CREATE FUNCTION public.reconcile_source_journals(p_kind text, p_start date, p_end date, p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path = '' AS $$
  SELECT private.reconcile_source_journals(p_kind, p_start, p_end, p_offset)
$$;

REVOKE ALL ON FUNCTION private.financial_journal_policy_key(text), private.financial_journal_can_view(text),
  private.validate_financial_journal_policy(), private.guard_source_journal()
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.generate_source_journal(text, uuid, date), private.generate_source_journal(text, uuid, date),
  public.reconcile_source_journals(text, date, date, integer), private.reconcile_source_journals(text, date, date, integer)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.generate_source_journal(text, uuid, date), private.generate_source_journal(text, uuid, date),
  public.reconcile_source_journals(text, date, date, integer), private.reconcile_source_journals(text, date, date, integer)
  TO authenticated;
