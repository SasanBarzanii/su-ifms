-- Settled expense recoveries and linked reissues. Source payments and journals are never changed.
INSERT INTO public.permissions(module,action,description) VALUES
 ('expenses','request_correction','Request a recovery of a confirmed expense payment'),
 ('expenses','decide_correction','Independently approve or reject an expense payment recovery'),
 ('expenses','record_correction','Record an attempted expense payment recovery'),
 ('expenses','confirm_correction','Independently verify the actual return of expense funds')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE private.expense_payment_corrections (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 expense_id uuid NOT NULL REFERENCES public.expense_records(id),
 payment_id uuid NOT NULL REFERENCES public.expense_payments(id),
 amount numeric(20,2) NOT NULL CHECK(amount>0 AND amount<>'NaN'::numeric),
 mode text NOT NULL CHECK(mode IN ('recovery','reissue')),
 requested_on date NOT NULL DEFAULT CURRENT_DATE,
 reason text NOT NULL CHECK(length(reason) BETWEEN 1 AND 500),
 evidence text NOT NULL CHECK(length(evidence) BETWEEN 1 AND 160),
 policy_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id),
 request_key uuid NOT NULL,
 requested_by uuid NOT NULL REFERENCES auth.users(id),
 requested_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(requested_by,request_key)
);
CREATE INDEX expense_corrections_payment_idx ON private.expense_payment_corrections(payment_id,requested_at,id);
CREATE INDEX expense_corrections_expense_idx ON private.expense_payment_corrections(expense_id,requested_at,id);

CREATE TABLE private.expense_correction_steps (
 correction_id uuid NOT NULL REFERENCES private.expense_payment_corrections(id),
 stage text NOT NULL CHECK(stage IN ('decision','execution','settlement')),
 action text NOT NULL,
 actor uuid NOT NULL REFERENCES auth.users(id),
 reference text NOT NULL CHECK(length(reference) BETWEEN 1 AND 160),
 effective_on date,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 payment_return_total numeric(20,2),
 recognition_return_total numeric(20,2),
 budget_event_id uuid REFERENCES private.budget_source_events(id),
 PRIMARY KEY(correction_id,stage),
 CHECK((stage='decision' AND action IN ('approve','reject') AND effective_on IS NULL)
    OR (stage='execution' AND action='record' AND effective_on IS NOT NULL)
    OR (stage='settlement' AND action IN ('confirm','fail') AND effective_on IS NOT NULL)),
 CHECK((action='confirm')=(payment_return_total IS NOT NULL)),
 CHECK(action='confirm' OR (recognition_return_total IS NULL AND budget_event_id IS NULL))
);
CREATE UNIQUE INDEX expense_corrections_execution_reference_idx ON private.expense_correction_steps(lower(reference))
WHERE stage='execution';
ALTER TABLE public.expense_payments ADD COLUMN replaces_correction_id uuid REFERENCES private.expense_payment_corrections(id);
CREATE INDEX expense_replacement_payment_idx ON public.expense_payments(replaces_correction_id)
WHERE replaces_correction_id IS NOT NULL;
ALTER TABLE private.expense_payment_corrections ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.expense_payment_corrections FORCE ROW LEVEL SECURITY;
ALTER TABLE private.expense_correction_steps ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.expense_correction_steps FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.expense_payment_corrections,private.expense_correction_steps FROM PUBLIC,anon,authenticated,service_role;

-- Allow an append-only, source-linked recovery. It is not a new payment or an expense edit.
ALTER TABLE private.budget_source_events DROP CONSTRAINT budget_source_events_action_check;
ALTER TABLE private.budget_source_events ADD CONSTRAINT budget_source_events_action_check
 CHECK (action IN ('reserve','commit','release_reservation','release_commitment','spend','spend_direct','recover_spend'));

CREATE FUNCTION private.validate_expense_correction_policy() RETURNS trigger
LANGUAGE plpgsql SET search_path='' AS $$
DECLARE cfg jsonb;
BEGIN
 IF NEW.value_type IS DISTINCT FROM 'json' OR NEW.value_text IS NULL THEN
   RAISE EXCEPTION 'expense_correction_policy' USING ERRCODE='23514';
 END IF;
 cfg:=NEW.value_text::jsonb;
 IF jsonb_typeof(cfg) IS DISTINCT FROM 'object'
   OR jsonb_typeof(cfg->'allow_recovery') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(cfg->'allow_reissue') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(cfg->'allow_partial') IS DISTINCT FROM 'boolean'
   OR COALESCE(cfg->>'recovery_budget_mode','') NOT IN ('release','retain')
   OR COALESCE(cfg->>'partial_journal_rounding','') NOT IN ('exact','round_2')
   OR COALESCE(cfg->>'journal_date_rule','') NOT IN ('settlement_date','open_period_date') THEN
   RAISE EXCEPTION 'expense_correction_policy' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER validate_expense_correction_policy BEFORE INSERT OR UPDATE OF status
 ON public.institutional_policy_settings FOR EACH ROW
 WHEN(NEW.setting_key='expenses.corrections' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_expense_correction_policy();

CREATE FUNCTION private.expense_correction_budget_recovery(
 p_request uuid,p_original uuid,p_amount numeric,p_on date
) RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $$
DECLARE original private.budget_source_events%ROWTYPE; allocation private.budget_allocations%ROWTYPE; result uuid;
BEGIN
 IF p_original IS NULL THEN RETURN NULL; END IF;
 SELECT * INTO original FROM private.budget_source_events WHERE id=p_original;
 IF NOT FOUND OR original.source_type<>'expense' OR original.action NOT IN ('spend','spend_direct') THEN
   RAISE EXCEPTION 'expense_correction_budget' USING ERRCODE='23514';
 END IF;
 SELECT * INTO allocation FROM private.budget_allocations WHERE id=original.allocation_id FOR UPDATE;
 IF NOT FOUND OR allocation.closed OR p_on<original.event_date OR allocation.spent<p_amount
    OR p_amount+COALESCE((SELECT sum(amount) FROM private.budget_source_events
       WHERE parent_event_id=original.id AND action='recover_spend'),0)>original.amount THEN
   RAISE EXCEPTION 'expense_correction_budget' USING ERRCODE='23514';
 END IF;
 UPDATE private.budget_allocations SET spent=spent-p_amount WHERE id=allocation.id;
 INSERT INTO private.budget_source_events(allocation_id,source_type,source_id,action,amount,event_date,policy_id,parent_event_id,created_by)
 VALUES(allocation.id,'expense',p_request,'recover_spend',p_amount,p_on,original.policy_id,original.id,auth.uid())
 RETURNING id INTO result;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'recover_spend','budget','budget_source_events',result,'Recorded an independently confirmed expense recovery.',
   jsonb_build_object('allocation_id',allocation.id,'correction_id',p_request,'source_event_id',original.id,
     'policy_id',original.policy_id,'amount',p_amount::text,'currency',allocation.currency));
 RETURN result;
END $$;

CREATE FUNCTION private.expense_correction_access(p_permission text) RETURNS boolean
LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT auth.uid() IS NOT NULL AND public.has_permission('expenses','view')
   AND CASE WHEN p_permission='view' THEN true ELSE public.has_permission('expenses',p_permission) END
$$;

CREATE FUNCTION private.change_expense_correction(p_expense uuid,p_payment uuid,p_action text,p_input jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
<<correction_transition>>
DECLARE
 actor uuid:=auth.uid(); permission text;
 expense public.expense_records%ROWTYPE; payment public.expense_payments%ROWTYPE;
 original_decision public.expense_payment_decisions%ROWTYPE;
 request private.expense_payment_corrections%ROWTYPE; prior private.expense_correction_steps%ROWTYPE;
 approved private.expense_correction_steps%ROWTYPE; attempted private.expense_correction_steps%ROWTYPE;
 policy public.institutional_policy_settings%ROWTYPE; cfg jsonb;
 request_id uuid; request_key uuid; amount numeric; mode text; reason text; evidence text;
 stage text; effective_on date; reserved numeric; cumulative_payment numeric; cumulative_recognition numeric;
 budget_event uuid; recognition text;
BEGIN
 permission:=CASE p_action WHEN 'request' THEN 'request_correction'
  WHEN 'approve' THEN 'decide_correction' WHEN 'reject' THEN 'decide_correction'
  WHEN 'record' THEN 'record_correction'
  WHEN 'confirm' THEN 'confirm_correction' WHEN 'fail' THEN 'confirm_correction' END;
 IF permission IS NULL OR NOT private.expense_correction_access(permission) THEN
  RAISE EXCEPTION 'expense_correction_forbidden' USING ERRCODE='42501';
 END IF;
 IF jsonb_typeof(p_input) IS DISTINCT FROM 'object' THEN
  RAISE EXCEPTION 'expense_correction_invalid' USING ERRCODE='22023';
 END IF;
 -- All correction, payment and replacement writes for an expense share this lock.
 SELECT * INTO expense FROM public.expense_records WHERE id=p_expense AND status='approved' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_missing' USING ERRCODE='P0002'; END IF;
 SELECT * INTO payment FROM public.expense_payments WHERE id=p_payment AND expense_record_id=expense.id;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_missing' USING ERRCODE='P0002'; END IF;
 SELECT * INTO original_decision FROM public.expense_payment_decisions WHERE payment_id=payment.id;
 IF original_decision.decision IS DISTINCT FROM 'confirmed' THEN
  RAISE EXCEPTION 'expense_correction_requires_settlement' USING ERRCODE='23514';
 END IF;

 evidence:=NULLIF(btrim(p_input->>'reference'),'');
 IF evidence IS NULL OR length(evidence)>160 THEN RAISE EXCEPTION 'expense_correction_invalid' USING ERRCODE='22023'; END IF;
 IF p_action='request' THEN
  IF COALESCE(p_input->>'amount','') !~ '^(0|[1-9][0-9]{0,17})(\.[0-9]{1,2})?$' THEN
   RAISE EXCEPTION 'expense_correction_invalid' USING ERRCODE='22023';
  END IF;
  request_key:=(p_input->>'request_key')::uuid;
  amount:=(p_input->>'amount')::numeric;
  mode:=p_input->>'mode';
  reason:=NULLIF(btrim(p_input->>'reason'),'');
  IF request_key IS NULL OR amount<=0 OR COALESCE(mode,'') NOT IN ('recovery','reissue') OR reason IS NULL OR length(reason)>500 THEN
   RAISE EXCEPTION 'expense_correction_invalid' USING ERRCODE='22023';
  END IF;
  SELECT c.* INTO request FROM private.expense_payment_corrections c
  WHERE c.requested_by=actor AND c.request_key=correction_transition.request_key;
  IF FOUND THEN
    IF request.payment_id=payment.id AND request.amount=amount AND request.mode=mode
       AND request.reason=reason AND request.evidence=evidence THEN RETURN request.id; END IF;
    RAISE EXCEPTION 'expense_correction_conflict' USING ERRCODE='23505';
  END IF;
  policy:=private.expense_workflow_policy(CURRENT_DATE,'expenses.corrections');
  cfg:=policy.value_text::jsonb;
  IF policy.id IS NULL OR (cfg->>('allow_'||mode)) IS DISTINCT FROM 'true'
    OR (amount<>payment.amount AND cfg->>'allow_partial' IS DISTINCT FROM 'true') THEN
    RAISE EXCEPTION 'expense_correction_policy' USING ERRCODE='23514';
  END IF;
  SELECT COALESCE(sum(c.amount),0) INTO reserved FROM private.expense_payment_corrections c
   LEFT JOIN private.expense_correction_steps s ON s.correction_id=c.id AND s.stage='settlement'
   LEFT JOIN private.expense_correction_steps d ON d.correction_id=c.id AND d.stage='decision'
   WHERE c.payment_id=payment.id AND d.action IS DISTINCT FROM 'reject' AND s.action IS DISTINCT FROM 'fail';
  IF reserved+amount>payment.amount THEN RAISE EXCEPTION 'expense_correction_limit' USING ERRCODE='23514'; END IF;
  INSERT INTO private.expense_payment_corrections(expense_id,payment_id,amount,mode,reason,evidence,policy_id,request_key,requested_by)
   VALUES(expense.id,payment.id,amount,mode,reason,evidence,policy.id,request_key,actor) RETURNING id INTO request_id;
 ELSE
  request_id:=(p_input->>'correction_id')::uuid;
  SELECT * INTO request FROM private.expense_payment_corrections WHERE id=request_id AND payment_id=payment.id;
  IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_missing' USING ERRCODE='P0002'; END IF;
  SELECT * INTO approved FROM private.expense_correction_steps s WHERE s.correction_id=request.id AND s.stage='decision';
  SELECT * INTO attempted FROM private.expense_correction_steps s WHERE s.correction_id=request.id AND s.stage='execution';
  stage:=CASE WHEN p_action IN ('approve','reject') THEN 'decision' WHEN p_action='record' THEN 'execution' ELSE 'settlement' END;
  IF stage<>'decision' THEN
   effective_on:=(p_input->>'effective_on')::date;
   IF effective_on IS NULL OR effective_on NOT BETWEEN request.requested_on AND CURRENT_DATE THEN
    RAISE EXCEPTION 'expense_correction_invalid' USING ERRCODE='22023';
   END IF;
  END IF;
  SELECT s.* INTO prior FROM private.expense_correction_steps s WHERE s.correction_id=request.id
    AND s.stage=correction_transition.stage;
  IF FOUND THEN
   IF prior.actor=actor AND prior.action=p_action AND prior.reference=evidence
      AND prior.effective_on IS NOT DISTINCT FROM effective_on THEN RETURN request.id; END IF;
   RAISE EXCEPTION 'expense_correction_conflict' USING ERRCODE='23505';
  END IF;
  IF stage='decision' AND actor=request.requested_by
   OR stage='execution' AND actor=approved.actor
   OR stage='settlement' AND (actor=request.requested_by OR actor=approved.actor OR actor=attempted.actor) THEN
   RAISE EXCEPTION 'expense_correction_independent' USING ERRCODE='42501';
  END IF;
  IF (stage<>'decision' AND approved.action IS DISTINCT FROM 'approve')
     OR (stage='execution' AND effective_on<approved.recorded_at::date)
     OR (stage='settlement' AND (attempted.action IS DISTINCT FROM 'record' OR effective_on<attempted.effective_on)) THEN
   RAISE EXCEPTION 'expense_correction_transition' USING ERRCODE='23514';
  END IF;
  IF p_action='confirm' THEN
   SELECT COALESCE(sum(c.amount),0)+request.amount INTO cumulative_payment
    FROM private.expense_payment_corrections c
    JOIN private.expense_correction_steps s ON s.correction_id=c.id AND s.stage='settlement' AND s.action='confirm'
    WHERE c.payment_id=payment.id;
   IF cumulative_payment>payment.amount THEN RAISE EXCEPTION 'expense_correction_limit' USING ERRCODE='23514'; END IF;
   IF request.mode='recovery' THEN
    SELECT COALESCE(sum(c.amount),0)+request.amount INTO cumulative_recognition
     FROM private.expense_payment_corrections c
     JOIN private.expense_correction_steps s ON s.correction_id=c.id AND s.stage='settlement' AND s.action='confirm'
     WHERE c.expense_id=expense.id AND c.mode='recovery';
    IF cumulative_recognition>expense.amount THEN RAISE EXCEPTION 'expense_correction_limit' USING ERRCODE='23514'; END IF;
    SELECT s.value_text::jsonb INTO cfg FROM public.institutional_policy_settings s WHERE id=request.policy_id;
    IF cfg->>'recovery_budget_mode'='release' THEN
     budget_event:=private.expense_correction_budget_recovery(request.id,expense.budget_expense_event_id,request.amount,effective_on);
    END IF;
   END IF;
   -- Lock already-posted sources against an independently submitted full reversal.
   SELECT s.value_text::jsonb->>'recognition' INTO recognition
    FROM public.institutional_policy_settings s WHERE id=expense.workflow_policy_id;
   PERFORM 1 FROM public.journal_entries j JOIN private.financial_journal_links l ON l.journal_id=j.id
    WHERE (l.kind='expense_payment' AND l.event_id=payment.id)
       OR (recognition='accrual' AND request.mode='recovery' AND l.kind='expense_recognition' AND l.event_id=expense.id)
    ORDER BY j.id FOR UPDATE OF j;
   IF EXISTS(SELECT 1 FROM public.journal_entries j JOIN private.financial_journal_links l ON l.journal_id=j.reversal_of_id
     WHERE (l.kind='expense_payment' AND l.event_id=payment.id)
        OR (recognition='accrual' AND request.mode='recovery' AND l.kind='expense_recognition' AND l.event_id=expense.id)) THEN
    RAISE EXCEPTION 'expense_correction_original_journal' USING ERRCODE='23514';
   END IF;
  END IF;
  INSERT INTO private.expense_correction_steps(correction_id,stage,action,actor,reference,effective_on,
   payment_return_total,recognition_return_total,budget_event_id)
   VALUES(request.id,stage,p_action,actor,evidence,effective_on,cumulative_payment,cumulative_recognition,budget_event);
 END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,'expense_correction_'||p_action,'expenses','expense_payment_corrections',request_id,
  'Recorded an expense payment correction step.',
  jsonb_build_object('expense_id',expense.id,'payment_id',payment.id,'policy_id',COALESCE(policy.id,request.policy_id),
    'budget_event_id',budget_event));
 RETURN request_id;
EXCEPTION WHEN invalid_text_representation OR invalid_datetime_format OR datetime_field_overflow THEN
 RAISE EXCEPTION 'expense_correction_invalid' USING ERRCODE='22023';
END $$;

CREATE FUNCTION private.record_expense_payment_scoped(
 p_expense_record_id uuid,p_amount numeric,p_currency_code text,p_payment_date date,p_payment_method text,
 p_payment_reference text,p_notes text,p_correction uuid
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 job public.expense_records%ROWTYPE;
 payment public.expense_payments%ROWTYPE;
 options public.institutional_policy_settings%ROWTYPE;
 config jsonb;
 paid numeric;
 result uuid;
 correction private.expense_payment_corrections%ROWTYPE;
 correction_date date;
 payable numeric;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('expenses','pay') THEN RAISE EXCEPTION 'expense_forbidden' USING ERRCODE='42501'; END IF;
 SELECT * INTO job FROM public.expense_records WHERE id=p_expense_record_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_missing' USING ERRCODE='P0002'; END IF;
 IF job.status<>'approved' OR p_amount IS NULL OR p_amount<=0 OR p_amount<>trunc(p_amount,2)
    OR p_currency_code IS DISTINCT FROM job.currency_code OR p_payment_date IS NULL
    OR p_payment_date NOT BETWEEN job.expense_date AND CURRENT_DATE
    OR NULLIF(btrim(p_payment_method),'') IS NULL OR length(p_payment_method)>80
    OR NULLIF(btrim(p_payment_reference),'') IS NULL OR length(p_payment_reference)>100 OR length(p_notes)>500 THEN
   RAISE EXCEPTION 'expense_payment_invalid' USING ERRCODE='22023';
 END IF;
 SELECT * INTO payment FROM public.expense_payments
 WHERE expense_record_id=job.id AND lower(payment_reference)=lower(btrim(p_payment_reference))
 ORDER BY recorded_at LIMIT 1;
 IF FOUND THEN
   IF payment.recorded_by=actor AND payment.amount=p_amount AND payment.payment_date=p_payment_date
      AND payment.replaces_correction_id IS NOT DISTINCT FROM p_correction AND payment.payment_method=btrim(p_payment_method) AND payment.notes IS NOT DISTINCT FROM NULLIF(btrim(p_notes),'') THEN RETURN payment.id; END IF;
   RAISE EXCEPTION 'expense_payment_duplicate' USING ERRCODE='23505';
 END IF;
 SELECT s.value_text::jsonb INTO config FROM public.institutional_policy_settings s WHERE s.id=job.workflow_policy_id;
 options:=private.expense_workflow_policy(p_payment_date,'expenses.options');
 IF config IS NULL OR options.id IS NULL THEN RAISE EXCEPTION 'expense_policy_required' USING ERRCODE='23514'; END IF;
 IF p_payment_date<job.approved_at::date AND config->>'allow_prior_payment_date' IS DISTINCT FROM 'true' THEN
   RAISE EXCEPTION 'expense_payment_invalid' USING ERRCODE='22023';
 END IF;
 IF p_correction IS NULL THEN payable:=job.amount;
 ELSE
   SELECT * INTO correction FROM private.expense_payment_corrections
    WHERE id=p_correction AND expense_id=job.id AND mode='reissue';
   IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_missing' USING ERRCODE='P0002'; END IF;
   SELECT s.effective_on INTO correction_date FROM private.expense_correction_steps s
    WHERE s.correction_id=correction.id AND s.stage='settlement' AND s.action='confirm';
   IF NOT FOUND OR p_payment_date<correction_date THEN
    RAISE EXCEPTION 'expense_correction_transition' USING ERRCODE='23514';
   END IF;
   payable:=correction.amount;
 END IF;
 SELECT COALESCE(sum(p.amount),0) INTO paid FROM public.expense_payments p
 LEFT JOIN public.expense_payment_decisions d ON d.payment_id=p.id
 WHERE p.expense_record_id=job.id AND p.replaces_correction_id IS NOT DISTINCT FROM p_correction
   AND d.decision IS DISTINCT FROM 'failed';
 IF paid+p_amount>payable OR (config->>'allow_partial_payments' IS DISTINCT FROM 'true' AND paid+p_amount<>payable) THEN
   RAISE EXCEPTION 'expense_payment_balance' USING ERRCODE='22023';
 END IF;
 INSERT INTO public.expense_payments(expense_record_id,amount,currency_code,payment_date,payment_method,payment_reference,notes,
   recorded_by,options_policy_id,replaces_correction_id)
 VALUES(job.id,p_amount,p_currency_code,p_payment_date,btrim(p_payment_method),btrim(p_payment_reference),
   NULLIF(btrim(p_notes),''),actor,options.id,p_correction) RETURNING id INTO result;
 RETURN result;
END
$$;


CREATE OR REPLACE FUNCTION public.record_expense_payment(
 p_expense_record_id uuid,p_amount numeric,p_currency_code text,p_payment_date date,p_payment_method text,
 p_payment_reference text,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
 SELECT private.record_expense_payment_scoped(p_expense_record_id,p_amount,p_currency_code,p_payment_date,p_payment_method,
   p_payment_reference,p_notes,NULL)
$$;
CREATE FUNCTION public.record_expense_replacement_payment(
 p_expense uuid,p_original_payment uuid,p_correction uuid,p_amount numeric,p_currency text,
 p_payment_date date,p_method text,p_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF NOT private.expense_correction_access('pay') THEN RAISE EXCEPTION 'expense_correction_forbidden' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM private.expense_payment_corrections
  WHERE id=p_correction AND expense_id=p_expense AND payment_id=p_original_payment) THEN
  RAISE EXCEPTION 'expense_correction_missing' USING ERRCODE='P0002';
 END IF;
 RETURN private.record_expense_payment_scoped(p_expense,p_amount,p_currency,p_payment_date,p_method,p_reference,NULL,p_correction);
END $$;
REVOKE ALL ON FUNCTION private.record_expense_payment_scoped(uuid,numeric,text,date,text,text,text,uuid),
 public.record_expense_replacement_payment(uuid,uuid,uuid,numeric,text,date,text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.record_expense_replacement_payment(uuid,uuid,uuid,numeric,text,date,text,text) TO authenticated;

CREATE FUNCTION private.make_expense_correction_journal(
 p_request private.expense_payment_corrections,p_step private.expense_correction_steps,
 p_kind text,p_original_kind text,p_original_event uuid,p_total numeric,p_date date,p_rounding text
) RETURNS uuid LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
 original private.financial_journal_links%ROWTYPE; period_id uuid; linked uuid; booked numeric; total numeric; previous numeric;
 ref text:='EXP-RETURN-'||p_request.id::text;
BEGIN
 SELECT l.journal_id INTO linked FROM private.financial_journal_links l WHERE l.kind=p_kind AND l.event_id=p_request.id;
 IF FOUND THEN RETURN linked; END IF;
 SELECT l.* INTO original FROM private.financial_journal_links l
  JOIN public.journal_entries j ON j.id=l.journal_id AND j.status='posted' AND j.entry_date<=p_date
  WHERE l.kind=p_original_kind AND l.event_id=p_original_event FOR UPDATE OF j;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM public.journal_entries WHERE reversal_of_id=original.journal_id)
 OR p_total NOT BETWEEN p_request.amount AND original.source_amount THEN
  RAISE EXCEPTION 'expense_correction_original_journal' USING ERRCODE='23514';
 END IF;
 -- Calculate cumulative historical allocations before differencing. Partial rounding cannot
 -- overrun the original or leave a residual when the complete original has been recovered.
 total:=p_total*original.journal_amount/original.source_amount;
 previous:=(p_total-p_request.amount)*original.journal_amount/original.source_amount;
 IF p_rounding='round_2' THEN total:=round(total,2); previous:=round(previous,2); END IF;
 booked:=total-previous;
 IF total<>trunc(total,2) OR previous<>trunc(previous,2) OR booked<=0 THEN
  RAISE EXCEPTION 'expense_correction_precision' USING ERRCODE='23514';
 END IF;
 SELECT CASE WHEN count(*)=1 THEN (array_agg(id))[1] END INTO period_id
 FROM public.accounting_periods WHERE p_date BETWEEN start_date AND end_date AND status='open';
 IF period_id IS NULL THEN RAISE EXCEPTION 'expense_correction_period' USING ERRCODE='23514'; END IF;
 PERFORM 1 FROM public.accounting_periods WHERE id=period_id AND status='open' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_period' USING ERRCODE='23514'; END IF;
 SELECT (public.create_journal_entry(p_date,ref,ref,period_id,
  jsonb_build_array(jsonb_build_object('account_id',original.credit_account_id,'debit',booked),
                    jsonb_build_object('account_id',original.debit_account_id,'credit',booked)),gen_random_uuid())
    ->>'journal_entry_id')::uuid INTO linked;
 INSERT INTO private.financial_journal_links(kind,event_id,event_date,source_currency,source_amount,journal_currency,
  journal_amount,mapping_id,debit_account_id,credit_account_id,exchange_rate_id,journal_id,receipt_journal_id,created_by)
 VALUES(p_kind,p_request.id,p_step.effective_on,original.source_currency,p_request.amount,original.journal_currency,booked,
    original.mapping_id,original.credit_account_id,original.debit_account_id,original.exchange_rate_id,linked,original.journal_id,auth.uid());
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'generate_expense_correction_journal','accounting','journal_entries',linked,'Generated an expense correction journal draft.',
  jsonb_build_object('correction_id',p_request.id,'source_kind',p_kind,'original_journal_id',original.journal_id,
    'policy_id',p_request.policy_id,'mapping_id',original.mapping_id));
 RETURN linked;
END $$;

CREATE FUNCTION private.generate_expense_correction_journals(p_expense uuid,p_payment uuid,p_correction uuid,p_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 expense public.expense_records%ROWTYPE; request private.expense_payment_corrections%ROWTYPE;
 settled private.expense_correction_steps%ROWTYPE; cfg jsonb; recognition text; posting_date date; payment_journal uuid; recovery_journal uuid;
BEGIN
 IF NOT private.expense_correction_access('view') OR NOT public.has_permission('accounting','view')
    OR NOT public.has_permission('accounting','create') THEN
  RAISE EXCEPTION 'expense_correction_forbidden' USING ERRCODE='42501';
 END IF;
 SELECT * INTO expense FROM public.expense_records WHERE id=p_expense FOR UPDATE;
 SELECT * INTO request FROM private.expense_payment_corrections
  WHERE id=p_correction AND expense_id=expense.id AND payment_id=p_payment;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_missing' USING ERRCODE='P0002'; END IF;
 SELECT * INTO settled FROM private.expense_correction_steps
  WHERE correction_id=request.id AND stage='settlement' AND action='confirm';
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_transition' USING ERRCODE='23514'; END IF;
 SELECT s.value_text::jsonb INTO cfg FROM public.institutional_policy_settings s WHERE id=request.policy_id;
 SELECT s.value_text::jsonb->>'recognition' INTO recognition FROM public.institutional_policy_settings s WHERE id=expense.workflow_policy_id;
 IF cfg->>'partial_journal_rounding' IS NULL OR COALESCE(recognition,'') NOT IN ('cash','accrual') THEN
  RAISE EXCEPTION 'expense_correction_policy' USING ERRCODE='23514';
 END IF;
 posting_date:=COALESCE(p_date,settled.effective_on);
 IF posting_date NOT BETWEEN settled.effective_on AND CURRENT_DATE
    OR (cfg->>'journal_date_rule'='settlement_date' AND posting_date<>settled.effective_on) THEN
  RAISE EXCEPTION 'expense_correction_period' USING ERRCODE='23514';
 END IF;
 payment_journal:=private.make_expense_correction_journal(request,settled,'expense_payment_return','expense_payment',
  request.payment_id,settled.payment_return_total,posting_date,cfg->>'partial_journal_rounding');
 IF request.mode='recovery' AND recognition='accrual' THEN
  recovery_journal:=private.make_expense_correction_journal(request,settled,'expense_recognition_recovery','expense_recognition',
   expense.id,settled.recognition_return_total,posting_date,cfg->>'partial_journal_rounding');
 END IF;
 RETURN jsonb_build_object('payment_journal_id',payment_journal,'recognition_journal_id',recovery_journal);
END $$;

CREATE FUNCTION private.guard_expense_correction_journal()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF EXISTS(SELECT 1 FROM private.financial_journal_links l WHERE l.journal_id=NEW.reversal_of_id
  AND (l.kind IN ('expense_payment_return','expense_recognition_recovery')
    OR (l.kind IN ('expense_payment','expense_recognition') AND EXISTS(
      SELECT 1 FROM private.expense_payment_corrections c
      JOIN private.expense_correction_steps s ON s.correction_id=c.id AND s.stage='settlement' AND s.action='confirm'
      WHERE (l.kind='expense_payment' AND c.payment_id=l.event_id)
         OR (l.kind='expense_recognition' AND c.expense_id=l.event_id AND c.mode='recovery'))))) THEN
  RAISE EXCEPTION 'expense_correction_original_journal' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER guard_expense_correction_journal BEFORE INSERT ON public.journal_entries FOR EACH ROW
 WHEN (NEW.reversal_of_id IS NOT NULL) EXECUTE FUNCTION private.guard_expense_correction_journal();

CREATE FUNCTION private.guard_expense_replacement_journal()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE correction_id uuid;
BEGIN
 SELECT p.replaces_correction_id INTO correction_id FROM public.expense_payments p WHERE p.id=NEW.event_id;
 IF correction_id IS NOT NULL AND NOT EXISTS(
  SELECT 1 FROM private.financial_journal_links l JOIN public.journal_entries j ON j.id=l.journal_id
  WHERE l.kind='expense_payment_return' AND l.event_id=correction_id AND j.status='posted'
    AND j.entry_date<=(SELECT entry_date FROM public.journal_entries WHERE id=NEW.journal_id)
 ) THEN
  RAISE EXCEPTION 'expense_correction_original_journal' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER guard_expense_replacement_journal BEFORE INSERT ON private.financial_journal_links FOR EACH ROW
 WHEN(NEW.kind='expense_payment') EXECUTE FUNCTION private.guard_expense_replacement_journal();

CREATE FUNCTION private.read_expense_corrections(p_expense uuid,p_payment uuid,p_offset integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE current_actor uuid:=auth.uid(); payment public.expense_payments%ROWTYPE;
BEGIN
 IF NOT private.expense_correction_access('view') THEN RAISE EXCEPTION 'expense_correction_forbidden' USING ERRCODE='42501'; END IF;
 IF p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 100000 THEN
  RAISE EXCEPTION 'expense_correction_invalid' USING ERRCODE='22023';
 END IF;
 SELECT * INTO payment FROM public.expense_payments WHERE id=p_payment AND expense_record_id=p_expense;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_missing' USING ERRCODE='P0002'; END IF;
 RETURN jsonb_build_object(
  'can_request',private.expense_correction_access('request_correction')
    AND EXISTS(SELECT 1 FROM public.expense_payment_decisions WHERE payment_id=p_payment AND decision='confirmed'),
  'corrections',(
   SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id',c.id,'mode',c.mode,'amount',c.amount::text,'reason',c.reason,'reference',c.evidence,
    'requested_at',c.requested_at,'policy_version',p.version,
    'stage',COALESCE(s.action,x.action,d.action,'request'),'decision_reference',d.reference,
    'execution_reference',x.reference,'execution_date',x.effective_on,
    'settlement_reference',s.reference,'settlement_date',s.effective_on,
    'budget_event_id',s.budget_event_id,
    'journals',CASE WHEN public.has_permission('accounting','view') THEN journals.items ELSE NULL END,
    'replacement_total',COALESCE(replacements.amount,0)::numeric(20,2)::text,
    'replacement_confirmed',COALESCE(replacements.confirmed,0)::numeric(20,2)::text,
    'replacement_payments',COALESCE(replacements.items,'[]'::jsonb),
    'can_decide',d.action IS NULL AND c.requested_by<>current_actor AND private.expense_correction_access('decide_correction'),
    'can_record',d.action='approve' AND x.action IS NULL AND d.actor<>current_actor AND private.expense_correction_access('record_correction'),
    'can_confirm',x.action='record' AND s.action IS NULL AND current_actor NOT IN (c.requested_by,d.actor,x.actor)
       AND private.expense_correction_access('confirm_correction'),
    'can_journal',s.action='confirm' AND journals.items IS NULL
       AND public.has_permission('accounting','view') AND public.has_permission('accounting','create'),
    'can_replace',s.action='confirm' AND c.mode='reissue' AND COALESCE(replacements.amount,0)<c.amount
       AND private.expense_correction_access('pay')
    ) ORDER BY c.requested_at DESC,c.id),'[]'::jsonb)
   FROM (SELECT * FROM private.expense_payment_corrections WHERE payment_id=p_payment
         ORDER BY requested_at DESC,id LIMIT 51 OFFSET p_offset)c
   JOIN public.institutional_policy_settings p ON p.id=c.policy_id
   LEFT JOIN private.expense_correction_steps d ON d.correction_id=c.id AND d.stage='decision'
   LEFT JOIN private.expense_correction_steps x ON x.correction_id=c.id AND x.stage='execution'
   LEFT JOIN private.expense_correction_steps s ON s.correction_id=c.id AND s.stage='settlement'
   LEFT JOIN LATERAL(
    SELECT jsonb_agg(jsonb_build_object('id',j.id,'kind',l.kind,'status',j.status,'number',j.entry_number,
      'amount',l.journal_amount::text,'currency',l.journal_currency,'source_journal_id',l.receipt_journal_id) ORDER BY l.kind) items
    FROM private.financial_journal_links l JOIN public.journal_entries j ON j.id=l.journal_id
    WHERE l.event_id=c.id AND l.kind IN ('expense_payment_return','expense_recognition_recovery')
   )journals ON true
   LEFT JOIN LATERAL(
    SELECT sum(r.amount) FILTER(WHERE pd.decision IS DISTINCT FROM 'failed') amount,
     sum(r.amount) FILTER(WHERE pd.decision='confirmed') confirmed,
     jsonb_agg(jsonb_build_object('id',r.id,'reference',r.payment_reference,'status',COALESCE(pd.decision,'pending'),
       'amount',r.amount::text) ORDER BY r.payment_date,r.id) items
    FROM public.expense_payments r LEFT JOIN public.expense_payment_decisions pd ON pd.payment_id=r.id
    WHERE r.replaces_correction_id=c.id
   )replacements ON true
  ));
END $$;

CREATE FUNCTION public.change_expense_correction(p_expense uuid,p_payment uuid,p_action text,p_input jsonb)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.change_expense_correction(p_expense,p_payment,p_action,p_input)
$$;
CREATE FUNCTION public.generate_expense_correction_journals(p_expense uuid,p_payment uuid,p_correction uuid,p_date date DEFAULT NULL)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.generate_expense_correction_journals(p_expense,p_payment,p_correction,p_date)
$$;
CREATE FUNCTION public.read_expense_corrections(p_expense uuid,p_payment uuid,p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT private.read_expense_corrections(p_expense,p_payment,p_offset)
$$;
REVOKE ALL ON FUNCTION private.validate_expense_correction_policy(),private.expense_correction_budget_recovery(uuid,uuid,numeric,date),
 private.expense_correction_access(text),private.guard_expense_correction_journal(),private.guard_expense_replacement_journal(),
 private.make_expense_correction_journal(private.expense_payment_corrections,private.expense_correction_steps,text,text,uuid,numeric,date,text),
 private.change_expense_correction(uuid,uuid,text,jsonb),public.change_expense_correction(uuid,uuid,text,jsonb),
 private.generate_expense_correction_journals(uuid,uuid,uuid,date),public.generate_expense_correction_journals(uuid,uuid,uuid,date),
 private.read_expense_corrections(uuid,uuid,integer),public.read_expense_corrections(uuid,uuid,integer)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.change_expense_correction(uuid,uuid,text,jsonb),public.change_expense_correction(uuid,uuid,text,jsonb),
 private.generate_expense_correction_journals(uuid,uuid,uuid,date),public.generate_expense_correction_journals(uuid,uuid,uuid,date),
 private.read_expense_corrections(uuid,uuid,integer),public.read_expense_corrections(uuid,uuid,integer) TO authenticated;
