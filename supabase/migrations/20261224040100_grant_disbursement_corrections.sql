-- Recoveries do not edit the original payment or silently restore award entitlement.
INSERT INTO public.permissions(module,action,description) VALUES
 ('student_grants','request_recovery','Request a linked student grant payment recovery'),
 ('student_grants','approve_recovery','Independently decide a student grant payment recovery'),
 ('student_grants','confirm_recovery','Independently confirm documentary evidence of returned funds')
ON CONFLICT DO NOTHING;

CREATE TABLE private.student_grant_recoveries (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 disbursement_id uuid NOT NULL REFERENCES public.student_grant_disbursements(id) ON DELETE RESTRICT,
 amount numeric(18,2) NOT NULL CHECK(amount>0),
 reason text NOT NULL CHECK(length(btrim(reason)) BETWEEN 1 AND 1000),
 request_reference text NOT NULL CHECK(length(btrim(request_reference)) BETWEEN 1 AND 120),
 status text NOT NULL DEFAULT 'requested' CHECK(status IN ('requested','approved','rejected','confirmed')),
 requested_by uuid NOT NULL REFERENCES auth.users(id),
 requested_at timestamptz NOT NULL DEFAULT now(),
 decided_by uuid REFERENCES auth.users(id),
 decided_at timestamptz,
 decision_reference text,
 recovered_on date,
 recovery_reference text,
 confirmed_by uuid REFERENCES auth.users(id),
 confirmed_at timestamptz,
 CHECK(decided_by IS DISTINCT FROM requested_by),
 CHECK(confirmed_by IS NULL OR (confirmed_by IS DISTINCT FROM requested_by AND confirmed_by IS DISTINCT FROM decided_by)),
 CHECK((status='requested')=(decided_by IS NULL)),
 CHECK((status='confirmed')=(confirmed_by IS NOT NULL))
);
CREATE UNIQUE INDEX grant_recovery_request_uq ON private.student_grant_recoveries(disbursement_id, lower(request_reference));
CREATE UNIQUE INDEX grant_recovery_cash_evidence_uq ON private.student_grant_recoveries(lower(recovery_reference)) WHERE recovery_reference IS NOT NULL;
CREATE INDEX grant_recovery_list_idx ON private.student_grant_recoveries(requested_at DESC,id DESC);
ALTER TABLE private.student_grant_recoveries ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.student_grant_recoveries FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.student_grant_recoveries FROM PUBLIC,anon,authenticated,service_role;

-- A real write is necessary to serialize snapshot-isolated transactions
-- that confirm a recovery versus those that create an accounting reversal.
CREATE TABLE private.student_grant_source_journal_locks (
 journal_id uuid PRIMARY KEY REFERENCES public.journal_entries(id) ON DELETE RESTRICT,
 touched_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE private.student_grant_source_journal_locks ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.student_grant_source_journal_locks FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.student_grant_source_journal_locks FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.list_student_grant_recoveries(p_limit integer DEFAULT 50,p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Grant recovery visibility is required.';
 END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_offset IS NULL OR p_offset<0 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid grant recovery page.';
 END IF;
 RETURN (SELECT COALESCE(jsonb_agg(to_jsonb(x)||jsonb_build_object('amount',x.amount::text) ORDER BY x.requested_at DESC,x.id DESC),'[]'::jsonb)
 FROM (SELECT r.*,d.currency,d.payment_reference,d.payment_date,d.payer_type,j.journal_id,
      je.status AS journal_status
   FROM private.student_grant_recoveries r JOIN public.student_grant_disbursements d ON d.id=r.disbursement_id
   LEFT JOIN private.financial_journal_links j ON j.kind='grant_recovery' AND j.event_id=r.id
   LEFT JOIN public.journal_entries je ON je.id=j.journal_id
   ORDER BY r.requested_at DESC,r.id DESC LIMIT p_limit OFFSET p_offset) x);
END;
$$;

CREATE FUNCTION public.transition_student_grant_recovery(
 p_action text,p_id uuid,p_amount numeric DEFAULT NULL,p_reason text DEFAULT NULL,
 p_reference text DEFAULT NULL,p_recovered_on date DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid:=auth.uid(); needed text; d public.student_grant_disbursements;
 c private.student_grant_recoveries; original_journal uuid;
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
   IF d.payer_type='university' THEN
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

-- Serialize full journal reversals with confirmations, even before the recovery draft exists.
CREATE FUNCTION private.guard_grant_recovery_source_reversal()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE payment_id uuid;
BEGIN
 IF NEW.reversal_of_id IS NULL THEN RETURN NEW; END IF;
 IF EXISTS(SELECT 1 FROM private.financial_journal_links
    WHERE kind='grant_recovery' AND journal_id=NEW.reversal_of_id) THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='A confirmed grant recovery journal requires a linked correction.';
 END IF;
 SELECT l.event_id INTO payment_id FROM private.financial_journal_links l
 WHERE l.kind='grant_disbursement' AND l.journal_id=NEW.reversal_of_id;
 IF payment_id IS NOT NULL THEN
  PERFORM FROM public.journal_entries WHERE id=NEW.reversal_of_id FOR UPDATE;
  INSERT INTO private.student_grant_source_journal_locks(journal_id)
  VALUES(NEW.reversal_of_id) ON CONFLICT(journal_id) DO UPDATE SET touched_at=clock_timestamp();
  IF EXISTS(SELECT 1 FROM private.student_grant_recoveries WHERE disbursement_id=payment_id AND status='confirmed') THEN
   RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='The source grant journal has a confirmed recovery.';
  END IF;
 END IF;
 RETURN NEW;
END;
$$;
CREATE TRIGGER guard_grant_recovery_source_reversal
BEFORE INSERT ON public.journal_entries FOR EACH ROW EXECUTE FUNCTION private.guard_grant_recovery_source_reversal();

CREATE FUNCTION public.generate_student_grant_recovery_journal(p_recovery_id uuid,p_journal_date date)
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
 IF d.payer_type<>'university' THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Externally funded recoveries do not affect university cash.'; END IF;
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

ALTER FUNCTION public.list_student_grant_recoveries(integer,integer) OWNER TO postgres;
ALTER FUNCTION public.transition_student_grant_recovery(text,uuid,numeric,text,text,date) OWNER TO postgres;
ALTER FUNCTION public.generate_student_grant_recovery_journal(uuid,date) OWNER TO postgres;
ALTER FUNCTION private.guard_grant_recovery_source_reversal() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.list_student_grant_recoveries(integer,integer),
 public.transition_student_grant_recovery(text,uuid,numeric,text,text,date),
 public.generate_student_grant_recovery_journal(uuid,date),
 private.guard_grant_recovery_source_reversal() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.list_student_grant_recoveries(integer,integer),
 public.transition_student_grant_recovery(text,uuid,numeric,text,text,date),
 public.generate_student_grant_recovery_journal(uuid,date) TO authenticated;
