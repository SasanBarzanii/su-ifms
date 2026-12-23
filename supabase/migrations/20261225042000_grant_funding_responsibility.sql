-- Preserve the funding decision from the policy in force for each new payment.
ALTER TABLE public.student_grant_disbursements ADD COLUMN funding_responsibility text
 CHECK(funding_responsibility IN ('university_funds','third_party_funds'));
COMMENT ON COLUMN public.student_grant_disbursements.funding_responsibility IS
 'Funding classification from the recorded policy version. NULL indicates historical data without a decision.';

CREATE FUNCTION private.student_grant_payer_funding(p_config jsonb,p_payer text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT CASE WHEN count(*)=1 AND min(o->>'funding_responsibility') IN ('university_funds','third_party_funds')
    THEN min(o->>'funding_responsibility') END
 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(p_config->'payer_types')='array'
   THEN p_config->'payer_types' ELSE '[]'::jsonb END) o WHERE o->>'value'=p_payer;
$$;
ALTER FUNCTION private.student_grant_payer_funding(jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.student_grant_payer_funding(jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.student_grant_payment_funding(p_id uuid)
RETURNS text LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT COALESCE(d.funding_responsibility,
   -- An existing accounting link is immutable evidence of the old treatment. Do not
   -- guess the accounting responsibility for unlinked historical payments.
   CASE WHEN EXISTS(SELECT 1 FROM private.financial_journal_links j
        WHERE j.kind='grant_disbursement' AND j.event_id=d.id) THEN 'university_funds' END)
 FROM public.student_grant_disbursements d WHERE d.id=p_id;
$$;
ALTER FUNCTION private.student_grant_payment_funding(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.student_grant_payment_funding(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE VIEW private.grant_journal_events AS
SELECT 'grant_disbursement'::text AS kind,d.id AS event_id,d.payment_date AS event_date,
 d.currency,d.amount::numeric,d.payment_channel AS dimension,d.payment_reference::text AS reference,NULL::uuid AS receipt_id
FROM public.student_grant_disbursements d
WHERE private.student_grant_payment_funding(d.id)='university_funds';

-- Change exactly Report 18's payer predicate, preserving the other report branches.
DO $grant_report_18$
DECLARE original_sql text; changed_sql text;
BEGIN
 SELECT pg_get_functiondef('private.operational_report_rows(integer,date,date,integer,uuid)'::regprocedure) INTO original_sql;
 changed_sql:=replace(original_sql,
  'WHERE d.payment_date BETWEEN p_from AND p_to AND d.payer_type=''university'';',
  'WHERE d.payment_date BETWEEN p_from AND p_to AND private.student_grant_payment_funding(d.id)=''university_funds'';');
 IF changed_sql=original_sql THEN RAISE EXCEPTION 'Expected Report 18 predicate was not found'; END IF;
 EXECUTE changed_sql;
END;
$grant_report_18$;
CREATE OR REPLACE FUNCTION public.record_student_grant_disbursement(
 p_award_id uuid,p_period_start date,p_period_end date,p_amount numeric,p_currency text,p_payment_date date,
 p_payer_type text,p_payment_channel text,p_payment_reference text,p_source_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid; v_award public.student_grant_awards%ROWTYPE; v_program public.student_grant_programs%ROWTYPE;
 v_paid numeric; v_requires_period boolean; v_payer_allowed boolean;
 v_policy_id uuid; v_policy jsonb; v_funding text; v_calendar jsonb; v_period_id uuid; v_frequency_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','record_disbursements') THEN
  RAISE EXCEPTION 'Grant disbursement recording permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_award_id IS NULL OR p_amount IS NULL OR p_amount<=0 OR p_amount>=10000000000000000 OR trunc(p_amount,2)<>p_amount
  OR p_currency IS NULL OR p_currency !~ '^[A-Z]{3}$' OR p_payment_date IS NULL OR NOT isfinite(p_payment_date)
  OR p_payment_reference IS NULL OR length(btrim(p_payment_reference)) NOT BETWEEN 1 AND 120
  OR p_source_reference IS NULL OR length(btrim(p_source_reference)) NOT BETWEEN 1 AND 1000
  OR ((p_period_start IS NULL)<>(p_period_end IS NULL)) OR (p_period_end IS NOT NULL AND p_period_end<p_period_start)
 THEN RAISE EXCEPTION 'Invalid grant payment record.' USING ERRCODE='22023'; END IF;
 SELECT a.* INTO v_award FROM public.student_grant_awards a WHERE a.id=p_award_id AND a.status='approved' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Approved student grant award not found.' USING ERRCODE='P0002'; END IF;
 IF EXISTS(SELECT 1 FROM public.student_grant_awards w WHERE w.id<>v_award.id AND w.program_id=v_award.program_id
    AND w.student_id=v_award.student_id AND w.status IN ('approved','suspended','completed')
    AND daterange(w.start_date,w.end_date,'[]') && daterange(v_award.start_date,v_award.end_date,'[]')) THEN
   RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='GRANT_AWARD_LEGACY_DUPLICATES_REQUIRE_REVIEW';
 END IF;
 INSERT INTO private.student_grant_award_payment_locks(award_id)
 VALUES(p_award_id) ON CONFLICT (award_id) DO UPDATE SET touched_at=clock_timestamp();
 SELECT * INTO v_program FROM public.student_grant_programs WHERE id=v_award.program_id;
 SELECT s.id,s.value_text::jsonb INTO v_policy_id,v_policy
 FROM private.effective_institutional_policy('student_grants.options',p_payment_date) s
 WHERE s.value_type='json';
 IF v_policy_id IS NULL OR jsonb_typeof(v_policy->'payment_frequencies') IS DISTINCT FROM 'array' THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 SELECT count(*) INTO v_frequency_count FROM jsonb_array_elements(v_policy->'payment_frequencies') f
 WHERE f->>'value'=v_program.payment_frequency;
 IF v_frequency_count<>1 THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 IF NOT private.student_grant_policy_option_allowed('currencies',p_currency,p_payment_date)
  OR NOT private.student_grant_policy_option_allowed('payer_types',p_payer_type,p_payment_date)
  OR NOT private.student_grant_policy_option_allowed('payment_channels',p_payment_channel,p_payment_date) THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 v_funding:=private.student_grant_payer_funding(v_policy,p_payer_type);
 IF v_funding IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='GRANT_PAYER_FUNDING_REQUIRED';
 END IF;
 v_requires_period:=private.student_grant_frequency_requires_period(v_program.payment_frequency,p_payment_date);
 v_payer_allowed:=private.student_grant_payer_allowed(v_program.administration_mode,v_program.funding_source,p_payer_type,p_payment_date);
 IF v_requires_period IS NULL OR v_payer_allowed IS NULL THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 IF v_requires_period AND p_period_start IS NULL THEN RAISE EXCEPTION 'A covered period is required for this grant programme.' USING ERRCODE='22023'; END IF;
 IF NOT v_requires_period AND p_period_start IS NOT NULL THEN RAISE EXCEPTION 'A covered period is not used for this grant programme.' USING ERRCODE='22023'; END IF;
 IF NOT v_payer_allowed THEN RAISE EXCEPTION 'Payer type is not allowed by the configured grant policy.' USING ERRCODE='22023'; END IF;
 IF p_currency<>v_award.currency OR p_payment_date<v_award.start_date OR (v_award.end_date IS NOT NULL AND p_payment_date>v_award.end_date)
  OR (p_period_start IS NOT NULL AND (p_period_start<v_award.start_date OR p_period_end>p_payment_date OR p_period_start>p_payment_date OR (v_award.end_date IS NOT NULL AND p_period_end>v_award.end_date))) THEN
  RAISE EXCEPTION 'Payment currency or date does not match the award.' USING ERRCODE='22023';
 END IF;
 IF v_requires_period THEN
  v_calendar:=private.student_grant_entitlement_calendar(v_policy,v_program.payment_frequency);
  IF v_calendar IS NULL THEN RAISE EXCEPTION 'GRANT_ENTITLEMENT_CALENDAR_REQUIRED' USING ERRCODE='P0001'; END IF;
  IF NOT EXISTS (
   SELECT FROM jsonb_array_elements(v_calendar) p
   WHERE (p->>'start_date')::date=p_period_start AND (p->>'end_date')::date=p_period_end
  ) THEN RAISE EXCEPTION 'GRANT_ENTITLEMENT_PERIOD_NOT_APPROVED' USING ERRCODE='22023'; END IF;

  -- Reject altered boundaries on policy replacement and any unresolved legacy overlap.
  -- Exact matches to historic payments are counted without changing their stored evidence.
  IF EXISTS (SELECT 1 FROM private.student_grant_entitlement_periods x
    WHERE x.award_id=p_award_id AND x.start_date<=p_period_end AND x.end_date>=p_period_start
      AND (x.start_date,x.end_date)<>(p_period_start,p_period_end))
   OR EXISTS (SELECT 1 FROM public.student_grant_disbursements d
    WHERE d.award_id=p_award_id AND (
     d.period_start IS NULL OR (d.period_start<=p_period_end AND d.period_end>=p_period_start
       AND (d.period_start,d.period_end)<>(p_period_start,p_period_end)))) THEN
   RAISE EXCEPTION 'GRANT_ENTITLEMENT_HISTORY_REQUIRES_REVIEW' USING ERRCODE='22023';
  END IF;
  SELECT id INTO v_period_id FROM private.student_grant_entitlement_periods
  WHERE award_id=p_award_id AND start_date=p_period_start AND end_date=p_period_end;
  IF v_period_id IS NULL THEN
   INSERT INTO private.student_grant_entitlement_periods(award_id,start_date,end_date,policy_id)
   VALUES(p_award_id,p_period_start,p_period_end,v_policy_id) RETURNING id INTO v_period_id;
  END IF;
  SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.student_grant_disbursements
   WHERE award_id=p_award_id AND period_start=p_period_start AND period_end=p_period_end;
 ELSE
  SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.student_grant_disbursements WHERE award_id=p_award_id;
 END IF;
 IF v_paid+p_amount>v_award.award_amount THEN RAISE EXCEPTION 'Payment exceeds the remaining approved amount for this award period.' USING ERRCODE='22023'; END IF;
 INSERT INTO public.student_grant_disbursements(award_id,entitlement_period_id,disbursement_policy_id,funding_responsibility,period_start,period_end,amount,currency,payment_date,payer_type,
  payment_channel,payment_reference,source_reference,recorded_by)
 VALUES(p_award_id,v_period_id,v_policy_id,v_funding,p_period_start,p_period_end,p_amount,p_currency,p_payment_date,p_payer_type,p_payment_channel,
  btrim(p_payment_reference),btrim(p_source_reference),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;
CREATE OR REPLACE FUNCTION public.list_student_grant_recoveries(p_limit integer DEFAULT 50,p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Grant recovery visibility is required.';
 END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_offset IS NULL OR p_offset<0 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid grant recovery page.';
 END IF;
 RETURN (SELECT COALESCE(jsonb_agg(to_jsonb(x)||jsonb_build_object('amount',x.amount::text) ORDER BY x.requested_at DESC,x.id DESC),'[]'::jsonb)
 FROM (SELECT r.*,d.currency,d.payment_reference,d.payment_date,d.payer_type,private.student_grant_payment_funding(d.id) AS funding_responsibility,j.journal_id,
      je.status AS journal_status
   FROM private.student_grant_recoveries r JOIN public.student_grant_disbursements d ON d.id=r.disbursement_id
   LEFT JOIN private.financial_journal_links j ON j.kind='grant_recovery' AND j.event_id=r.id
   LEFT JOIN public.journal_entries je ON je.id=j.journal_id
   ORDER BY r.requested_at DESC,r.id DESC LIMIT p_limit OFFSET p_offset) x);
END;
$$;

CREATE OR REPLACE FUNCTION public.transition_student_grant_recovery(
 p_action text,p_id uuid,p_amount numeric DEFAULT NULL,p_reason text DEFAULT NULL,
 p_reference text DEFAULT NULL,p_recovered_on date DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid:=auth.uid(); needed text; d public.student_grant_disbursements;
 c private.student_grant_recoveries; original_journal uuid; funding text;
BEGIN
 needed:=CASE p_action WHEN 'request' THEN 'request_recovery' WHEN 'approve' THEN 'approve_recovery'
  WHEN 'reject' THEN 'approve_recovery' WHEN 'confirm' THEN 'confirm_recovery' END;
 IF needed IS NULL OR p_id IS NULL OR p_reference IS NULL OR length(btrim(p_reference)) NOT BETWEEN 1 AND 120
  OR (p_action<>'request' AND (p_amount IS NOT NULL OR p_reason IS NOT NULL))
  OR (p_action<>'confirm' AND p_recovered_on IS NOT NULL) THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid grant recovery action or reference.';
 END IF;
 IF actor IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view')
   OR NOT public.has_permission('student_grants',needed) THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Grant recovery permission is required.';
 END IF;
 IF p_action='request' THEN
  SELECT * INTO d FROM public.student_grant_disbursements WHERE id=p_id;
 ELSE
  SELECT * INTO d FROM public.student_grant_disbursements WHERE id=(SELECT disbursement_id FROM private.student_grant_recoveries WHERE id=p_id);
 END IF;
 IF d.id IS NULL THEN RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='The original grant disbursement was not found.'; END IF;

 INSERT INTO private.student_grant_award_payment_locks(award_id)
 VALUES(d.award_id) ON CONFLICT (award_id) DO UPDATE SET touched_at=clock_timestamp();
 IF p_action='request' THEN
  IF p_amount IS NULL OR p_amount<=0 OR p_amount>d.amount OR trunc(p_amount,2)<>p_amount
    OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 1000 THEN
   RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Provide a valid recovery amount and a documented reason.';
  END IF;
  SELECT * INTO c FROM private.student_grant_recoveries WHERE disbursement_id=d.id AND lower(request_reference)=lower(btrim(p_reference));
  IF FOUND THEN
   IF c.amount=p_amount AND c.reason=btrim(p_reason) AND c.requested_by=actor THEN RETURN c.id; END IF;
   RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='That grant recovery request reference is already in use.';
  END IF;
  IF p_amount+COALESCE((SELECT sum(amount) FROM private.student_grant_recoveries
      WHERE disbursement_id=d.id AND status IN ('requested','approved','confirmed')),0)>d.amount THEN
   RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='The recovery would exceed the original recorded payment.';
  END IF;
  INSERT INTO private.student_grant_recoveries(disbursement_id,amount,reason,request_reference,requested_by)
  VALUES (d.id,p_amount,btrim(p_reason),btrim(p_reference),actor) RETURNING * INTO c;
 ELSE
  SELECT * INTO c FROM private.student_grant_recoveries WHERE id=p_id FOR UPDATE;
  IF p_action IN ('approve','reject') THEN
   IF c.status<>'requested' THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Only a requested recovery can be decided.'; END IF;
   IF actor=c.requested_by OR actor=d.recorded_by THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Recovery decisions require an independent approver.';
   END IF;
   UPDATE private.student_grant_recoveries SET status=CASE p_action WHEN 'approve' THEN 'approved' ELSE 'rejected' END,
    decided_by=actor,decided_at=now(),decision_reference=btrim(p_reference) WHERE id=c.id RETURNING * INTO c;
  ELSE
   IF c.status='confirmed' AND c.confirmed_by=actor AND c.recovery_reference=btrim(p_reference) AND c.recovered_on=p_recovered_on THEN RETURN c.id; END IF;
   IF c.status<>'approved' OR p_recovered_on IS NULL OR NOT isfinite(p_recovered_on)
     OR p_recovered_on<d.payment_date OR p_recovered_on>CURRENT_DATE THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Confirm an approved recovery using a valid date and evidence reference.';
   END IF;
   IF actor IN (c.requested_by,c.decided_by,d.recorded_by) THEN
    RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Recovery confirmation requires a separate authorized actor.';
   END IF;
   funding:=private.student_grant_payment_funding(d.id);
   IF funding IS NULL THEN
    RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='GRANT_RECOVERY_ORIGINAL_FUNDING_UNRESOLVED';
   END IF;
   IF funding='university_funds' THEN
    SELECT e.id INTO original_journal FROM private.financial_journal_links l
    JOIN public.journal_entries e ON e.id=l.journal_id AND e.status='posted'
    WHERE l.kind='grant_disbursement' AND l.event_id=d.id FOR UPDATE OF e;
    IF original_journal IS NOT NULL THEN
     INSERT INTO private.student_grant_source_journal_locks(journal_id)
     VALUES(original_journal) ON CONFLICT(journal_id) DO UPDATE SET touched_at=clock_timestamp();
    END IF;
    IF original_journal IS NULL OR EXISTS(SELECT 1 FROM public.journal_entries WHERE reversal_of_id=original_journal) THEN
     RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='A posted, unreversed source journal is required for university-funded recovery.';
    END IF;
   END IF;
   UPDATE private.student_grant_recoveries SET status='confirmed',confirmed_by=actor,confirmed_at=now(),
    recovered_on=p_recovered_on,recovery_reference=btrim(p_reference) WHERE id=c.id RETURNING * INTO c;
  END IF;
 END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,'grant_recovery_'||p_action,'student_grants','student_grant_recoveries',c.id,'Documented student grant recovery workflow event.',
  jsonb_build_object('disbursement_id',d.id,'amount',c.amount,'currency',d.currency,'status',c.status,'reference',btrim(p_reference),'recovered_on',c.recovered_on));
 RETURN c.id;
END;
$$;

CREATE OR REPLACE FUNCTION public.generate_student_grant_recovery_journal(p_recovery_id uuid,p_journal_date date)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid:=auth.uid(); c private.student_grant_recoveries; src private.financial_journal_links;
 period_id uuid; jid uuid; d public.student_grant_disbursements; booked numeric; v_policy jsonb;
 policy_id uuid; cash_account uuid; original_entry_date date;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view')
   OR NOT public.has_permission('accounting','view') OR NOT public.has_permission('accounting','create') THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Grant and accounting permissions are required.';
 END IF;
 SELECT * INTO c FROM private.student_grant_recoveries WHERE id=p_recovery_id AND status='confirmed' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='Confirmed grant recovery not found.'; END IF;
 SELECT * INTO d FROM public.student_grant_disbursements WHERE id=c.disbursement_id;
 IF private.student_grant_payment_funding(d.id) IS DISTINCT FROM 'university_funds' THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Externally funded recoveries do not affect university cash.'; END IF;
 SELECT journal_id INTO jid FROM private.financial_journal_links WHERE kind='grant_recovery' AND event_id=c.id;
 IF FOUND THEN RETURN jid; END IF;
 SELECT l.* INTO src FROM private.financial_journal_links l JOIN public.journal_entries j
 ON j.id=l.journal_id AND j.status='posted' WHERE l.kind='grant_disbursement' AND l.event_id=d.id FOR UPDATE OF j;
 IF src.journal_id IS NULL OR EXISTS(SELECT 1 FROM public.journal_entries WHERE reversal_of_id=src.journal_id)
   OR src.source_amount<>d.amount OR src.source_currency<>d.currency THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='The posted source journal cannot be reconciled with the original payment.';
 END IF;
 -- Do not invent FX recognition policy for recovered cash.
 IF src.journal_currency<>src.source_currency THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='A separately approved foreign-currency recovery accounting workflow is required.';
 END IF;
 booked:=c.amount;
 IF src.journal_amount<>src.source_amount THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='The original ledger amount does not match the same-currency payment.';
 END IF;
 SELECT s.id,s.value_text::jsonb INTO policy_id,v_policy
 FROM private.effective_institutional_policy('student_grants.accounting_mappings',p_journal_date) s WHERE s.value_type='json';
 SELECT entry_date INTO original_entry_date FROM public.journal_entries WHERE id=src.journal_id;
 IF p_journal_date IS NULL OR NOT isfinite(p_journal_date)
   OR p_journal_date<GREATEST(c.recovered_on,original_entry_date) OR p_journal_date>CURRENT_DATE
   OR (CASE v_policy->>'posting_date_rule'
       WHEN 'source_date' THEN p_journal_date<>c.recovered_on WHEN 'open_period_date' THEN false ELSE true END) THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Configure the grant recovery posting-date rule and provide an allowed date.';
 END IF;
 -- A recovery can be received into a different bank account than the one used
 -- to disburse it. Require the configured receipt account; never assume it.
 IF v_policy->>'ledger_currency' IS DISTINCT FROM src.journal_currency
   OR COALESCE(v_policy->>'recovery_cash_account_id','') !~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$' THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Configure the authorized grant recovery cash account in the ledger currency.';
 END IF;
 cash_account:=(v_policy->>'recovery_cash_account_id')::uuid;
 PERFORM FROM public.chart_of_accounts a WHERE a.id=cash_account AND a.is_active AND a.is_postable AND a.account_type='asset' FOR SHARE;
 IF NOT FOUND OR cash_account=src.debit_account_id THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Grant recovery cash must use a valid postable asset account.';
 END IF;
 SELECT (array_agg(id))[1] INTO period_id FROM public.accounting_periods
  WHERE p_journal_date BETWEEN start_date AND end_date AND status='open' HAVING count(*)=1;
 IF period_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='A single open accounting period is required.'; END IF;
 PERFORM FROM public.accounting_periods WHERE id=period_id AND status='open' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='The accounting period is no longer open.'; END IF;
 SELECT (public.create_journal_entry(p_journal_date,left(c.recovery_reference,100),c.recovery_reference,period_id,
  jsonb_build_array(jsonb_build_object('account_id',cash_account,'debit',booked),
                    jsonb_build_object('account_id',src.debit_account_id,'credit',booked)),gen_random_uuid())->>'journal_entry_id')::uuid INTO jid;
 INSERT INTO private.financial_journal_links(kind,event_id,event_date,source_currency,source_amount,journal_currency,journal_amount,
  mapping_id,debit_account_id,credit_account_id,journal_id,receipt_journal_id,created_by)
 VALUES('grant_recovery',c.id,c.recovered_on,d.currency,c.amount,src.journal_currency,booked,policy_id,
  cash_account,src.debit_account_id,jid,src.journal_id,actor);
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,'generate_grant_recovery_journal','accounting','journal_entries',jid,'Generated balanced draft for confirmed grant recovery.',
  jsonb_build_object('recovery_id',c.id,'source_journal_id',src.journal_id,'source_event_id',d.id,'amount',c.amount,'currency',d.currency));
 RETURN jid;
END;
$$;
