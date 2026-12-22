INSERT INTO public.permissions(module,action,description) VALUES
 ('expenses','approve_high','Independently approve expenses at the higher policy level'),
 ('expenses','confirm_payment','Independently confirm or fail recorded payment settlement')
ON CONFLICT (module,action) DO NOTHING;

ALTER TABLE public.expense_records
 ADD COLUMN workflow_policy_id uuid REFERENCES public.institutional_policy_settings(id),
 ADD COLUMN options_policy_id uuid REFERENCES public.institutional_policy_settings(id),
 ADD COLUMN budget_allocation_id uuid REFERENCES private.budget_allocations(id),
 ADD COLUMN budget_expense_event_id uuid REFERENCES private.budget_source_events(id),
 ADD COLUMN net_amount numeric(20,2),
 ADD COLUMN tax_and_fees numeric(20,2);

ALTER TABLE public.expense_payments ADD COLUMN options_policy_id uuid REFERENCES public.institutional_policy_settings(id);

CREATE TABLE public.expense_payment_decisions (
 payment_id uuid PRIMARY KEY REFERENCES public.expense_payments(id),
 decision text NOT NULL CHECK (decision IN ('confirmed','failed')),
 reference text NOT NULL CHECK (length(btrim(reference)) BETWEEN 1 AND 160),
 decided_by uuid NOT NULL REFERENCES auth.users(id),
 decided_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.expense_payment_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_payment_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.expense_payment_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.expense_payment_decisions TO authenticated;
CREATE POLICY expense_payment_decisions_read ON public.expense_payment_decisions FOR SELECT TO authenticated
USING ((SELECT auth.uid()) IS NOT NULL AND public.has_permission('expenses','view'));

CREATE FUNCTION private.validate_expense_workflow()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE options jsonb; currency record; key text; value text;
BEGIN
 options:=NEW.value_text::jsonb;
 IF NEW.value_type<>'json' OR jsonb_typeof(options->'currencies') IS DISTINCT FROM 'object'
    OR options->'currencies'='{}'::jsonb
    OR COALESCE(options->>'recognition','') NOT IN ('cash','accrual')
    OR COALESCE(options->>'rounding','') NOT IN ('exact','round_2')
    OR COALESCE(options->>'invoice_match','') NOT IN ('received','order_optional')
    OR jsonb_typeof(options->'allow_partial_payments') IS DISTINCT FROM 'boolean'
    OR jsonb_typeof(options->'allow_prior_payment_date') IS DISTINCT FROM 'boolean'
    OR jsonb_typeof(options->'require_supporting_document') IS DISTINCT FROM 'boolean'
    OR jsonb_typeof(options->'require_reimbursement_evidence') IS DISTINCT FROM 'boolean' THEN
   RAISE EXCEPTION 'expense_policy_required' USING ERRCODE='23514';
 END IF;
 FOR currency IN SELECT * FROM jsonb_each(options->'currencies') LOOP
   IF NOT EXISTS (SELECT 1 FROM public.currencies WHERE currency_code=currency.key)
      OR NOT currency.value ?& ARRAY['high_approval_from','reimbursement_max','tax_percent','fixed_fee'] THEN
     RAISE EXCEPTION 'expense_policy_required' USING ERRCODE='23514';
   END IF;
   FOREACH key IN ARRAY ARRAY['high_approval_from','reimbursement_max','tax_percent','fixed_fee'] LOOP
     value:=currency.value->>key;
     IF value IS NOT NULL AND value !~ '^[0-9]{1,18}([.][0-9]{1,2})?$' THEN
       RAISE EXCEPTION 'expense_policy_required' USING ERRCODE='23514';
     END IF;
   END LOOP;
   IF currency.value->>'tax_percent' IS NULL OR (currency.value->>'tax_percent')::numeric>100
      OR currency.value->>'fixed_fee' IS NULL THEN
     RAISE EXCEPTION 'expense_policy_required' USING ERRCODE='23514';
   END IF;
 END LOOP;
 RETURN NEW;
END
$$;
CREATE TRIGGER validate_expense_workflow BEFORE INSERT OR UPDATE OF status ON public.institutional_policy_settings
FOR EACH ROW WHEN (NEW.setting_key='expenses.workflow' AND NEW.status='active')
EXECUTE FUNCTION private.validate_expense_workflow();

CREATE FUNCTION private.expense_workflow_policy(p_date date,p_key text)
RETURNS public.institutional_policy_settings LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT s FROM public.institutional_policy_settings s
 WHERE s.setting_key=p_key AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
   AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

-- Preserve existing expense creation and approval entry points; enforce policy on their actual transitions.
CREATE FUNCTION private.enforce_expense_workflow()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 policy public.institutional_policy_settings%ROWTYPE;
 catalogue public.institutional_policy_settings%ROWTYPE;
 config jsonb;
 rule jsonb;
 gross numeric;
 fees numeric;
 threshold numeric;
 order_row public.purchase_orders%ROWTYPE;
 order_configuration jsonb;
 received_total numeric;
 previously_approved numeric;
BEGIN
 IF NEW.status=OLD.status OR NEW.status NOT IN ('submitted','approved') THEN RETURN NEW; END IF;
 IF NEW.status='submitted' THEN
   policy:=private.expense_workflow_policy(NEW.expense_date,'expenses.workflow');
   catalogue:=private.expense_workflow_policy(NEW.expense_date,'expenses.options');
   config:=policy.value_text::jsonb;
   rule:=config->'currencies'->NEW.currency_code;
   IF policy.id IS NULL OR catalogue.id IS NULL OR rule IS NULL
     OR NOT private.expense_policy_option_allowed('categories',NEW.category,NEW.expense_date)
     OR NOT private.expense_policy_option_allowed('currencies',NEW.currency_code,NEW.expense_date) THEN
     RAISE EXCEPTION 'expense_policy_required' USING ERRCODE='23514';
   END IF;
   IF NEW.expense_date>CURRENT_DATE THEN RAISE EXCEPTION 'expense_date_invalid' USING ERRCODE='23514'; END IF;
   IF (config->>'require_supporting_document'='true' OR
        (NEW.expense_type='reimbursement' AND config->>'require_reimbursement_evidence'='true'))
      AND NULLIF(btrim(NEW.supporting_reference),'') IS NULL THEN
     RAISE EXCEPTION 'expense_evidence_required' USING ERRCODE='23514';
   END IF;
   NEW.net_amount:=COALESCE(OLD.net_amount,OLD.amount);
   fees:=NEW.net_amount*(rule->>'tax_percent')::numeric/100+(rule->>'fixed_fee')::numeric;
   IF config->>'rounding'='round_2' THEN fees:=round(fees,2);
   ELSIF fees<>trunc(fees,2) THEN RAISE EXCEPTION 'expense_precision' USING ERRCODE='23514'; END IF;
   gross:=NEW.net_amount+fees;
   IF gross>=1000000000000000000 THEN RAISE EXCEPTION 'expense_precision' USING ERRCODE='23514'; END IF;
   IF NEW.expense_type='reimbursement' AND rule->>'reimbursement_max' IS NOT NULL
      AND gross>(rule->>'reimbursement_max')::numeric THEN
     RAISE EXCEPTION 'expense_reimbursement_limit' USING ERRCODE='23514';
   END IF;
   IF NEW.expense_type='supplier_invoice' AND config->>'invoice_match'='received' AND NEW.purchase_order_id IS NULL THEN
     RAISE EXCEPTION 'expense_receipt_match' USING ERRCODE='23514';
   END IF;
   NEW.tax_and_fees:=fees;
   NEW.amount:=gross;
   NEW.workflow_policy_id:=policy.id;
   NEW.options_policy_id:=catalogue.id;
   RETURN NEW;
 END IF;

 SELECT * INTO policy FROM public.institutional_policy_settings WHERE id=OLD.workflow_policy_id;
 config:=policy.value_text::jsonb;
 rule:=config->'currencies'->NEW.currency_code;
 IF policy.id IS NULL OR rule IS NULL OR OLD.options_policy_id IS NULL THEN
   RAISE EXCEPTION 'expense_policy_required' USING ERRCODE='23514';
 END IF;
 IF actor IN (OLD.created_by,OLD.submitted_by) THEN RAISE EXCEPTION 'expense_independent' USING ERRCODE='42501'; END IF;
 threshold:=(rule->>'high_approval_from')::numeric;
 IF threshold IS NOT NULL AND OLD.amount>=threshold AND NOT public.has_permission('expenses','approve_high') THEN
   RAISE EXCEPTION 'expense_approval_level' USING ERRCODE='42501';
 END IF;

 IF OLD.purchase_order_id IS NOT NULL THEN
   SELECT * INTO order_row FROM public.purchase_orders WHERE id=OLD.purchase_order_id FOR UPDATE;
   IF order_row.status NOT IN ('approved','completed') OR order_row.workflow_policy_id IS NULL
      OR OLD.expense_type<>'supplier_invoice' OR order_row.supplier_id IS DISTINCT FROM OLD.supplier_id
      OR order_row.currency_code<>OLD.currency_code OR OLD.expense_date<order_row.order_date THEN
     RAISE EXCEPTION 'expense_receipt_match' USING ERRCODE='23514';
   END IF;
   SELECT value_text::jsonb INTO order_configuration FROM public.institutional_policy_settings WHERE id=order_row.workflow_policy_id;
   SELECT COALESCE(sum(
     CASE WHEN r.quantity=l.quantity THEN l.gross_amount
          WHEN order_configuration->>'rounding'='round_2' THEN trunc(l.gross_amount*r.quantity/l.quantity,2)
          ELSE l.gross_amount*r.quantity/l.quantity END),0)
   INTO received_total FROM private.purchase_order_lines l
   JOIN LATERAL (
     SELECT COALESCE(sum(rl.quantity),0) AS quantity
     FROM private.purchase_receipt_lines rl JOIN private.purchase_receipts rh ON rh.id=rl.receipt_id
     WHERE rl.order_line_id=l.id AND rh.received_on<=CURRENT_DATE
   ) r ON true WHERE l.order_id=order_row.id;
   SELECT COALESCE(sum(amount),0) INTO previously_approved FROM public.expense_records
   WHERE purchase_order_id=order_row.id AND status='approved' AND id<>OLD.id;
   IF OLD.amount+previously_approved>received_total THEN RAISE EXCEPTION 'expense_receipt_match' USING ERRCODE='23514'; END IF;
   IF order_row.budget_commitment_id IS NOT NULL THEN
     IF OLD.budget_allocation_id IS NOT NULL AND OLD.budget_allocation_id<>order_row.budget_allocation_id THEN
       RAISE EXCEPTION 'budget_dimensions' USING ERRCODE='23514';
     END IF;
     NEW.budget_allocation_id:=order_row.budget_allocation_id;
     NEW.budget_expense_event_id:=private.record_budget_source_event('expense',OLD.id,'spend',order_row.budget_allocation_id,
       order_row.budget_commitment_id,OLD.currency_code,OLD.amount,CURRENT_DATE);
   ELSE
     NEW.budget_expense_event_id:=private.record_budget_source_event('expense',OLD.id,'spend_direct',OLD.budget_allocation_id,
       NULL,OLD.currency_code,OLD.amount,OLD.expense_date);
   END IF;
 ELSE
   NEW.budget_expense_event_id:=private.record_budget_source_event('expense',OLD.id,'spend_direct',OLD.budget_allocation_id,
     NULL,OLD.currency_code,OLD.amount,OLD.expense_date);
 END IF;
 RETURN NEW;
END
$$;
CREATE INDEX expense_records_approved_po_idx ON public.expense_records(purchase_order_id) WHERE status='approved';
CREATE TRIGGER enforce_expense_workflow BEFORE UPDATE OF status ON public.expense_records
FOR EACH ROW EXECUTE FUNCTION private.enforce_expense_workflow();

CREATE FUNCTION private.set_expense_budget_allocation(p_id uuid,p_allocation uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('expenses','create') THEN
   RAISE EXCEPTION 'expense_forbidden' USING ERRCODE='42501';
 END IF;
 UPDATE public.expense_records SET budget_allocation_id=p_allocation
 WHERE id=p_id AND status='draft' AND created_by=auth.uid();
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_forbidden' USING ERRCODE='42501'; END IF;
 RETURN p_id;
END
$$;
CREATE FUNCTION public.create_configured_expense_record(
 p_reference_number text,p_expense_type text,p_category text,p_description text,p_expense_date date,p_due_date date,
 p_amount numeric,p_currency_code text,p_supplier_id uuid,p_purchase_order_id uuid,p_supplier_invoice_number text,
 p_supporting_reference text,p_budget_allocation uuid
) RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.set_expense_budget_allocation(public.create_expense_record(p_reference_number,p_expense_type,p_category,
   p_description,p_expense_date,p_due_date,p_amount,p_currency_code,p_supplier_id,p_purchase_order_id,
   p_supplier_invoice_number,p_supporting_reference),p_budget_allocation)
$$;

CREATE OR REPLACE FUNCTION public.record_expense_payment(
 p_expense_record_id uuid,p_amount numeric,p_currency_code text,p_payment_date date,p_payment_method text,
 p_payment_reference text,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 job public.expense_records%ROWTYPE;
 payment public.expense_payments%ROWTYPE;
 options public.institutional_policy_settings%ROWTYPE;
 config jsonb;
 paid numeric;
 result uuid;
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
      AND payment.payment_method=btrim(p_payment_method) AND payment.notes IS NOT DISTINCT FROM NULLIF(btrim(p_notes),'') THEN RETURN payment.id; END IF;
   RAISE EXCEPTION 'expense_payment_duplicate' USING ERRCODE='23505';
 END IF;
 SELECT s.value_text::jsonb INTO config FROM public.institutional_policy_settings s WHERE s.id=job.workflow_policy_id;
 options:=private.expense_workflow_policy(p_payment_date,'expenses.options');
 IF config IS NULL OR options.id IS NULL THEN RAISE EXCEPTION 'expense_policy_required' USING ERRCODE='23514'; END IF;
 IF p_payment_date<job.approved_at::date AND config->>'allow_prior_payment_date' IS DISTINCT FROM 'true' THEN
   RAISE EXCEPTION 'expense_payment_invalid' USING ERRCODE='22023';
 END IF;
 SELECT COALESCE(sum(p.amount),0) INTO paid FROM public.expense_payments p
 LEFT JOIN public.expense_payment_decisions d ON d.payment_id=p.id
 WHERE p.expense_record_id=job.id AND d.decision IS DISTINCT FROM 'failed';
 IF paid+p_amount>job.amount OR (config->>'allow_partial_payments' IS DISTINCT FROM 'true' AND paid+p_amount<>job.amount) THEN
   RAISE EXCEPTION 'expense_payment_balance' USING ERRCODE='22023';
 END IF;
 INSERT INTO public.expense_payments(expense_record_id,amount,currency_code,payment_date,payment_method,payment_reference,notes,
   recorded_by,options_policy_id)
 VALUES(job.id,p_amount,p_currency_code,p_payment_date,btrim(p_payment_method),btrim(p_payment_reference),
   NULLIF(btrim(p_notes),''),actor,options.id) RETURNING id INTO result;
 RETURN result;
END
$$;

CREATE FUNCTION private.decide_expense_payment(p_expense uuid,p_payment uuid,p_decision text,p_reference text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid:=auth.uid(); payment public.expense_payments%ROWTYPE; existing public.expense_payment_decisions%ROWTYPE;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('expenses','view') OR NOT public.has_permission('expenses','confirm_payment') THEN
   RAISE EXCEPTION 'expense_forbidden' USING ERRCODE='42501';
 END IF;
 IF COALESCE(p_decision,'') NOT IN ('confirmed','failed') OR NULLIF(btrim(p_reference),'') IS NULL OR length(p_reference)>160 THEN
   RAISE EXCEPTION 'expense_payment_invalid' USING ERRCODE='22023';
 END IF;
 PERFORM 1 FROM public.expense_records WHERE id=p_expense AND status='approved' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_missing' USING ERRCODE='P0002'; END IF;
 SELECT * INTO payment FROM public.expense_payments WHERE expense_record_id=p_expense AND id=p_payment;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_missing' USING ERRCODE='P0002'; END IF;
 IF actor=payment.recorded_by THEN RAISE EXCEPTION 'expense_independent' USING ERRCODE='42501'; END IF;
 SELECT * INTO existing FROM public.expense_payment_decisions WHERE payment_id=p_payment;
 IF FOUND THEN
   IF existing.decision=p_decision AND existing.decided_by=actor AND existing.reference=btrim(p_reference) THEN RETURN p_payment; END IF;
   RAISE EXCEPTION 'expense_payment_duplicate' USING ERRCODE='23505';
 END IF;
 INSERT INTO public.expense_payment_decisions(payment_id,decision,reference,decided_by)
 VALUES(p_payment,p_decision,btrim(p_reference),actor);
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,'payment_'||p_decision,'expenses','expense_payments',p_payment,'Decided expense payment settlement.',
   jsonb_build_object('expense_id',p_expense,'reference',btrim(p_reference),'policy_id',payment.options_policy_id));
 RETURN p_payment;
END
$$;
CREATE FUNCTION public.decide_expense_payment(p_expense uuid,p_payment uuid,p_decision text,p_reference text)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.decide_expense_payment(p_expense,p_payment,p_decision,p_reference)
$$;

CREATE OR REPLACE VIEW private.expense_journal_events AS
SELECT 'expense_recognition'::text AS kind, e.id AS event_id, e.expense_date AS event_date,
 e.currency_code::text AS currency,e.amount::numeric,e.category AS dimension,e.reference_number::text AS reference,NULL::uuid AS receipt_id
FROM public.expense_records e
JOIN public.institutional_policy_settings s ON s.id=e.workflow_policy_id AND s.value_text::jsonb->>'recognition'='accrual'
WHERE e.status='approved'
UNION ALL
SELECT 'expense_payment', p.id, p.payment_date,p.currency_code,p.amount,p.payment_method,e.reference_number,NULL::uuid
FROM public.expense_payments p JOIN public.expense_payment_decisions d ON d.payment_id=p.id AND d.decision='confirmed'
JOIN public.expense_records e ON e.id=p.expense_record_id
WHERE e.workflow_policy_id IS NOT NULL;

CREATE FUNCTION private.link_expense_payment_parent()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE parent_id uuid; basis text;
BEGIN
 SELECT e.id,s.value_text::jsonb->>'recognition' INTO parent_id,basis
 FROM public.expense_payments p JOIN public.expense_records e ON e.id=p.expense_record_id
 JOIN public.institutional_policy_settings s ON s.id=e.workflow_policy_id WHERE p.id=NEW.event_id;
 IF basis='accrual' THEN
   SELECT j.id INTO NEW.receipt_journal_id FROM private.financial_journal_links l JOIN public.journal_entries j ON j.id=l.journal_id
   WHERE l.kind='expense_recognition' AND l.event_id=parent_id AND j.status='posted' FOR UPDATE OF j;
   IF NEW.receipt_journal_id IS NULL
     OR EXISTS (SELECT 1 FROM public.journal_entries WHERE reversal_of_id=NEW.receipt_journal_id) THEN
     RAISE EXCEPTION 'source_original_required' USING ERRCODE='23514';
   END IF;
 END IF;
 RETURN NEW;
END
$$;
CREATE TRIGGER link_expense_payment_parent BEFORE INSERT ON private.financial_journal_links
FOR EACH ROW WHEN (NEW.kind='expense_payment') EXECUTE FUNCTION private.link_expense_payment_parent();

REVOKE ALL ON FUNCTION private.validate_expense_workflow(),private.expense_workflow_policy(date,text),
 private.enforce_expense_workflow(),private.link_expense_payment_parent() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.set_expense_budget_allocation(uuid,uuid),private.decide_expense_payment(uuid,uuid,text,text),
 public.decide_expense_payment(uuid,uuid,text,text),
 public.create_configured_expense_record(text,text,text,text,date,date,numeric,text,uuid,uuid,text,text,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.set_expense_budget_allocation(uuid,uuid),private.decide_expense_payment(uuid,uuid,text,text),
 public.decide_expense_payment(uuid,uuid,text,text),
 public.create_configured_expense_record(text,text,text,text,date,date,numeric,text,uuid,uuid,text,text,uuid) TO authenticated;
