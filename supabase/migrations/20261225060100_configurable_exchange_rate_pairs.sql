-- Legacy rate_to_iqd rows keep their exact meaning, value and IDs. New directed pairs
-- require two configured currencies and an explicit audited rate; never infer inverses.
ALTER TABLE public.exchange_rates
 DROP CONSTRAINT exchange_rates_non_base_currency_check,
 ALTER COLUMN rate_to_iqd DROP NOT NULL,
 ADD COLUMN target_currency_code varchar(3) NOT NULL DEFAULT 'IQD' REFERENCES public.currencies(currency_code),
 ADD COLUMN conversion_rate numeric(24,12),
 ADD CONSTRAINT exchange_rate_distinct_currencies CHECK(currency_code<>target_currency_code),
 ADD CONSTRAINT exchange_rate_value_basis CHECK(
   (target_currency_code='IQD' AND rate_to_iqd IS NOT NULL AND conversion_rate IS NULL)
   OR (target_currency_code<>'IQD' AND rate_to_iqd IS NULL
      AND conversion_rate IS NOT NULL AND conversion_rate>0 AND conversion_rate<>'NaN'::numeric)
 );
GRANT INSERT(target_currency_code,conversion_rate) ON public.exchange_rates TO authenticated;
CREATE INDEX exchange_rates_directed_pair_idx
 ON public.exchange_rates(currency_code,target_currency_code,effective_date DESC);

-- Update current definitions, retaining previous policy resolution, accounting controls and
-- snapshot handling. Each expected source fragment is guarded against upstream drift.
DO $pair_redefinitions$
DECLARE edit record; before_text text; after_text text;
BEGIN
 FOR edit IN SELECT * FROM (VALUES
   ('private.validate_financial_journal_policy()',
    $a$base <> 'IQD' OR exchange.id IS NULL OR exchange.currency_code <> mapping->>'currency'$a$,
    $b$exchange.id IS NULL OR exchange.currency_code <> mapping->>'currency' OR exchange.target_currency_code <> base$b$),
   ('private.generate_source_journal(text,uuid,date)',
    $a$ledger_currency <> 'IQD' OR exchange.id IS NULL OR exchange.currency_code <> source_event.currency$a$,
    $b$exchange.id IS NULL OR exchange.currency_code <> source_event.currency OR exchange.target_currency_code <> ledger_currency$b$),
   ('private.generate_source_journal(text,uuid,date)',
    $a$booked := booked * exchange.rate_to_iqd;$a$,
    $b$booked := booked * COALESCE(exchange.conversion_rate,exchange.rate_to_iqd);$b$),
   ('private.build_asset_journal(text,uuid,date,jsonb,text)',
    $a$conversion.currency_code<>asset.currency_code OR p_ledger_currency<>'IQD'$a$,
    $b$conversion.currency_code<>asset.currency_code OR conversion.target_currency_code<>p_ledger_currency$b$),
   ('private.build_asset_journal(text,uuid,date,jsonb,text)',
    $a$proceeds:=proceeds*conversion.rate_to_iqd;$a$,
    $b$proceeds:=proceeds*COALESCE(conversion.conversion_rate,conversion.rate_to_iqd);$b$),
   ('private.validate_payroll_finance_policy()',
    $a$base<>'IQD' OR rate.id IS NULL OR rate.currency_code<>mapping->>'currency'$a$,
    $b$rate.id IS NULL OR rate.currency_code<>mapping->>'currency' OR rate.target_currency_code<>base$b$),
   ('private.snapshot_payroll_finances(public.payroll_runs,date)',
    $a$rate.currency_code<>p_run.currency_code OR rate.effective_date>p_date OR rate.rate_to_iqd<=0$a$,
    $b$rate.currency_code<>p_run.currency_code OR rate.target_currency_code<>config->>'ledger_currency'
     OR rate.effective_date>p_date OR COALESCE(rate.conversion_rate,rate.rate_to_iqd)<=0$b$),
   ('private.snapshot_payroll_finances(public.payroll_runs,date)',
    $a$rate_amount:=rate.rate_to_iqd;$a$,
    $b$rate_amount:=COALESCE(rate.conversion_rate,rate.rate_to_iqd);$b$)
 ) AS fixes(signature,old_fragment,replacement)
 LOOP
   before_text:=pg_get_functiondef(edit.signature::regprocedure);
   IF strpos(before_text,edit.old_fragment)=0 THEN
     RAISE EXCEPTION 'Exchange pair switch could not find expected fragment in %',edit.signature;
   END IF;
   after_text:=replace(before_text,edit.old_fragment,edit.replacement);
   EXECUTE after_text;
 END LOOP;
END;
$pair_redefinitions$;
