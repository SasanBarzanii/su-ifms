-- A receipt is evidence of money already received. Keep legacy rows intact,
-- but do not count movements before their accounting date.
CREATE OR REPLACE FUNCTION private.tuition_payment_net_paid_for_installment(p_installment uuid)
RETURNS numeric LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 WITH payments AS MATERIALIZED (
  SELECT p.id,p.amount FROM public.tuition_payments p
  WHERE p.installment_id=p_installment AND p.payment_date<=CURRENT_DATE
 )
 SELECT COALESCE((SELECT sum(amount) FROM payments),0)
   - COALESCE((SELECT sum(j.amount) FROM payments p JOIN private.tuition_journal_events j ON j.receipt_id=p.id
               WHERE j.event_date<=CURRENT_DATE),0)
$$;
-- Prior granted caller permissions remain unchanged on replaced functions.

-- The approved schedule is the historical classification already pinned by
-- each account. Do not derive financial labels from mutable enrollment data.
CREATE FUNCTION private.protect_assessed_tuition_fee_dimensions()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF ROW(OLD.academic_year,OLD.faculty_name,OLD.department_name,OLD.study_level,OLD.study_mode,OLD.annual_fee,OLD.currency)
    IS DISTINCT FROM ROW(NEW.academic_year,NEW.faculty_name,NEW.department_name,NEW.study_level,NEW.study_mode,NEW.annual_fee,NEW.currency)
    AND EXISTS(SELECT 1 FROM public.student_tuition_accounts a WHERE a.fee_schedule_id=OLD.id) THEN
  RAISE EXCEPTION 'Create an approved fee schedule version instead of changing an assessed schedule.' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.protect_assessed_tuition_fee_dimensions() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER tuition_assessed_fee_dimensions_immutable BEFORE UPDATE ON public.tuition_fee_schedules
 FOR EACH ROW EXECUTE FUNCTION private.protect_assessed_tuition_fee_dimensions();

CREATE OR REPLACE FUNCTION public.record_tuition_payment(
  p_installment uuid,
  p_amount numeric,
  p_date date,
  p_method text,
  p_reference text,
  p_request_id uuid
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  i public.tuition_installments%ROWTYPE;
  v_paid numeric;
  v_adjustments numeric;
  v_due numeric;
  v_id uuid;
  v_receipt text;
  v_existing public.tuition_payments%ROWTYPE;
  v_stored_amount numeric;
  v_method_policy_id uuid;
  v_currency_policy_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition', 'record_payments') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;
  IF p_request_id IS NULL OR p_installment IS NULL OR p_amount IS NULL
     OR p_amount::text IN ('NaN','Infinity','-Infinity')
     OR p_amount <= 0 OR p_amount >= 10000000000000000 OR scale(p_amount)>2 OR p_date IS NULL
     OR p_method IS NULL OR (p_reference IS NOT NULL AND length(p_reference) > 120) THEN
    RAISE EXCEPTION 'Invalid payment' USING ERRCODE = '22023';
  END IF;

  -- Serialize identical keys even if a retry supplies a different installment.
  PERFORM pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(auth.uid()::text || ':' || p_request_id::text, 0));
  SELECT * INTO v_existing FROM public.tuition_payments
  WHERE received_by=auth.uid() AND payment_request_id=p_request_id;
  IF FOUND THEN
    IF v_existing.installment_id IS DISTINCT FROM p_installment
       OR v_existing.amount IS DISTINCT FROM p_amount
       OR v_existing.payment_date IS DISTINCT FROM p_date
       OR v_existing.payment_method IS DISTINCT FROM p_method
       OR v_existing.reference_number IS DISTINCT FROM NULLIF(btrim(p_reference), '') THEN
      RAISE EXCEPTION 'Payment request already used with a different payload' USING ERRCODE='23505';
    END IF;
    RETURN v_existing.id;
  END IF;

  IF p_date>CURRENT_DATE THEN
    RAISE EXCEPTION 'Actual Tuition receipts cannot be dated in the future.' USING ERRCODE='PA003';
  END IF;

  v_method_policy_id := private.tuition_policy_setting_id(p_date);
  IF v_method_policy_id IS NULL
     OR NOT private.tuition_policy_option_allowed(v_method_policy_id, 'payment_methods', p_method) THEN
    RAISE EXCEPTION 'No effective approved Tuition payment-method policy permits this method on the payment date.'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO i FROM public.tuition_installments WHERE id = p_installment FOR UPDATE;
  IF i.id IS NULL THEN
    RAISE EXCEPTION 'Installment not found' USING ERRCODE = 'P0002';
  END IF;

  IF EXISTS(SELECT 1 FROM public.tuition_payments p WHERE p.installment_id=i.id AND p.payment_date>CURRENT_DATE) THEN
    RAISE EXCEPTION 'Review the legacy future-dated receipt before collecting this installment.' USING ERRCODE='PA004';
  END IF;

  SELECT a.currency_policy_setting_id INTO v_currency_policy_id
  FROM public.student_tuition_accounts AS a
  WHERE a.id = i.account_id;

  SELECT private.tuition_payment_net_paid_for_installment(i.id) INTO v_paid;
  v_adjustments := private.tuition_effective_reductions(i.id,p_date);
  IF i.installment_type='increase' AND i.source_adjustment_id IS NULL THEN
    RAISE EXCEPTION 'Verify the source approval of this historical tuition increase before collecting it.' USING ERRCODE='22023';
  END IF;
  v_due := private.tuition_effective_installment_amount(i.id,p_date) - v_paid - v_adjustments;
  IF v_due <= 0 OR p_amount > v_due THEN
    RAISE EXCEPTION 'Payment exceeds outstanding balance' USING ERRCODE = '22023';
  END IF;

  v_receipt := 'SU-TU-' || to_char(p_date, 'YYYYMMDD') || '-'
    || lpad(nextval('public.tuition_receipt_number_seq')::text, 8, '0');
  INSERT INTO public.tuition_payments(
    receipt_number, installment_id, amount, currency, payment_date,
    payment_method, reference_number, received_by,
    currency_policy_setting_id, payment_method_policy_setting_id, payment_request_id
  )
  VALUES (
    v_receipt, i.id, p_amount, i.currency, p_date,
    p_method, NULLIF(btrim(p_reference), ''), auth.uid(),
    v_currency_policy_id, v_method_policy_id, p_request_id
  )
  RETURNING id, amount INTO v_id, v_stored_amount;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_PAYMENT_RECEIVED', 'tuition', 'tuition_payments', v_id,
    'Tuition payment received',
    jsonb_build_object(
      'receipt_number', v_receipt,
      'installment_id', i.id,
      'amount', v_stored_amount::text,
      'payment_request_id', p_request_id,
      'currency', i.currency,
      'currency_policy_setting_id', v_currency_policy_id,
      'payment_date', p_date,
      'method', p_method,
      'payment_method_policy_setting_id', v_method_policy_id
    )
  );
  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.get_tuition_register(p_query text DEFAULT NULL,p_year text DEFAULT NULL,p_mode text DEFAULT NULL,p_status text DEFAULT NULL,p_start date DEFAULT NULL,p_end date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE v_rows jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF (p_query IS NOT NULL AND length(p_query)>80) OR (p_mode IS NOT NULL AND char_length(btrim(p_mode)) NOT BETWEEN 1 AND 60) OR (p_status IS NOT NULL AND p_status NOT IN('unpaid','partial','paid','overdue')) OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid filters' USING ERRCODE='22023';END IF;
 WITH q AS(SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,a.annual_fee::text annual_fee,e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.sequence_no,i.label,i.due_date,private.tuition_effective_installment_amount(i.id,CURRENT_DATE)::text installment_amount,
 i.original_amount::text original_installment_amount,
 (i.installment_type='increase' AND i.source_adjustment_id IS NULL) AS adjustment_link_unresolved,
 EXISTS(SELECT 1 FROM public.tuition_payments p WHERE p.installment_id=i.id AND p.payment_date>CURRENT_DATE) AS future_receipt_needs_review,
 private.tuition_payment_net_paid_for_installment(i.id)::text paid_amount,
 CASE WHEN i.installment_type IN('discount','waiver') THEN '0.00' ELSE (private.tuition_effective_installment_amount(i.id,CURRENT_DATE)-private.tuition_payment_net_paid_for_installment(i.id)-private.tuition_effective_reductions(i.id,CURRENT_DATE))::text END outstanding_amount,
 CASE WHEN private.tuition_effective_installment_amount(i.id,CURRENT_DATE)-private.tuition_effective_reductions(i.id,CURRENT_DATE)<=private.tuition_payment_net_paid_for_installment(i.id) THEN 'paid' WHEN private.tuition_payment_net_paid_for_installment(i.id)>0 THEN 'partial' WHEN i.due_date<CURRENT_DATE THEN 'overdue' ELSE 'unpaid' END installment_status
 FROM public.student_tuition_accounts a JOIN public.students s ON s.id=a.student_id JOIN public.tuition_fee_schedules e ON e.id=a.fee_schedule_id JOIN public.tuition_installments i ON i.account_id=a.id
 WHERE a.status='active' AND (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%') AND (p_year IS NULL OR a.academic_year=p_year) AND (p_mode IS NULL OR e.study_mode=p_mode) AND (p_start IS NULL OR i.due_date>=p_start) AND (p_end IS NULL OR i.due_date<=p_end))
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.due_date DESC,x.student_number,x.sequence_no),'[]'::jsonb) INTO v_rows FROM q x WHERE p_status IS NULL OR x.installment_status=p_status;
 RETURN jsonb_build_object('rows',v_rows,'count',jsonb_array_length(v_rows));
END;$$;

CREATE OR REPLACE FUNCTION public.get_tuition_financial_report_page(
  p_report integer,p_start date,p_end date,p_year text,p_limit integer,p_offset integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('reports','view')
   OR NOT public.has_permission('reports','view_student_finance')
   OR NOT public.has_permission('student_finance','view')
   OR NOT public.has_permission('tuition','view') THEN
  RAISE EXCEPTION 'Report permission denied' USING ERRCODE='42501';
 END IF;
 IF p_report IS NULL OR p_report NOT BETWEEN 15 AND 23 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 500
   OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 1000000
   OR (p_year IS NOT NULL AND p_year !~ '^[0-9]{4}-[0-9]{4}$')
   OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN
  RAISE EXCEPTION 'Invalid report filters' USING ERRCODE='22023';
 END IF;

 -- One consistent snapshot for rows, complete counts, and currency totals.
 WITH base AS MATERIALIZED (
  SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,
    e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.label,i.due_date,
    i.original_amount,i.installment_type,
    (i.installment_type='increase' AND i.source_adjustment_id IS NULL) AS reconciliation_required
  FROM public.student_tuition_accounts a
  JOIN public.students s ON s.id=a.student_id
  JOIN public.tuition_fee_schedules e ON e.id=a.fee_schedule_id
  JOIN public.tuition_installments i ON i.account_id=a.id
  WHERE (a.status='active' OR p_report IN(17,18,23)) AND (p_year IS NULL OR a.academic_year=p_year)
 ), installments AS (
  SELECT b.*,private.tuition_effective_installment_amount(b.installment_id,CURRENT_DATE) effective_amount,
    private.tuition_payment_net_paid_for_installment(b.installment_id) net_paid,
    private.tuition_effective_reductions(b.installment_id,CURRENT_DATE) reductions
  FROM base b WHERE p_report NOT IN(17,18,23)
    AND (p_start IS NULL OR b.due_date>=p_start) AND (p_end IS NULL OR b.due_date<=p_end)
 ), movements AS (
  SELECT b.*,ev.event_id,ev.event_date,ev.reference receipt_number,ev.dimension payment_method,ev.kind,
    CASE WHEN ev.kind='tuition_receipt' THEN ev.amount ELSE -ev.amount END net_paid
  FROM private.tuition_journal_events ev JOIN public.tuition_payments p ON p.id=COALESCE(ev.receipt_id,ev.event_id)
  JOIN base b ON b.installment_id=p.installment_id
  WHERE p_report IN(17,18) AND p.payment_date<=CURRENT_DATE AND ev.event_date<=CURRENT_DATE
    AND (p_start IS NULL OR ev.event_date>=p_start) AND (p_end IS NULL OR ev.event_date<=p_end)
 ), receipts AS (
  SELECT b.*,p.id receipt_id,p.payment_date,p.receipt_number,p.payment_method,p.amount,
    private.tuition_payment_correction_effective_amount(p.id,'refund') refunded,
    private.tuition_payment_correction_effective_amount(p.id,'payment_reversal') reversed,
    EXISTS(SELECT 1 FROM public.tuition_payment_correction_events ev
      WHERE ev.payment_id=p.id AND ev.event_type='receipt_void') voided
  FROM public.tuition_payments p JOIN base b ON b.installment_id=p.installment_id
  WHERE p_report=23
    AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
 ), q AS (
  SELECT i.installment_id row_id,i.student_number,i.full_name,i.academic_year,i.department_name,i.study_mode,
    i.currency,i.label,i.due_date,NULL::text receipt_number,NULL::text payment_method,NULL::text receipt_status,
    CASE WHEN p_report=21 THEN abs(i.original_amount) WHEN p_report=22 THEN i.original_amount ELSE i.effective_amount END assessed,
    i.net_paid collected,
    CASE WHEN i.installment_type IN('discount','waiver') THEN 0 ELSE i.effective_amount-i.net_paid-i.reductions END outstanding,
    NULL::numeric refunded,NULL::numeric reversed,i.reconciliation_required
  FROM installments i
  WHERE (p_report NOT IN(19,20) OR (i.installment_type NOT IN('discount','waiver') AND i.effective_amount-i.net_paid-i.reductions>0))
    AND (p_report<>21 OR i.installment_type IN('discount','waiver'))
    AND (p_report<>22 OR i.installment_type='increase')
  UNION ALL
  SELECT i.event_id,i.student_number,i.full_name,i.academic_year,i.department_name,i.study_mode,i.currency,
    i.label,i.event_date,i.receipt_number,i.payment_method,i.kind,
    NULL,i.net_paid,NULL,NULL,NULL,false
  FROM movements i
  UNION ALL
  SELECT i.receipt_id,i.student_number,i.full_name,i.academic_year,i.department_name,i.study_mode,i.currency,
    i.label,i.payment_date,i.receipt_number,i.payment_method,
    CASE WHEN i.payment_date>CURRENT_DATE THEN 'future_dated' WHEN i.voided THEN 'voided' WHEN i.reversed>0 THEN 'reversed'
      WHEN i.refunded>=i.amount THEN 'refunded' WHEN i.refunded>0 THEN 'partially_refunded' ELSE 'valid' END,
    i.amount,CASE WHEN i.payment_date<=CURRENT_DATE THEN i.amount-i.refunded-i.reversed END,NULL,
    CASE WHEN i.payment_date<=CURRENT_DATE THEN i.refunded END,CASE WHEN i.payment_date<=CURRENT_DATE THEN i.reversed END,false
  FROM receipts i
 ), totals AS (
  SELECT currency,sum(assessed)::text assessed,sum(collected)::text collected,sum(outstanding)::text outstanding
  FROM q GROUP BY currency
 ), page AS (
  SELECT row_id,student_number,full_name,academic_year,department_name,study_mode,currency,label,due_date,
    to_char(due_date,CASE WHEN p_report IN(16,18,20,22) THEN 'YYYY' ELSE 'YYYY-MM' END) period,
    receipt_number,payment_method,receipt_status,COALESCE(assessed,collected)::text installment_amount,
    collected::text paid_amount,outstanding::text outstanding_amount,refunded::text refunded_amount,reversed::text reversed_amount
  FROM q ORDER BY due_date DESC,student_number,row_id LIMIT p_limit OFFSET p_offset
 )
 SELECT jsonb_build_object(
   'rows',COALESCE((SELECT jsonb_agg(to_jsonb(page) ORDER BY due_date DESC,student_number,row_id) FROM page),'[]'::jsonb),
   'count',(SELECT count(*) FROM q),
   'reconciliation_required',EXISTS(SELECT 1 FROM q WHERE reconciliation_required),
   'totals',jsonb_build_object(
      'assessed',CASE WHEN (SELECT count(*) FROM totals)=1 THEN (SELECT assessed FROM totals) END,
      'collected',CASE WHEN (SELECT count(*) FROM totals)=1 THEN (SELECT collected FROM totals) END,
      'outstanding',CASE WHEN (SELECT count(*) FROM totals)=1 THEN (SELECT outstanding FROM totals) END,
      'by_currency',COALESCE((SELECT jsonb_agg(to_jsonb(totals) ORDER BY currency) FROM totals),'[]'::jsonb)))
 INTO result;
 RETURN result;
END;$$;

CREATE OR REPLACE FUNCTION public.get_tuition_receipt(p_payment uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE refunded numeric;reversed numeric;refund_pending boolean;reversal_pending boolean;v_receipt_status text;result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501'; END IF;
 SELECT private.tuition_payment_correction_effective_amount(p_payment,'refund') INTO refunded;
 SELECT private.tuition_payment_correction_effective_amount(p_payment,'payment_reversal') INTO reversed;
 SELECT EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e
  WHERE e.payment_id=p_payment AND e.event_type='refund'
   AND NOT e.predates_settlement_workflow AND private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='settlement_confirmation'
   AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed'))
 INTO refund_pending;
 SELECT EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e
  WHERE e.payment_id=p_payment AND e.event_type='payment_reversal'
   AND NOT e.predates_settlement_workflow AND private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='settlement_confirmation'
   AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed'))
 INTO reversal_pending;
 SELECT CASE WHEN EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='receipt_void') THEN 'voided'
  WHEN reversed>0 THEN 'reversed' WHEN refunded>0 AND refunded>=(SELECT amount FROM public.tuition_payments WHERE id=p_payment) THEN 'refunded'
  WHEN refund_pending AND refunded>0 THEN 'partially_refunded_pending_settlement' WHEN refunded>0 THEN 'partially_refunded' WHEN reversal_pending THEN 'reversal_pending_settlement' WHEN refund_pending THEN 'refund_pending_settlement' ELSE 'valid' END INTO v_receipt_status;
 SELECT jsonb_build_object('receipt_number',p.receipt_number,'payment_id',p.id,'payment_date',p.payment_date,
  'amount',p.amount::text,'currency',p.currency,'payment_method',p.payment_method,'reference_number',p.reference_number,
  'received_by',p.received_by,'student_number',s.student_number,'student_name',s.full_name,'academic_year',a.academic_year,
  'faculty_name',e.faculty_name,'department_name',e.department_name,'study_mode',e.study_mode,
  'installment_label',i.label,'installment_amount',i.original_amount::text,'receipt_status',v_receipt_status,
  'refunded_amount',refunded::text,'reversed_amount',reversed::text,'refund_pending_settlement',refund_pending,'reversal_pending_settlement',reversal_pending,'net_amount',(p.amount-refunded-reversed)::text)
 INTO result
 FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
 JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
 JOIN public.tuition_fee_schedules e ON e.id=a.fee_schedule_id WHERE p.id=p_payment;
 IF result IS NULL THEN RAISE EXCEPTION 'Receipt not found.' USING ERRCODE='P0002'; END IF;
 RETURN result;
END;
$function$;
