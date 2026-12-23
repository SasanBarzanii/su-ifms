-- A legacy receipt dated after it was recorded is evidence requiring an
-- independent review, not cash already received. The original row is immutable.
-- UTC dates match receipt date input and prevent session time zones changing holds.
CREATE TABLE private.tuition_receipt_evidence_reviews (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 payment_id uuid NOT NULL REFERENCES public.tuition_payments(id) ON DELETE RESTRICT,
 evidence_reference text NOT NULL CHECK(length(btrim(evidence_reference)) BETWEEN 1 AND 1024),
 reason text NOT NULL CHECK(length(btrim(reason)) BETWEEN 5 AND 1000),
 requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 requested_at timestamptz NOT NULL DEFAULT now(),
 status text NOT NULL DEFAULT 'pending' CHECK(status IN('pending','approved','rejected')),
 reviewed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 reviewed_at timestamptz,
 decision_reference text CHECK(length(btrim(decision_reference)) BETWEEN 1 AND 1024),
 CHECK((status='pending' AND reviewed_by IS NULL AND reviewed_at IS NULL AND decision_reference IS NULL)
   OR (status IN('approved','rejected') AND reviewed_by IS NOT NULL AND reviewed_by<>requested_by
      AND reviewed_at IS NOT NULL AND decision_reference IS NOT NULL))
);
ALTER TABLE private.tuition_receipt_evidence_reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.tuition_receipt_evidence_reviews FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.tuition_receipt_evidence_reviews FROM PUBLIC,anon,authenticated,service_role;
CREATE UNIQUE INDEX tuition_receipt_one_open_evidence_review
 ON private.tuition_receipt_evidence_reviews(payment_id) WHERE status IN('pending','approved');
CREATE INDEX tuition_receipt_evidence_review_history
 ON private.tuition_receipt_evidence_reviews(payment_id,requested_at DESC,id);

CREATE FUNCTION private.tuition_receipt_requires_review(p_payment uuid,p_date date,p_created timestamptz)
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT p_date>(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date
 OR (p_date>(p_created AT TIME ZONE 'UTC')::date AND NOT EXISTS(
    SELECT 1 FROM private.tuition_receipt_evidence_reviews r
    WHERE r.payment_id=p_payment AND r.status='approved'))
$$;
REVOKE ALL ON FUNCTION private.tuition_receipt_requires_review(uuid,date,timestamptz) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.request_tuition_receipt_evidence_review(p_payment uuid,p_evidence_reference text,p_reason text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE i uuid; p public.tuition_payments%ROWTYPE; review_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','request_payment_corrections')
 OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN
  RAISE EXCEPTION 'Tuition evidence review permission denied.' USING ERRCODE='42501';
 END IF;
 IF p_payment IS NULL OR p_evidence_reference IS NULL OR length(btrim(p_evidence_reference)) NOT BETWEEN 1 AND 1024
 OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 5 AND 1000 THEN
  RAISE EXCEPTION 'Document the actual payment evidence and review reason.' USING ERRCODE='22023';END IF;
 SELECT installment_id INTO i FROM public.tuition_payments WHERE id=p_payment;
 IF i IS NULL THEN RAISE EXCEPTION 'Original receipt not found.' USING ERRCODE='P0002';END IF;
 PERFORM 1 FROM public.tuition_installments WHERE id=i FOR UPDATE;
 SELECT * INTO p FROM public.tuition_payments WHERE id=p_payment FOR UPDATE;
 IF NOT private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at)
 OR p.payment_date>(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date THEN
  RAISE EXCEPTION 'Evidence review is available only for unresolved receipts on or after the recorded payment date.' USING ERRCODE='22023';END IF;
 INSERT INTO private.tuition_receipt_evidence_reviews(payment_id,evidence_reference,reason,requested_by)
 VALUES(p.id,btrim(p_evidence_reference),btrim(p_reason),auth.uid()) RETURNING id INTO review_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'TUITION_RECEIPT_EVIDENCE_REVIEW_REQUESTED','tuition','tuition_receipt_evidence_reviews',review_id,
 'Requested independent review of legacy receipt evidence',jsonb_build_object('payment_id',p.id,'payment_date',p.payment_date,'evidence_reference',btrim(p_evidence_reference)));
 RETURN review_id;
END $$;
REVOKE ALL ON FUNCTION public.request_tuition_receipt_evidence_review(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.request_tuition_receipt_evidence_review(uuid,text,text) TO authenticated;

CREATE FUNCTION public.decide_tuition_receipt_evidence_review(p_review uuid,p_decision text,p_decision_reference text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE p public.tuition_payments%ROWTYPE; r private.tuition_receipt_evidence_reviews%ROWTYPE; i uuid; assessment jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','approve_payment_corrections')
 OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN
  RAISE EXCEPTION 'Tuition evidence decision permission denied.' USING ERRCODE='42501';END IF;
 IF p_review IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected')
 OR p_decision_reference IS NULL OR length(btrim(p_decision_reference)) NOT BETWEEN 1 AND 1024 THEN
  RAISE EXCEPTION 'Review decision and documentary reference required.' USING ERRCODE='22023';END IF;
 SELECT pmt.installment_id INTO i FROM private.tuition_receipt_evidence_reviews evidence
 JOIN public.tuition_payments pmt ON pmt.id=evidence.payment_id WHERE evidence.id=p_review;
 IF i IS NULL THEN RAISE EXCEPTION 'Review not found.' USING ERRCODE='P0002';END IF;
 PERFORM 1 FROM public.tuition_installments WHERE id=i FOR UPDATE;
 SELECT * INTO r FROM private.tuition_receipt_evidence_reviews WHERE id=p_review FOR UPDATE;
 SELECT * INTO p FROM public.tuition_payments WHERE id=r.payment_id FOR UPDATE;
 IF r.requested_by=auth.uid() OR p.received_by=auth.uid() THEN
  RAISE EXCEPTION 'The original recorder and review requester cannot decide the evidence review.' USING ERRCODE='42501';END IF;
 IF r.status<>'pending' THEN RAISE EXCEPTION 'Evidence review already decided.' USING ERRCODE='22023';END IF;
 IF NOT private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at)
 OR p.payment_date>(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date THEN
  RAISE EXCEPTION 'Recorded payment evidence is not ready for verification.' USING ERRCODE='22023';END IF;
 IF p_decision='approved' THEN
  assessment:=private.tuition_receipt_review_assessment(p.id);
  IF assessment IS NULL OR assessment->>'issue' IS NOT NULL THEN
   RAISE EXCEPTION 'Held receipt cannot be recognized until its financial balance and correction evidence are reconciled.' USING ERRCODE='PA005';
  END IF;
 END IF;
 UPDATE private.tuition_receipt_evidence_reviews SET status=p_decision,reviewed_by=auth.uid(),reviewed_at=now(),
 decision_reference=btrim(p_decision_reference) WHERE id=p_review;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),CASE p_decision WHEN 'approved' THEN 'TUITION_RECEIPT_EVIDENCE_REVIEW_APPROVED' ELSE 'TUITION_RECEIPT_EVIDENCE_REVIEW_REJECTED' END,
 'tuition','tuition_receipt_evidence_reviews',p_review,'Independently decided legacy receipt evidence review',
 jsonb_build_object('payment_id',p.id,'payment_date',p.payment_date,'decision_reference',btrim(p_decision_reference)));
END $$;
REVOKE ALL ON FUNCTION public.decide_tuition_receipt_evidence_review(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.decide_tuition_receipt_evidence_review(uuid,text,text) TO authenticated;

-- Keep all source evidence in a private recorded-events view. Financial recognition
-- uses only the approved, actual-date subset. Held source rows are available to
-- reconciliation explicitly as evidence rather than accounting movements.
CREATE VIEW private.tuition_recorded_journal_events AS
SELECT 'tuition_receipt'::text AS kind, p.id AS event_id, p.payment_date AS event_date,
 p.currency::text AS currency,p.amount,p.payment_method::text AS dimension,
 p.receipt_number::text AS reference,NULL::uuid AS receipt_id
FROM public.tuition_payments p
UNION ALL
SELECT CASE e.event_type WHEN 'refund' THEN 'tuition_refund' ELSE 'tuition_reversal' END,e.id,
 CASE WHEN e.predates_settlement_workflow OR private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='approval'
 THEN e.event_date ELSE (s.event_at AT TIME ZONE 'UTC')::date END,e.currency,e.amount,
 COALESCE(e.refund_method,p.payment_method),p.receipt_number,p.id
FROM public.tuition_payment_correction_events e
JOIN public.tuition_payments p ON p.id=e.payment_id
LEFT JOIN public.tuition_payment_correction_settlement_events s ON s.correction_event_id=e.id AND s.action='settlement_confirmed'
WHERE e.event_type IN('refund','payment_reversal')
 AND (e.predates_settlement_workflow OR s.id IS NOT NULL OR private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='approval');
REVOKE ALL ON private.tuition_recorded_journal_events FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE VIEW private.tuition_journal_events AS
SELECT e.* FROM private.tuition_recorded_journal_events e
JOIN public.tuition_payments p ON p.id=COALESCE(e.receipt_id,e.event_id)
WHERE e.event_date<=(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date
 AND NOT private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at);

CREATE VIEW private.tuition_held_journal_events AS
SELECT e.* FROM private.tuition_recorded_journal_events e
JOIN public.tuition_payments p ON p.id=COALESCE(e.receipt_id,e.event_id)
WHERE e.event_date>(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date
 OR private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at);
REVOKE ALL ON private.tuition_held_journal_events FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_payment_correction_effective_amount(p_payment uuid,p_type text)
RETURNS numeric LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT COALESCE(sum(e.amount),0) FROM private.tuition_journal_events e
 WHERE e.receipt_id=p_payment AND e.kind=CASE p_type WHEN 'refund' THEN 'tuition_refund' WHEN 'payment_reversal' THEN 'tuition_reversal' END
$$;

-- Only trusted, independently permission-checked mutation callers use this
-- unrestricted helper. The read helper below refuses direct unauthorized use.
CREATE FUNCTION private.tuition_calculate_net_paid_for_installment(p_installment uuid)
RETURNS numeric LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT COALESCE(sum(CASE WHEN e.kind='tuition_receipt' THEN e.amount ELSE -e.amount END),0)
 FROM private.tuition_journal_events e JOIN public.tuition_payments p ON p.id=COALESCE(e.receipt_id,e.event_id)
 WHERE p.installment_id=p_installment
$$;
REVOKE ALL ON FUNCTION private.tuition_calculate_net_paid_for_installment(uuid) FROM PUBLIC,anon,authenticated,service_role;
-- Validate the candidate recognition against the current, already-recognized
-- installment and all prior effective financial correction evidence. The
-- approval transaction holds the installment lock through this assessment.
CREATE FUNCTION private.tuition_receipt_review_assessment(p_payment uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE p public.tuition_payments%ROWTYPE; i public.tuition_installments%ROWTYPE; on_date date:=(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date;
 correction_total numeric; reversal_count bigint; refund_count bigint; bad_evidence boolean;
 candidate numeric; available numeric; issue text;
BEGIN
 SELECT * INTO p FROM public.tuition_payments WHERE id=p_payment;
 IF p.id IS NULL THEN RETURN NULL;END IF;
 SELECT * INTO i FROM public.tuition_installments WHERE id=p.installment_id;
 SELECT COALESCE(sum(e.amount),0),count(*) FILTER(WHERE e.kind='tuition_reversal'),
  count(*) FILTER(WHERE e.kind='tuition_refund'),
  COALESCE(bool_or(e.event_date<p.payment_date OR e.event_date>on_date OR e.currency<>p.currency
    OR e.amount<=0 OR (e.kind='tuition_reversal' AND e.amount<>p.amount)),false)
 INTO correction_total,reversal_count,refund_count,bad_evidence
 FROM private.tuition_recorded_journal_events e WHERE e.receipt_id=p.id;
 candidate:=p.amount-correction_total;
 available:=private.tuition_effective_installment_amount(i.id,on_date)
  -private.tuition_effective_reductions(i.id,on_date)-private.tuition_calculate_net_paid_for_installment(i.id);
 IF p.payment_date>on_date THEN issue:='future_payment_date';
 ELSIF i.id IS NULL OR i.installment_type IN('discount','waiver') OR (i.installment_type='increase' AND i.source_adjustment_id IS NULL) THEN
  issue:='unresolved_installment';
 ELSIF bad_evidence OR reversal_count>1 OR (reversal_count>0 AND refund_count>0) OR candidate<0 THEN
  issue:='correction_anomaly';
 ELSIF available IS NULL OR available<0 OR candidate>available THEN issue:='overpayment';
 END IF;
 RETURN jsonb_build_object('candidate_net',candidate::text,'available',available::text,'issue',issue);
END $$;
REVOKE ALL ON FUNCTION private.tuition_receipt_review_assessment(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_payment_net_paid_for_installment(p_installment uuid)
RETURNS numeric LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN
  RAISE EXCEPTION 'Tuition and student finance permissions are required.' USING ERRCODE='42501';END IF;
 RETURN private.tuition_calculate_net_paid_for_installment(p_installment);
END $$;

-- An unresolved receipt must never authorize a cash refund, reversal or a new
-- positive settlement. Cancellation/rejection and receipt-document-only voids
-- remain available through the existing approved correction workflow.
CREATE FUNCTION private.guard_unverified_tuition_receipt_correction()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE payment uuid; p public.tuition_payments%ROWTYPE;
BEGIN
 IF TG_TABLE_NAME='tuition_payment_correction_requests' THEN
  IF NEW.request_type NOT IN('refund','payment_reversal') THEN RETURN NEW;END IF;
  payment:=NEW.payment_id;
 ELSIF TG_TABLE_NAME='tuition_payment_correction_events' THEN
  IF NEW.event_type NOT IN('refund','payment_reversal') THEN RETURN NEW;END IF;
  payment:=NEW.payment_id;
 ELSE
  IF NEW.action='settlement_failed' THEN RETURN NEW;END IF;
  SELECT e.payment_id INTO payment FROM public.tuition_payment_correction_events e WHERE e.id=NEW.correction_event_id AND e.event_type IN('refund','payment_reversal');
 END IF;
 SELECT * INTO p FROM public.tuition_payments WHERE id=payment;
 IF p.id IS NOT NULL AND private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at) THEN
  RAISE EXCEPTION 'Independently verify the unresolved receipt evidence before a financial correction.' USING ERRCODE='PA004';END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.guard_unverified_tuition_receipt_correction() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER tuition_correction_requires_receipt_evidence BEFORE INSERT ON public.tuition_payment_correction_requests
FOR EACH ROW EXECUTE FUNCTION private.guard_unverified_tuition_receipt_correction();
CREATE TRIGGER tuition_correction_requires_receipt_evidence BEFORE INSERT ON public.tuition_payment_correction_events
FOR EACH ROW EXECUTE FUNCTION private.guard_unverified_tuition_receipt_correction();
CREATE TRIGGER tuition_settlement_requires_receipt_evidence BEFORE INSERT ON public.tuition_payment_correction_settlement_events
FOR EACH ROW EXECUTE FUNCTION private.guard_unverified_tuition_receipt_correction();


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

  IF p_date>(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date THEN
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

  IF EXISTS(SELECT 1 FROM public.tuition_payments p WHERE p.installment_id=i.id AND private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at)) THEN
    RAISE EXCEPTION 'Review the legacy future-dated receipt before collecting this installment.' USING ERRCODE='PA004';
  END IF;

  SELECT a.currency_policy_setting_id INTO v_currency_policy_id
  FROM public.student_tuition_accounts AS a
  WHERE a.id = i.account_id;

  SELECT private.tuition_calculate_net_paid_for_installment(i.id) INTO v_paid;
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
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_rows jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF (p_query IS NOT NULL AND length(p_query)>80) OR (p_mode IS NOT NULL AND char_length(btrim(p_mode)) NOT BETWEEN 1 AND 60) OR (p_status IS NOT NULL AND p_status NOT IN('unpaid','partial','paid','overdue')) OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid filters' USING ERRCODE='22023';END IF;
 WITH q AS(SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,a.annual_fee::text annual_fee,e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.sequence_no,i.label,i.due_date,private.tuition_effective_installment_amount(i.id,CURRENT_DATE)::text installment_amount,
 i.original_amount::text original_installment_amount,
 (i.installment_type='increase' AND i.source_adjustment_id IS NULL) AS adjustment_link_unresolved,
 EXISTS(SELECT 1 FROM public.tuition_payments p WHERE p.installment_id=i.id AND private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at)) AS future_receipt_needs_review,
 private.tuition_payment_net_paid_for_installment(i.id)::text paid_amount,
 CASE WHEN i.installment_type IN('discount','waiver') THEN '0.00' ELSE (private.tuition_effective_installment_amount(i.id,CURRENT_DATE)-private.tuition_payment_net_paid_for_installment(i.id)-private.tuition_effective_reductions(i.id,CURRENT_DATE))::text END outstanding_amount,
 CASE WHEN private.tuition_effective_installment_amount(i.id,CURRENT_DATE)-private.tuition_effective_reductions(i.id,CURRENT_DATE)<=private.tuition_payment_net_paid_for_installment(i.id) THEN 'paid' WHEN private.tuition_payment_net_paid_for_installment(i.id)>0 THEN 'partial' WHEN i.due_date<CURRENT_DATE THEN 'overdue' ELSE 'unpaid' END installment_status
 FROM public.student_tuition_accounts a JOIN public.students s ON s.id=a.student_id JOIN public.tuition_fee_schedules e ON e.id=a.fee_schedule_id JOIN public.tuition_installments i ON i.account_id=a.id
 WHERE a.status='active' AND (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%') AND (p_year IS NULL OR a.academic_year=p_year) AND (p_mode IS NULL OR e.study_mode=p_mode) AND (p_start IS NULL OR i.due_date>=p_start) AND (p_end IS NULL OR i.due_date<=p_end))
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.due_date DESC,x.student_number,x.sequence_no),'[]'::jsonb) INTO v_rows FROM q x WHERE p_status IS NULL OR x.installment_status=p_status;
 RETURN jsonb_build_object('rows',v_rows,'count',jsonb_array_length(v_rows));
END;$$;

CREATE OR REPLACE FUNCTION public.get_tuition_register_page(p_query text,p_year text,p_mode text,p_status text,p_start date,p_end date,p_offset integer,p_limit integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_rows jsonb; v_count bigint;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_offset IS NULL OR p_offset<0 OR (p_query IS NOT NULL AND length(p_query)>80) OR (p_mode IS NOT NULL AND char_length(btrim(p_mode)) NOT BETWEEN 1 AND 60) OR (p_status IS NOT NULL AND p_status NOT IN('unpaid','partial','paid','overdue')) OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid filters' USING ERRCODE='22023';END IF;
 WITH q AS(SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,a.annual_fee::text annual_fee,e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.sequence_no,i.label,i.due_date,private.tuition_effective_installment_amount(i.id,CURRENT_DATE)::text installment_amount,
 i.original_amount::text original_installment_amount,
 (i.installment_type='increase' AND i.source_adjustment_id IS NULL) AS adjustment_link_unresolved,
 EXISTS(SELECT 1 FROM public.tuition_payments p WHERE p.installment_id=i.id AND private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at)) AS future_receipt_needs_review,
 private.tuition_payment_net_paid_for_installment(i.id)::text paid_amount,
 CASE WHEN i.installment_type IN('discount','waiver') THEN '0.00' ELSE (private.tuition_effective_installment_amount(i.id,CURRENT_DATE)-private.tuition_payment_net_paid_for_installment(i.id)-private.tuition_effective_reductions(i.id,CURRENT_DATE))::text END outstanding_amount,
 CASE WHEN private.tuition_effective_installment_amount(i.id,CURRENT_DATE)-private.tuition_effective_reductions(i.id,CURRENT_DATE)<=private.tuition_payment_net_paid_for_installment(i.id) THEN 'paid' WHEN private.tuition_payment_net_paid_for_installment(i.id)>0 THEN 'partial' WHEN i.due_date<CURRENT_DATE THEN 'overdue' ELSE 'unpaid' END installment_status
 FROM public.student_tuition_accounts a JOIN public.students s ON s.id=a.student_id JOIN public.tuition_fee_schedules e ON e.id=a.fee_schedule_id JOIN public.tuition_installments i ON i.account_id=a.id
 WHERE a.status='active' AND (p_query IS NULL OR strpos(lower(s.student_number),lower(p_query))>0 OR strpos(lower(s.full_name),lower(p_query))>0 OR strpos(lower(s.full_name_ku),lower(p_query))>0 OR strpos(lower(s.full_name_ar),lower(p_query))>0) AND (p_year IS NULL OR a.academic_year=p_year) AND (p_mode IS NULL OR e.study_mode=p_mode) AND (p_start IS NULL OR i.due_date>=p_start) AND (p_end IS NULL OR i.due_date<=p_end))
 ,filtered AS MATERIALIZED (SELECT * FROM q WHERE p_status IS NULL OR installment_status=p_status),
 page AS (SELECT * FROM filtered ORDER BY due_date DESC,student_number,sequence_no,installment_id OFFSET p_offset LIMIT p_limit)
 SELECT coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.due_date DESC,x.student_number,x.sequence_no,x.installment_id) FROM page x),'[]'::jsonb),
   (SELECT count(*) FROM filtered) INTO v_rows,v_count;
 RETURN jsonb_build_object('rows',v_rows,'count',v_count);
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
  WHERE p_report IN(17,18) AND NOT private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at)
    AND (p_start IS NULL OR ev.event_date>=p_start) AND (p_end IS NULL OR ev.event_date<=p_end)
 ), receipts AS (
  SELECT b.*,p.id receipt_id,p.payment_date,p.receipt_number,p.payment_method,p.amount,private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at) AS held,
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
    CASE WHEN i.held THEN 'future_dated' WHEN i.voided THEN 'voided' WHEN i.reversed>0 THEN 'reversed'
      WHEN i.refunded>=i.amount THEN 'refunded' WHEN i.refunded>0 THEN 'partially_refunded' ELSE 'valid' END,
    i.amount,CASE WHEN NOT i.held THEN i.amount-i.refunded-i.reversed END,NULL,
    CASE WHEN NOT i.held THEN i.refunded END,CASE WHEN NOT i.held THEN i.reversed END,i.held
  FROM receipts i
 ), totals AS (
  SELECT currency,sum(assessed) FILTER(WHERE receipt_status IS DISTINCT FROM 'future_dated')::text assessed,sum(collected)::text collected,sum(outstanding)::text outstanding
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
DECLARE refunded numeric;reversed numeric;refund_pending boolean;reversal_pending boolean;v_receipt_status text;held boolean;result jsonb;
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
 SELECT private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at) INTO held FROM public.tuition_payments p WHERE p.id=p_payment;
 SELECT CASE WHEN held THEN 'future_dated' WHEN EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='receipt_void') THEN 'voided'
  WHEN reversed>0 THEN 'reversed' WHEN refunded>0 AND refunded>=(SELECT amount FROM public.tuition_payments WHERE id=p_payment) THEN 'refunded'
  WHEN refund_pending AND refunded>0 THEN 'partially_refunded_pending_settlement' WHEN refunded>0 THEN 'partially_refunded' WHEN reversal_pending THEN 'reversal_pending_settlement' WHEN refund_pending THEN 'refund_pending_settlement' ELSE 'valid' END INTO v_receipt_status;
 SELECT jsonb_build_object('receipt_number',p.receipt_number,'payment_id',p.id,'payment_date',p.payment_date,
  'amount',p.amount::text,'currency',p.currency,'payment_method',p.payment_method,'reference_number',p.reference_number,
  'received_by',p.received_by,'student_number',s.student_number,'student_name',s.full_name,'academic_year',a.academic_year,
  'faculty_name',e.faculty_name,'department_name',e.department_name,'study_mode',e.study_mode,
  'installment_label',i.label,'installment_amount',i.original_amount::text,'receipt_status',v_receipt_status,
  'refunded_amount',refunded::text,'reversed_amount',reversed::text,'refund_pending_settlement',refund_pending,'reversal_pending_settlement',reversal_pending,
  'net_amount',CASE WHEN held THEN NULL ELSE (p.amount-refunded-reversed)::text END,
  'evidence_review_required',held,'evidence_review_status',review.status,'evidence_reviewed_at',review.reviewed_at)
 INTO result
 FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
 JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
 JOIN public.tuition_fee_schedules e ON e.id=a.fee_schedule_id
 LEFT JOIN LATERAL (SELECT r.status,r.reviewed_at FROM private.tuition_receipt_evidence_reviews r WHERE r.payment_id=p.id
 ORDER BY r.requested_at DESC,r.id DESC LIMIT 1) review ON true
 WHERE p.id=p_payment;
 IF result IS NULL THEN RAISE EXCEPTION 'Receipt not found.' USING ERRCODE='P0002'; END IF;
 RETURN result;
END;
$function$;

CREATE FUNCTION private.tuition_receipt_register_page(p_query text,p_year text,p_start date,p_end date,p_offset integer,p_limit integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE rows jsonb;total bigint;by_currency jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Receipt register permission denied' USING ERRCODE='42501'; END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 500 OR p_offset IS NULL OR p_offset<0 OR (p_query IS NOT NULL AND length(p_query)>80) OR (p_year IS NOT NULL AND p_year !~ '^[0-9]{4}-[0-9]{4}$')
  OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid receipt filters.' USING ERRCODE='22023'; END IF;
 WITH pt AS (
  SELECT p.id,p.receipt_number,p.amount,p.currency,p.payment_date,p.payment_method,p.reference_number,p.installment_id,p.received_by,private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at) AS held,
   private.tuition_payment_correction_effective_amount(p.id,'refund') refunded,
   private.tuition_payment_correction_effective_amount(p.id,'payment_reversal') reversed,
   EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='receipt_void') voided,
   EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='refund'
    AND NOT e.predates_settlement_workflow AND private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='settlement_confirmation'
    AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed')) refund_pending,
   EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='payment_reversal'
    AND NOT e.predates_settlement_workflow AND private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='settlement_confirmation'
    AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed')) reversal_pending
  FROM public.tuition_payments p
 )
 SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.payment_date DESC,x.receipt_number),'[]'::jsonb) INTO rows
 FROM (
  SELECT p.id AS receipt_id,p.receipt_number,p.amount::text AS amount,p.currency,p.payment_date,p.payment_method,p.reference_number,
   p.refunded::text AS refunded_amount,p.reversed::text AS reversed_amount,CASE WHEN p.held THEN NULL ELSE (p.amount-p.refunded-p.reversed)::text END AS net_amount,
   CASE WHEN p.held THEN 'future_dated' WHEN p.voided THEN 'voided' WHEN p.reversed>0 THEN 'reversed' WHEN p.refunded>0 AND p.refunded>=p.amount THEN 'refunded'
    WHEN p.refund_pending AND p.refunded>0 THEN 'partially_refunded_pending_settlement' WHEN p.refunded>0 THEN 'partially_refunded' WHEN p.reversal_pending THEN 'reversal_pending_settlement' WHEN p.refund_pending THEN 'refund_pending_settlement' ELSE 'valid' END AS receipt_status,
   s.student_number,s.full_name,a.academic_year,e.faculty_name,e.department_name,e.study_mode,i.label AS installment_label,
   p.held AS evidence_review_required,review.status AS evidence_review_status,review.id AS evidence_review_id,
   review.reviewed_at AS evidence_reviewed_at,
   CASE WHEN public.has_permission('tuition','request_payment_corrections') OR public.has_permission('tuition','approve_payment_corrections')
    THEN review.evidence_reference END AS evidence_reference,
   CASE WHEN public.has_permission('tuition','request_payment_corrections') OR public.has_permission('tuition','approve_payment_corrections')
    THEN review.reason END AS evidence_review_reason,
   CASE WHEN public.has_permission('tuition','request_payment_corrections') OR public.has_permission('tuition','approve_payment_corrections')
    THEN review.decision_reference END AS evidence_decision_reference,
   p.held AND p.payment_date<=(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date
    AND COALESCE(review.status,'') NOT IN('pending','approved')
    AND public.has_permission('tuition','request_payment_corrections') AS can_request_evidence_review,
   CASE WHEN p.held AND (public.has_permission('tuition','request_payment_corrections') OR public.has_permission('tuition','approve_payment_corrections'))
    THEN private.tuition_receipt_review_assessment(p.id) END AS evidence_review_assessment,
  p.held AND p.payment_date<=(CURRENT_TIMESTAMP AT TIME ZONE 'UTC')::date AND COALESCE(review.status,'')='pending'
    AND review.requested_by<>auth.uid() AND p.received_by<>auth.uid()
    AND public.has_permission('tuition','approve_payment_corrections') AS can_decide_evidence_review
  FROM pt p JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
  JOIN public.tuition_fee_schedules e ON e.id=a.fee_schedule_id
  LEFT JOIN LATERAL (SELECT r.* FROM private.tuition_receipt_evidence_reviews r WHERE r.payment_id=p.id
    ORDER BY r.requested_at DESC,r.id DESC LIMIT 1) review ON true
  WHERE (p_query IS NULL OR strpos(lower(s.student_number),lower(p_query))>0 OR strpos(lower(s.full_name),lower(p_query))>0 OR strpos(lower(s.full_name_ku),lower(p_query))>0 OR strpos(lower(s.full_name_ar),lower(p_query))>0 OR strpos(lower(p.receipt_number),lower(p_query))>0)
   AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
  ORDER BY p.payment_date DESC,p.receipt_number OFFSET p_offset LIMIT p_limit
 ) x;
 SELECT count(*) INTO total FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
 JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
 WHERE (p_query IS NULL OR strpos(lower(s.student_number),lower(p_query))>0 OR strpos(lower(s.full_name),lower(p_query))>0 OR strpos(lower(s.full_name_ku),lower(p_query))>0 OR strpos(lower(s.full_name_ar),lower(p_query))>0 OR strpos(lower(p.receipt_number),lower(p_query))>0)
  AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end);
 WITH pt AS (
  SELECT p.id,p.amount,p.currency,
   private.tuition_payment_correction_effective_amount(p.id,'refund') refunded,
   private.tuition_payment_correction_effective_amount(p.id,'payment_reversal') reversed
  FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
  WHERE NOT private.tuition_receipt_requires_review(p.id,p.payment_date,p.created_at) AND (p_query IS NULL OR strpos(lower(s.student_number),lower(p_query))>0 OR strpos(lower(s.full_name),lower(p_query))>0 OR strpos(lower(s.full_name_ku),lower(p_query))>0 OR strpos(lower(s.full_name_ar),lower(p_query))>0 OR strpos(lower(p.receipt_number),lower(p_query))>0)
   AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
 )
 SELECT COALESCE(jsonb_agg(jsonb_build_object('currency',x.currency,'gross_collected',x.gross::text,
  'refunded',x.refunded::text,'reversed',x.reversed::text,'net_collected',(x.gross-x.refunded-x.reversed)::text) ORDER BY x.currency),'[]'::jsonb)
 INTO by_currency FROM (SELECT currency,sum(amount) gross,sum(refunded) refunded,sum(reversed) reversed FROM pt GROUP BY currency) x;
 RETURN jsonb_build_object('rows',rows,'count',total,'by_currency',by_currency);
END;
$function$;


REVOKE ALL ON FUNCTION private.tuition_receipt_register_page(text,text,date,date,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION public.get_tuition_receipt_register_page(p_query text,p_year text,p_start date,p_end date,p_offset integer,p_limit integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Invalid receipt page size.' USING ERRCODE='22023';END IF;
 RETURN private.tuition_receipt_register_page(p_query,p_year,p_start,p_end,p_offset,p_limit);
END $$;
CREATE OR REPLACE FUNCTION public.get_tuition_receipt_register(p_query text DEFAULT NULL,p_year text DEFAULT NULL,p_start date DEFAULT NULL,p_end date DEFAULT NULL)
RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
 SELECT private.tuition_receipt_register_page(p_query,p_year,p_start,p_end,0,500)
$$;

-- Existing drafts linked before this remediation cannot become posted while
-- their source evidence is held. Already-posted ledger history is untouched.
CREATE FUNCTION private.guard_held_tuition_journal_post()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF NEW.status='posted' AND OLD.status IS DISTINCT FROM 'posted' AND EXISTS(
  SELECT 1 FROM private.financial_journal_links l
  JOIN private.tuition_held_journal_events h ON h.kind=l.kind AND h.event_id=l.event_id
  WHERE l.journal_id=NEW.id) THEN
   RAISE EXCEPTION 'Independently verify held Tuition receipt evidence before posting its journal.' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.guard_held_tuition_journal_post() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER guard_held_tuition_journal_post BEFORE UPDATE OF status ON public.journal_entries
FOR EACH ROW EXECUTE FUNCTION private.guard_held_tuition_journal_post();
