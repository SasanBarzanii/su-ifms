-- Payroll snapshots carry only run-level accounting totals, not employee data.
CREATE TABLE private.payroll_finance_runs (
  run_id uuid PRIMARY KEY REFERENCES public.payroll_runs(id),
  policy_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id),
  source_currency varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
  ledger_currency varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
  posting_date_rule text NOT NULL CHECK (posting_date_rule IN ('source_date','open_period_date')),
  exchange_rate_id uuid REFERENCES public.exchange_rates(id),
  cash_account_id uuid NOT NULL REFERENCES public.chart_of_accounts(id),
  payable_account_id uuid NOT NULL REFERENCES public.chart_of_accounts(id),
  net_source numeric(20,2) NOT NULL CHECK (net_source >= 0),
  net_ledger numeric(20,2) NOT NULL CHECK (net_ledger >= 0)
);
CREATE TABLE private.payroll_financial_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  run_id uuid NOT NULL REFERENCES private.payroll_finance_runs(run_id),
  kind text NOT NULL CHECK (kind IN ('payroll_accrual','payroll_settlement','payroll_accrual_reversal','payroll_settlement_reversal')),
  event_date date NOT NULL,
  source_amount numeric(20,2) NOT NULL CHECK (source_amount > 0),
  journal_amount numeric(20,2) NOT NULL CHECK (journal_amount > 0),
  lines jsonb NOT NULL CHECK (jsonb_typeof(lines) = 'array' AND jsonb_array_length(lines) >= 2),
  original_event_id uuid UNIQUE REFERENCES private.payroll_financial_events(id),
  voided_at timestamptz,
  voided_by uuid REFERENCES auth.users(id),
  UNIQUE (run_id,kind),
  CHECK ((original_event_id IS NOT NULL) = (kind IN ('payroll_accrual_reversal','payroll_settlement_reversal'))),
  CHECK ((voided_at IS NULL) = (voided_by IS NULL))
);
CREATE TABLE private.payroll_budget_effects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  run_id uuid NOT NULL REFERENCES private.payroll_finance_runs(run_id),
  account_id uuid NOT NULL REFERENCES public.chart_of_accounts(id),
  allocation_id uuid NOT NULL REFERENCES private.budget_allocations(id),
  amount numeric(20,2) NOT NULL CHECK (amount > 0),
  reserve_id uuid UNIQUE REFERENCES private.budget_source_events(id),
  commitment_id uuid UNIQUE REFERENCES private.budget_source_events(id),
  spend_id uuid UNIQUE REFERENCES private.budget_source_events(id),
  release_id uuid UNIQUE REFERENCES private.budget_source_events(id),
  reversal_id uuid UNIQUE REFERENCES private.budget_source_events(id),
  UNIQUE (run_id,account_id)
);
ALTER TABLE private.payroll_finance_runs ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.payroll_finance_runs FORCE ROW LEVEL SECURITY;
ALTER TABLE private.payroll_financial_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.payroll_financial_events FORCE ROW LEVEL SECURITY;
ALTER TABLE private.payroll_budget_effects ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.payroll_budget_effects FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.payroll_finance_runs, private.payroll_financial_events, private.payroll_budget_effects
  FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.validate_payroll_finance_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE config jsonb; mapping jsonb; item record; amount_fields text[];
        base text; expense uuid; liability uuid; cash uuid; payable uuid; rate public.exchange_rates%ROWTYPE;
BEGIN
  IF NEW.value_type IS DISTINCT FROM 'json' OR NEW.value_text IS NULL THEN
    RAISE EXCEPTION 'payroll_finance_mapping_required' USING ERRCODE='23514';
  END IF;
  config := NEW.value_text::jsonb;
  base := config->>'ledger_currency';
  IF NOT EXISTS (SELECT 1 FROM public.currencies WHERE currency_code=base)
      OR EXISTS (SELECT 1 FROM private.financial_journal_currency WHERE currency<>base)
      OR COALESCE(config->>'posting_date_rule','') NOT IN ('source_date','open_period_date')
      OR jsonb_typeof(config->'mappings') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'payroll_finance_mapping_required' USING ERRCODE='23514';
  END IF;
  IF jsonb_array_length(config->'mappings') NOT BETWEEN 1 AND 500 THEN
    RAISE EXCEPTION 'payroll_finance_mapping_required' USING ERRCODE='23514';
  END IF;
  FOR mapping IN SELECT value FROM jsonb_array_elements(config->'mappings') LOOP
    cash := (mapping->>'cash_account_id')::uuid;
    payable := (mapping->>'net_payable_account_id')::uuid;
    IF NOT EXISTS (SELECT 1 FROM public.organizational_units WHERE id=(mapping->>'organizational_unit_id')::uuid)
       OR NOT EXISTS (SELECT 1 FROM public.currencies WHERE currency_code=mapping->>'currency')
       OR COALESCE(mapping->>'budget_control','') NOT IN ('required','disabled')
       OR NOT EXISTS (SELECT 1 FROM public.chart_of_accounts WHERE id=cash AND is_active AND is_postable AND account_type='asset')
       OR NOT EXISTS (SELECT 1 FROM public.chart_of_accounts WHERE id=payable AND is_active AND is_postable AND account_type='liability')
       OR jsonb_typeof(mapping->'components') IS DISTINCT FROM 'object' OR mapping->'components'='{}'::jsonb THEN
      RAISE EXCEPTION 'payroll_finance_mapping_required' USING ERRCODE='23514';
    END IF;
    IF mapping->>'currency' <> base THEN
      SELECT * INTO rate FROM public.exchange_rates WHERE id=(mapping->>'exchange_rate_id')::uuid;
      IF base<>'IQD' OR rate.id IS NULL OR rate.currency_code<>mapping->>'currency'
          OR rate.effective_date>NEW.effective_from OR COALESCE(mapping->>'rounding','') NOT IN ('exact','round_2') THEN
        RAISE EXCEPTION 'payroll_finance_rate_required' USING ERRCODE='23514';
      END IF;
    ELSIF mapping->>'exchange_rate_id' IS NOT NULL OR mapping->>'rounding' IS NOT NULL THEN
      RAISE EXCEPTION 'payroll_finance_rate_required' USING ERRCODE='23514';
    END IF;
    FOR item IN SELECT key,value FROM jsonb_each(mapping->'components') LOOP
      IF jsonb_typeof(item.value) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'payroll_finance_mapping_required' USING ERRCODE='23514';
      END IF;
      expense := (item.value->>'expense_account_id')::uuid;
      liability := (item.value->>'liability_account_id')::uuid;
      amount_fields := CASE item.value->>'kind'
        WHEN 'earning' THEN ARRAY['expense']
        WHEN 'deduction' THEN ARRAY['liability']
        WHEN 'employer_contribution' THEN ARRAY['expense','liability'] END;
      IF length(btrim(item.key)) NOT BETWEEN 1 AND 120 OR amount_fields IS NULL
          OR ('expense'=ANY(amount_fields)) IS DISTINCT FROM (expense IS NOT NULL)
          OR ('liability'=ANY(amount_fields)) IS DISTINCT FROM (liability IS NOT NULL)
          OR (expense IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.chart_of_accounts
             WHERE id=expense AND is_active AND is_postable AND account_type='expense'))
          OR (liability IS NOT NULL AND (liability IN (cash,payable) OR NOT EXISTS (
             SELECT 1 FROM public.chart_of_accounts WHERE id=liability AND is_active AND is_postable
               AND (account_type='liability' OR (item.value->>'kind'='deduction' AND account_type='asset'))))) THEN
        RAISE EXCEPTION 'payroll_finance_mapping_required' USING ERRCODE='23514';
      END IF;
    END LOOP;
  END LOOP;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(config->'mappings') m
          GROUP BY (m->>'organizational_unit_id')::uuid,m->>'currency' HAVING count(*)>1) THEN
    RAISE EXCEPTION 'payroll_finance_mapping_required' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
EXCEPTION WHEN invalid_text_representation THEN
  RAISE EXCEPTION 'payroll_finance_mapping_required' USING ERRCODE='23514';
END;
$$;
CREATE TRIGGER validate_payroll_finance_policy BEFORE INSERT OR UPDATE OF status ON public.institutional_policy_settings
FOR EACH ROW WHEN (NEW.setting_key='payroll.accounting_mappings' AND NEW.status='active')
EXECUTE FUNCTION private.validate_payroll_finance_policy();

CREATE FUNCTION private.payroll_finance_book_amount(p_amount numeric,p_rate numeric,p_rounding text)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE booked numeric := p_amount*p_rate;
BEGIN
  IF p_rounding='round_2' THEN booked:=round(booked,2); END IF;
  IF booked IS NULL OR booked<0 OR booked>=1000000000000000000 OR trunc(booked,2)<>booked
     OR (p_amount>0 AND booked=0) THEN
    RAISE EXCEPTION 'payroll_finance_currency_precision' USING ERRCODE='23514';
  END IF;
  RETURN booked;
END;
$$;

-- Budget actions reuse the site's budget allocation and event ledgers. Only Payroll
-- transition triggers can reach this helper; no standalone spend RPC is exposed.
CREATE FUNCTION private.record_payroll_budget_event(p_effect uuid,p_action text,p_date date)
RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
  actor uuid := auth.uid();
  eff private.payroll_budget_effects%ROWTYPE;
  alloc private.budget_allocations%ROWTYPE;
  policy public.institutional_policy_settings%ROWTYPE;
  f private.payroll_finance_runs%ROWTYPE;
  previous_event private.budget_source_events%ROWTYPE;
  other_event private.budget_source_events%ROWTYPE;
  options jsonb;
  parent uuid;
  output uuid;
  fiscal_month integer;
BEGIN
  IF actor IS NULL OR p_date IS NULL OR p_date>CURRENT_DATE OR p_effect IS NULL OR COALESCE(p_action,'') NOT IN
      ('reserve','commit','spend','release_reservation','release_commitment','reverse_spend') THEN
    RAISE EXCEPTION 'payroll_finance_budget_invalid' USING ERRCODE='22023';
  END IF;
  SELECT * INTO STRICT eff FROM private.payroll_budget_effects WHERE id=p_effect FOR UPDATE;
  SELECT * INTO STRICT f FROM private.payroll_finance_runs WHERE run_id=eff.run_id;
  SELECT * INTO STRICT alloc FROM private.budget_allocations WHERE id=eff.allocation_id FOR UPDATE;
  SELECT * INTO other_event FROM private.budget_source_events
    WHERE source_type='payroll' AND source_id=eff.id AND action=p_action;
  IF FOUND THEN
    IF other_event.event_date<>p_date OR other_event.amount<>eff.amount OR other_event.allocation_id<>alloc.id THEN
       RAISE EXCEPTION 'payroll_finance_budget_conflict' USING ERRCODE='23505';
    END IF;
    RETURN other_event.id;
  END IF;
  IF alloc.closed OR alloc.revision=0 OR alloc.currency<>f.source_currency OR alloc.account_id<>eff.account_id THEN
    RAISE EXCEPTION 'payroll_finance_budget_allocation' USING ERRCODE='23514';
  END IF;
  IF p_action='reserve' THEN
    policy:=private.budget_policy(p_date);
    options:=policy.value_text::jsonb;
    fiscal_month:=(options->>'fiscal_start_month')::integer;
    IF policy.id IS NULL OR NOT COALESCE((options->'currencies') ? alloc.currency,false)
      OR fiscal_month IS NULL OR p_date<make_date(alloc.fiscal_year,fiscal_month,1)
      OR p_date>=make_date(alloc.fiscal_year+1,fiscal_month,1) THEN
      RAISE EXCEPTION 'payroll_finance_budget_policy' USING ERRCODE='23514';
    END IF;
    IF options->>'enforce_spending_limit'='true' AND alloc.allocated-alloc.reserved-alloc.committed-alloc.spent<eff.amount THEN
      RAISE EXCEPTION 'payroll_finance_budget_funds' USING ERRCODE='23514';
    END IF;
  ELSE
    parent:=CASE p_action WHEN 'commit' THEN eff.reserve_id WHEN 'release_reservation' THEN eff.reserve_id
      WHEN 'reverse_spend' THEN eff.spend_id ELSE eff.commitment_id END;
    SELECT * INTO previous_event FROM private.budget_source_events WHERE id=parent;
    IF previous_event.id IS NULL OR previous_event.source_type<>'payroll' OR previous_event.source_id<>eff.id
        OR previous_event.allocation_id<>alloc.id OR previous_event.amount<>eff.amount OR p_date<previous_event.event_date
        OR EXISTS (SELECT 1 FROM private.budget_source_events WHERE parent_event_id=parent) THEN
      RAISE EXCEPTION 'payroll_finance_budget_chain' USING ERRCODE='23514';
    END IF;
    SELECT * INTO STRICT policy FROM public.institutional_policy_settings WHERE id=previous_event.policy_id;
  END IF;
  UPDATE private.budget_allocations SET
    reserved=reserved+CASE p_action WHEN 'reserve' THEN eff.amount WHEN 'commit' THEN -eff.amount
      WHEN 'release_reservation' THEN -eff.amount ELSE 0 END,
    committed=committed+CASE p_action WHEN 'commit' THEN eff.amount WHEN 'spend' THEN -eff.amount
      WHEN 'release_commitment' THEN -eff.amount ELSE 0 END,
    spent=spent+CASE p_action WHEN 'spend' THEN eff.amount WHEN 'reverse_spend' THEN -eff.amount ELSE 0 END
    WHERE id=alloc.id;
  INSERT INTO private.budget_source_events(allocation_id,source_type,source_id,action,amount,event_date,policy_id,parent_event_id,created_by)
    VALUES(alloc.id,'payroll',eff.id,p_action,eff.amount,p_date,policy.id,parent,actor) RETURNING id INTO output;
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
    VALUES(actor,p_action,'budget','budget_source_events',output,'Recorded budget use from a payroll run.',
      jsonb_build_object('source_type','payroll','source_id',eff.id,'run_id',eff.run_id,'allocation_id',alloc.id,
                        'amount',eff.amount::text,'currency',alloc.currency,'policy_id',policy.id));
  RETURN output;
END;
$$;

ALTER TABLE private.budget_source_events DROP CONSTRAINT budget_source_events_action_check;
ALTER TABLE private.budget_source_events ADD CONSTRAINT budget_source_events_action_check CHECK (
  action IN ('reserve','commit','release_reservation','release_commitment','spend','spend_direct','recover_spend','reverse_spend')
);

CREATE FUNCTION private.snapshot_payroll_finances(p_run public.payroll_runs,p_date date)
RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
  policy public.institutional_policy_settings%ROWTYPE;
  budget_policy public.institutional_policy_settings%ROWTYPE;
  config jsonb; opts jsonb; mapping jsonb; category jsonb; buckets jsonb:='{}'::jsonb;
  rate public.exchange_rates%ROWTYPE;
  rate_amount numeric:=1;
  dr uuid; cr uuid;
  alloc uuid; effect uuid; budget_scope text; budget_year integer; fiscal_month integer;
  net numeric; deductions numeric; gross numeric; employer numeric; net_booked numeric;
  earned_inputs numeric:=0; deducted_inputs numeric:=0; employer_inputs numeric:=0;
  booked numeric; debits numeric; credits numeric;
  component record; bucket record;
  lines jsonb:='[]'::jsonb;
BEGIN
  IF p_date IS NULL OR p_date>CURRENT_DATE THEN
    RAISE EXCEPTION 'payroll_finance_posting_date' USING ERRCODE='23514';
  END IF;
  SELECT COALESCE(sum(r.gross_pay),0),COALESCE(sum(r.deductions),0),COALESCE(sum(r.net_pay),0),
         COALESCE(sum(r.employer_contributions),0)
  INTO gross,deductions,net,employer FROM public.payroll_run_results r WHERE r.run_id=p_run.id;
  IF least(gross,deductions,net,employer)<0 OR gross-deductions<>net THEN
    RAISE EXCEPTION 'payroll_finance_snapshot_mismatch' USING ERRCODE='23514';
  END IF;
  IF gross+employer=0 THEN
    IF EXISTS(SELECT 1 FROM public.payroll_run_results r JOIN public.payroll_result_lines l ON l.result_id=r.id
        WHERE r.run_id=p_run.id AND l.amount<>0) THEN
      RAISE EXCEPTION 'payroll_finance_snapshot_mismatch' USING ERRCODE='23514';
    END IF;
    RETURN;
  END IF;
  SELECT * INTO policy FROM public.institutional_policy_settings s
    WHERE s.setting_key='payroll.accounting_mappings' AND s.value_type='json' AND s.approved_at IS NOT NULL
      AND s.status IN ('active','superseded') AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
    ORDER BY s.effective_from DESC,s.version DESC LIMIT 1 FOR SHARE;
  config:=policy.value_text::jsonb;
  SELECT m INTO mapping FROM jsonb_array_elements(config->'mappings') m
    WHERE (m->>'organizational_unit_id')::uuid=p_run.org_unit_id AND m->>'currency'=p_run.currency_code;
  IF mapping IS NULL THEN
    RAISE EXCEPTION 'payroll_finance_mapping_required' USING ERRCODE='23514';
  END IF;
  IF p_run.currency_code<>config->>'ledger_currency' THEN
    SELECT * INTO rate FROM public.exchange_rates WHERE id=(mapping->>'exchange_rate_id')::uuid FOR SHARE;
    IF rate.id IS NULL OR rate.currency_code<>p_run.currency_code OR rate.effective_date>p_date OR rate.rate_to_iqd<=0 THEN
      RAISE EXCEPTION 'payroll_finance_rate_required' USING ERRCODE='23514';
    END IF;
    rate_amount:=rate.rate_to_iqd;
  END IF;
  INSERT INTO private.financial_journal_currency(currency) VALUES(config->>'ledger_currency') ON CONFLICT DO NOTHING;
  IF EXISTS (SELECT 1 FROM private.financial_journal_currency WHERE currency<>config->>'ledger_currency') THEN
    RAISE EXCEPTION 'payroll_finance_ledger_currency' USING ERRCODE='23514';
  END IF;
  IF EXISTS(SELECT 1 FROM public.payroll_run_results r JOIN public.payroll_result_lines l ON l.result_id=r.id
    WHERE r.run_id=p_run.id AND (l.amount<0 OR l.amount<>trunc(l.amount,2))) THEN
    RAISE EXCEPTION 'payroll_finance_currency_precision' USING ERRCODE='23514';
  END IF;
  FOR component IN SELECT l.component_code,l.component_kind,sum(l.amount) AS amount
    FROM public.payroll_run_results r JOIN public.payroll_result_lines l ON l.result_id=r.id
    WHERE r.run_id=p_run.id AND l.amount>0 GROUP BY l.component_code,l.component_kind ORDER BY l.component_code,l.component_kind
  LOOP
    category:=(mapping->'components')->component.component_code;
    IF category IS NULL OR category->>'kind' IS DISTINCT FROM component.component_kind THEN
      RAISE EXCEPTION 'payroll_finance_component_mapping' USING ERRCODE='23514';
    END IF;
    dr:=(category->>'expense_account_id')::uuid;
    cr:=(category->>'liability_account_id')::uuid;
    booked:=private.payroll_finance_book_amount(component.amount,rate_amount,mapping->>'rounding');
    IF component.component_kind='earning' THEN earned_inputs:=earned_inputs+component.amount;
    ELSIF component.component_kind='deduction' THEN deducted_inputs:=deducted_inputs+component.amount;
    ELSIF component.component_kind='employer_contribution' THEN employer_inputs:=employer_inputs+component.amount;
    ELSE RAISE EXCEPTION 'payroll_finance_component_mapping' USING ERRCODE='23514';
    END IF;
    IF dr IS NOT NULL THEN
      lines:=lines||jsonb_build_array(jsonb_build_object('account_id',dr,'debit',booked,'credit',0));
      buckets:=jsonb_set(buckets,ARRAY[dr::text],to_jsonb(COALESCE((buckets->>dr::text)::numeric,0)+component.amount));
    END IF;
    IF cr IS NOT NULL THEN
      lines:=lines||jsonb_build_array(jsonb_build_object('account_id',cr,'debit',0,'credit',booked));
    END IF;
  END LOOP;
  IF (gross,deductions,employer) IS DISTINCT FROM (earned_inputs,deducted_inputs,employer_inputs) THEN
    RAISE EXCEPTION 'payroll_finance_snapshot_mismatch' USING ERRCODE='23514';
  END IF;
  net_booked:=private.payroll_finance_book_amount(net,rate_amount,mapping->>'rounding');
  IF net_booked>0 THEN
    lines:=lines||jsonb_build_array(jsonb_build_object('account_id',(mapping->>'net_payable_account_id')::uuid,'debit',0,'credit',net_booked));
  END IF;
  SELECT jsonb_agg(jsonb_build_object('account_id',account,'debit',debit,'credit',credit) ORDER BY account,credit),
    sum(debit),sum(credit) INTO lines,debits,credits FROM (
      SELECT (x->>'account_id')::uuid AS account,sum((x->>'debit')::numeric) AS debit,sum((x->>'credit')::numeric) AS credit
      FROM jsonb_array_elements(lines) x GROUP BY (x->>'account_id')::uuid,((x->>'debit')::numeric>0)
    ) aggregated;
  IF debits IS DISTINCT FROM credits OR debits IS NULL OR debits<=0 OR debits>=1000000000000000000
      OR gross+employer>=1000000000000000000 THEN
    RAISE EXCEPTION 'payroll_finance_unbalanced_conversion' USING ERRCODE='23514';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(lines) x WHERE NOT EXISTS (
    SELECT 1 FROM public.chart_of_accounts a WHERE a.id=(x->>'account_id')::uuid AND a.is_postable AND a.is_active)) THEN
    RAISE EXCEPTION 'payroll_finance_account_unavailable' USING ERRCODE='23514';
  END IF;

  INSERT INTO private.payroll_finance_runs(run_id,policy_id,source_currency,ledger_currency,posting_date_rule,
    exchange_rate_id,cash_account_id,payable_account_id,net_source,net_ledger)
  VALUES(p_run.id,policy.id,p_run.currency_code,config->>'ledger_currency',config->>'posting_date_rule',rate.id,
    (mapping->>'cash_account_id')::uuid,(mapping->>'net_payable_account_id')::uuid,net,net_booked);
  INSERT INTO private.payroll_financial_events(run_id,kind,event_date,source_amount,journal_amount,lines)
    VALUES(p_run.id,'payroll_accrual',p_date,gross+employer,debits,lines);
  IF mapping->>'budget_control'='disabled' THEN RETURN; END IF;
  IF mapping->>'budget_control' IS DISTINCT FROM 'required' THEN
    RAISE EXCEPTION 'payroll_finance_budget_policy' USING ERRCODE='23514';
  END IF;

  budget_policy:=private.budget_policy(p_date);
  opts:=budget_policy.value_text::jsonb;
  fiscal_month:=(opts->>'fiscal_start_month')::integer;
  budget_scope:=opts->>'allocation_scope';
  IF budget_policy.id IS NULL OR COALESCE(budget_scope,'') NOT IN ('account','account_unit') OR fiscal_month IS NULL
    OR NOT COALESCE((opts->'currencies') ? p_run.currency_code,false) THEN
    RAISE EXCEPTION 'payroll_finance_budget_policy' USING ERRCODE='23514';
  END IF;
  budget_year:=extract(year FROM p_date)::int-CASE WHEN extract(month FROM p_date)<fiscal_month THEN 1 ELSE 0 END;
  FOR bucket IN SELECT key,value FROM jsonb_each_text(buckets) ORDER BY key LOOP
    SELECT b.id INTO alloc FROM private.budget_allocations b WHERE b.fiscal_year=budget_year
      AND b.account_id=bucket.key::uuid AND b.currency=p_run.currency_code
      AND b.unit_id IS NOT DISTINCT FROM (CASE WHEN budget_scope='account_unit' THEN p_run.org_unit_id ELSE NULL END);
    IF alloc IS NULL THEN RAISE EXCEPTION 'payroll_finance_budget_allocation' USING ERRCODE='23514'; END IF;
    INSERT INTO private.payroll_budget_effects(run_id,account_id,allocation_id,amount)
      VALUES(p_run.id,bucket.key::uuid,alloc,bucket.value::numeric) RETURNING id INTO effect;
    UPDATE private.payroll_budget_effects SET reserve_id=private.record_payroll_budget_event(effect,'reserve',p_date) WHERE id=effect;
  END LOOP;
END;
$$;

CREATE FUNCTION private.payroll_finance_posted(p_event uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT EXISTS(SELECT 1 FROM private.payroll_financial_events e
   JOIN private.financial_journal_links l ON l.kind=e.kind AND l.event_id=e.id
   JOIN public.journal_entries j ON j.id=l.journal_id AND j.status='posted'
   WHERE e.id=p_event AND e.voided_at IS NULL
     AND l.expected_lines=e.lines AND l.journal_amount=e.journal_amount
     AND (SELECT count(*) FROM public.journal_entry_lines x WHERE x.journal_entry_id=j.id)=jsonb_array_length(e.lines)
     AND NOT EXISTS (SELECT 1 FROM jsonb_array_elements(e.lines) WITH ORDINALITY a(item,pos)
       WHERE NOT EXISTS (SELECT 1 FROM public.journal_entry_lines x WHERE x.journal_entry_id=j.id AND x.line_number=a.pos
         AND x.account_id=(a.item->>'account_id')::uuid AND x.debit=(a.item->>'debit')::numeric
         AND x.credit=(a.item->>'credit')::numeric))
 )
$$;

CREATE FUNCTION private.payroll_finance_transition()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
  f private.payroll_finance_runs%ROWTYPE;
  eff private.payroll_budget_effects%ROWTYPE;
  src private.payroll_financial_events%ROWTYPE;
  posting_date date;
  source_link uuid;
  opposite_lines jsonb;
  action text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
  IF NEW.status='finalized' AND OLD.status='approved' THEN
    IF NEW.replaces_run_id IS NOT NULL AND EXISTS (
      SELECT 1 FROM private.payroll_financial_events prior
      WHERE prior.run_id=NEW.replaces_run_id AND prior.original_event_id IS NOT NULL
        AND NOT private.payroll_finance_posted(prior.id)
    ) THEN
      RAISE EXCEPTION 'payroll_finance_posted_required' USING ERRCODE='23514';
    END IF;
    PERFORM private.snapshot_payroll_finances(NEW,NEW.finalized_at::date);
    RETURN NEW;
  END IF;
  IF NEW.status NOT IN ('payment_authorized','settled','reconciled','payment_cancelled','reversed') THEN RETURN NEW; END IF;
  SELECT * INTO f FROM private.payroll_finance_runs WHERE run_id=NEW.id;
  IF NOT FOUND THEN
    IF EXISTS(SELECT 1 FROM public.payroll_run_results WHERE run_id=NEW.id AND gross_pay+employer_contributions>0) THEN
      RAISE EXCEPTION 'payroll_finance_snapshot_missing' USING ERRCODE='23514';
    END IF;
    RETURN NEW;
  END IF;
  IF NEW.status='payment_authorized' THEN
    FOR eff IN SELECT * FROM private.payroll_budget_effects WHERE run_id=NEW.id ORDER BY account_id LOOP
      UPDATE private.payroll_budget_effects SET commitment_id=private.record_payroll_budget_event(eff.id,'commit',CURRENT_DATE)
        WHERE id=eff.id;
    END LOOP;
  ELSIF NEW.status='settled' THEN
    posting_date:=NEW.settled_at::date;
    IF posting_date IS NULL OR posting_date<NEW.finalized_at::date OR posting_date>CURRENT_DATE THEN
      RAISE EXCEPTION 'payroll_finance_posting_date' USING ERRCODE='23514';
    END IF;
    FOR eff IN SELECT * FROM private.payroll_budget_effects WHERE run_id=NEW.id ORDER BY account_id LOOP
      UPDATE private.payroll_budget_effects SET spend_id=private.record_payroll_budget_event(eff.id,'spend',posting_date)
        WHERE id=eff.id;
    END LOOP;
    IF f.net_ledger>0 THEN
      INSERT INTO private.payroll_financial_events(run_id,kind,event_date,source_amount,journal_amount,lines)
        VALUES(NEW.id,'payroll_settlement',posting_date,f.net_source,f.net_ledger,
          jsonb_build_array(jsonb_build_object('account_id',f.payable_account_id,'debit',f.net_ledger,'credit',0),
                            jsonb_build_object('account_id',f.cash_account_id,'debit',0,'credit',f.net_ledger)));
    END IF;
  ELSIF NEW.status='reconciled' THEN
    IF EXISTS (SELECT 1 FROM private.payroll_financial_events e WHERE e.run_id=NEW.id AND e.voided_at IS NULL
         AND NOT private.payroll_finance_posted(e.id))
       OR EXISTS (SELECT 1 FROM private.payroll_budget_effects e WHERE e.run_id=NEW.id AND e.spend_id IS NULL) THEN
      RAISE EXCEPTION 'payroll_finance_posted_required' USING ERRCODE='23514';
    END IF;
  ELSE
    posting_date:=CASE WHEN NEW.status='payment_cancelled' THEN NEW.cancelled_at::date ELSE NEW.reversed_at::date END;
    IF posting_date IS NULL OR posting_date>CURRENT_DATE OR posting_date<NEW.finalized_at::date THEN
      RAISE EXCEPTION 'payroll_finance_posting_date' USING ERRCODE='23514';
    END IF;
    FOR src IN SELECT * FROM private.payroll_financial_events
       WHERE run_id=NEW.id AND original_event_id IS NULL ORDER BY kind,id FOR UPDATE
    LOOP
      SELECT l.journal_id INTO source_link FROM private.financial_journal_links l WHERE l.kind=src.kind AND l.event_id=src.id;
      IF source_link IS NULL AND NEW.status='payment_cancelled' THEN
        UPDATE private.payroll_financial_events SET voided_at=NEW.cancelled_at,voided_by=auth.uid() WHERE id=src.id;
      ELSE
        IF NOT private.payroll_finance_posted(src.id) THEN
          RAISE EXCEPTION 'payroll_finance_posted_required' USING ERRCODE='23514';
        END IF;
        SELECT jsonb_agg(jsonb_build_object('account_id',x.item->'account_id','debit',x.item->'credit',
                         'credit',x.item->'debit') ORDER BY x.n) INTO opposite_lines
        FROM jsonb_array_elements(src.lines) WITH ORDINALITY x(item,n);
        INSERT INTO private.payroll_financial_events(run_id,kind,event_date,source_amount,journal_amount,lines,original_event_id)
          VALUES(NEW.id,src.kind||'_reversal',posting_date,src.source_amount,src.journal_amount,opposite_lines,src.id);
      END IF;
    END LOOP;
    FOR eff IN SELECT * FROM private.payroll_budget_effects WHERE run_id=NEW.id ORDER BY account_id LOOP
      IF NEW.status='payment_cancelled' THEN
        action:=CASE WHEN eff.commitment_id IS NULL THEN 'release_reservation' ELSE 'release_commitment' END;
        UPDATE private.payroll_budget_effects SET release_id=private.record_payroll_budget_event(eff.id,action,posting_date)
          WHERE id=eff.id;
      ELSE
        UPDATE private.payroll_budget_effects SET reversal_id=private.record_payroll_budget_event(eff.id,'reverse_spend',posting_date)
          WHERE id=eff.id;
      END IF;
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER payroll_finance_transition AFTER UPDATE OF status ON public.payroll_runs
FOR EACH ROW EXECUTE FUNCTION private.payroll_finance_transition();

CREATE FUNCTION private.generate_payroll_source_journal(p_event_id uuid,p_journal_date date)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
  actor uuid:=auth.uid();
  src private.payroll_financial_events%ROWTYPE;
  f private.payroll_finance_runs%ROWTYPE;
  old_journal record;
  original_id uuid; original_journal_id uuid; original_date date;
  period_id uuid;
  entry_date date;
  journal_id uuid;
  dr uuid; cr uuid;
  reference text;
BEGIN
  IF actor IS NULL OR NOT COALESCE(public.has_permission('accounting','view'),false)
     OR NOT COALESCE(public.has_permission('accounting','create'),false) THEN
    RAISE EXCEPTION 'payroll_finance_forbidden' USING ERRCODE='42501';
  END IF;
  SELECT e.* INTO src FROM private.payroll_financial_events e JOIN public.payroll_runs r ON r.id=e.run_id
    WHERE e.id=p_event_id AND private.payroll_permitted(r.org_unit_id,'view') FOR UPDATE OF e;
  IF NOT FOUND THEN RAISE EXCEPTION 'payroll_finance_missing' USING ERRCODE='P0002'; END IF;
  IF src.voided_at IS NOT NULL THEN
    RAISE EXCEPTION 'payroll_finance_cancelled' USING ERRCODE='23514';
  END IF;
  SELECT js.id,js.entry_date INTO old_journal FROM private.financial_journal_links l
    JOIN public.journal_entries js ON js.id=l.journal_id WHERE l.kind=src.kind AND l.event_id=src.id;
  IF FOUND THEN
    IF p_journal_date IS NOT NULL AND p_journal_date<>old_journal.entry_date THEN
      RAISE EXCEPTION 'payroll_finance_journal_conflict' USING ERRCODE='23505';
    END IF;
    RETURN old_journal.id;
  END IF;

  SELECT * INTO STRICT f FROM private.payroll_finance_runs WHERE run_id=src.run_id;
  IF src.kind<>'payroll_accrual' THEN
    SELECT oe.id,js.id,js.entry_date INTO original_id,original_journal_id,original_date
    FROM private.payroll_financial_events oe JOIN private.financial_journal_links l ON l.kind=oe.kind AND l.event_id=oe.id
    JOIN public.journal_entries js ON js.id=l.journal_id
    WHERE oe.run_id=src.run_id AND ((src.kind='payroll_settlement' AND oe.kind='payroll_accrual') OR oe.id=src.original_event_id);
    IF NOT FOUND OR NOT private.payroll_finance_posted(original_id) THEN
      RAISE EXCEPTION 'payroll_finance_posted_required' USING ERRCODE='23514';
    END IF;
  END IF;
  entry_date:=COALESCE(p_journal_date,src.event_date);
  IF entry_date<src.event_date OR entry_date>CURRENT_DATE
    OR (f.posting_date_rule='source_date' AND entry_date<>src.event_date)
    OR (src.kind<>'payroll_accrual' AND entry_date<original_date) THEN
    RAISE EXCEPTION 'payroll_finance_posting_date' USING ERRCODE='23514';
  END IF;
  SELECT CASE WHEN count(*)=1 THEN (array_agg(id))[1] END INTO period_id
    FROM public.accounting_periods WHERE entry_date BETWEEN start_date AND end_date AND status='open';
  IF period_id IS NULL THEN RAISE EXCEPTION 'payroll_finance_open_period' USING ERRCODE='23514'; END IF;
  PERFORM 1 FROM public.accounting_periods WHERE id=period_id AND status='open' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'payroll_finance_open_period' USING ERRCODE='23514'; END IF;

  PERFORM a.id FROM public.chart_of_accounts a WHERE a.id IN
    (SELECT (value->>'account_id')::uuid FROM jsonb_array_elements(src.lines)) ORDER BY a.id FOR SHARE;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(src.lines) x WHERE NOT EXISTS (
      SELECT 1 FROM public.chart_of_accounts a WHERE a.id=(x->>'account_id')::uuid AND a.is_active AND a.is_postable)) THEN
    RAISE EXCEPTION 'payroll_finance_account_unavailable' USING ERRCODE='23514';
  END IF;
  INSERT INTO private.financial_journal_currency(currency) VALUES(f.ledger_currency) ON CONFLICT DO NOTHING;
  IF EXISTS (SELECT 1 FROM private.financial_journal_currency WHERE currency<>f.ledger_currency) THEN
    RAISE EXCEPTION 'payroll_finance_ledger_currency' USING ERRCODE='23514';
  END IF;
  SELECT (value->>'account_id')::uuid INTO dr FROM jsonb_array_elements(src.lines) WHERE (value->>'debit')::numeric>0 LIMIT 1;
  SELECT (value->>'account_id')::uuid INTO cr FROM jsonb_array_elements(src.lines) WHERE (value->>'credit')::numeric>0 LIMIT 1;
  reference:='Payroll '||src.kind||' '||src.run_id::text;
  SELECT (public.create_journal_entry(entry_date,reference,reference,period_id,src.lines,src.id)->>'journal_entry_id')::uuid INTO journal_id;
  INSERT INTO private.financial_journal_links(kind,event_id,event_date,source_currency,source_amount,journal_currency,
      journal_amount,mapping_id,debit_account_id,credit_account_id,exchange_rate_id,journal_id,receipt_journal_id,created_by,expected_lines)
  VALUES(src.kind,src.id,src.event_date,f.source_currency,src.source_amount,f.ledger_currency,src.journal_amount,
    f.policy_id,dr,cr,f.exchange_rate_id,journal_id,original_journal_id,actor,src.lines);
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
    VALUES(actor,'generate_source_journal','accounting','journal_entries',journal_id,'Generated a Payroll source journal draft.',
      jsonb_build_object('source_event_type',src.kind,'source_event_id',src.id,'run_id',src.run_id,'mapping_id',f.policy_id,
        'exchange_rate_id',f.exchange_rate_id));
  RETURN journal_id;
END;
$$;

-- Linked journal lines are protected by the existing financial_journal_links
-- trigger. Preserve source date, reference and the Payroll reversal workflow too.
CREATE FUNCTION private.guard_payroll_source_journal()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
  IF TG_OP='INSERT' AND NEW.reversal_of_id IS NOT NULL AND EXISTS(
    SELECT 1 FROM private.financial_journal_links WHERE journal_id=NEW.reversal_of_id
      AND kind IN ('payroll_accrual','payroll_settlement','payroll_accrual_reversal','payroll_settlement_reversal')) THEN
    RAISE EXCEPTION 'payroll_finance_use_source_reversal' USING ERRCODE='23514';
  ELSIF TG_OP='UPDATE' AND (NEW.entry_date,NEW.accounting_period_id,NEW.reference_number)
      IS DISTINCT FROM (OLD.entry_date,OLD.accounting_period_id,OLD.reference_number)
    AND EXISTS (SELECT 1 FROM private.financial_journal_links WHERE journal_id=OLD.id
      AND kind IN ('payroll_accrual','payroll_settlement','payroll_accrual_reversal','payroll_settlement_reversal')) THEN
    RAISE EXCEPTION 'payroll_finance_source_immutable' USING ERRCODE='23514';
  END IF;
  RETURN NEW;
END;
$$;
CREATE TRIGGER guard_payroll_source_journal
BEFORE INSERT OR UPDATE ON public.journal_entries FOR EACH ROW EXECUTE FUNCTION private.guard_payroll_source_journal();

CREATE FUNCTION private.payroll_finance_workspace(p_run_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE
  unit uuid;
  finance_policy uuid;
  accounting_view boolean:=COALESCE(public.has_permission('accounting','view'),false);
  budget_view boolean:=COALESCE(public.has_permission('budget','view'),false);
  events jsonb:='[]'::jsonb;
  budget jsonb:='[]'::jsonb;
BEGIN
  IF auth.uid() IS NULL OR (NOT accounting_view AND NOT budget_view) THEN
    RAISE EXCEPTION 'payroll_finance_forbidden' USING ERRCODE='42501';
  END IF;
  SELECT r.org_unit_id,f.policy_id INTO unit,finance_policy FROM public.payroll_runs r
    LEFT JOIN private.payroll_finance_runs f ON f.run_id=r.id
    WHERE r.id=p_run_id AND private.payroll_permitted(r.org_unit_id,'view');
  IF NOT FOUND THEN RAISE EXCEPTION 'payroll_finance_missing' USING ERRCODE='P0002'; END IF;
  IF accounting_view THEN
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'id',e.id,'kind',e.kind,'event_date',e.event_date,'currency',f.source_currency,'amount',e.source_amount::text,
      'journal_id',j.id,'journal_status',j.status,'status',CASE WHEN e.voided_at IS NOT NULL THEN 'cancelled'
        WHEN j.id IS NULL THEN 'unlinked'
        WHEN j.status='posted' AND NOT private.payroll_finance_posted(e.id) THEN 'mismatch'
        WHEN reverse_event.id IS NOT NULL AND private.payroll_finance_posted(reverse_event.id) THEN 'reversed'
        ELSE j.status END) ORDER BY e.event_date,e.kind),'[]'::jsonb) INTO events
    FROM private.payroll_financial_events e JOIN private.payroll_finance_runs f ON f.run_id=e.run_id
    LEFT JOIN private.financial_journal_links l ON l.kind=e.kind AND l.event_id=e.id
    LEFT JOIN public.journal_entries j ON j.id=l.journal_id
    LEFT JOIN private.payroll_financial_events reverse_event ON reverse_event.original_event_id=e.id
    WHERE e.run_id=p_run_id;
  END IF;
  IF budget_view THEN
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'id',e.id,'account_id',e.account_id,'allocation_id',e.allocation_id,'amount',e.amount::text,
      'currency',f.source_currency,'reserve_id',e.reserve_id,'commitment_id',e.commitment_id,'spend_id',e.spend_id,
      'release_id',e.release_id,'reversal_id',e.reversal_id) ORDER BY e.account_id),'[]'::jsonb) INTO budget
    FROM private.payroll_budget_effects e JOIN private.payroll_finance_runs f ON f.run_id=e.run_id WHERE e.run_id=p_run_id;
  END IF;
  RETURN jsonb_build_object('policy_id',finance_policy,'events',events,'budget',budget,
    'can_generate',accounting_view AND COALESCE(public.has_permission('accounting','create'),false));
END;
$$;

CREATE FUNCTION public.generate_payroll_source_journal(p_event_id uuid,p_journal_date date DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.generate_payroll_source_journal(p_event_id,p_journal_date)
$$;
CREATE FUNCTION public.payroll_finance_workspace(p_run_id uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT private.payroll_finance_workspace(p_run_id)
$$;

REVOKE ALL ON FUNCTION private.validate_payroll_finance_policy(),
  private.payroll_finance_book_amount(numeric,numeric,text),private.record_payroll_budget_event(uuid,text,date),
  private.snapshot_payroll_finances(public.payroll_runs,date),private.payroll_finance_posted(uuid),
  private.payroll_finance_transition(),private.guard_payroll_source_journal()
  FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.generate_payroll_source_journal(uuid,date),public.generate_payroll_source_journal(uuid,date),
   private.payroll_finance_workspace(uuid),public.payroll_finance_workspace(uuid)
  FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.generate_payroll_source_journal(uuid,date),public.generate_payroll_source_journal(uuid,date),
   private.payroll_finance_workspace(uuid),public.payroll_finance_workspace(uuid) TO authenticated;
