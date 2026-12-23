-- Keep legacy receipts, but require durable request identity for every new payment.
ALTER TABLE public.tuition_payments ADD COLUMN payment_request_id uuid;
CREATE UNIQUE INDEX tuition_payments_request_id_unique
  ON public.tuition_payments(received_by,payment_request_id) WHERE payment_request_id IS NOT NULL;

-- Same inclusive effective interval used by the accrual recognition and expiry events.
CREATE FUNCTION private.tuition_effective_reductions(p_installment uuid,p_as_of date)
RETURNS numeric LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
  SELECT COALESCE(sum(a.amount),0) FROM public.tuition_adjustments a
  WHERE a.installment_id=p_installment AND a.adjustment_type IN ('discount','waiver')
    AND a.approved_at IS NOT NULL AND a.effective_from<=p_as_of
    AND (a.effective_to IS NULL OR a.effective_to>=p_as_of)
$$;
REVOKE ALL ON FUNCTION private.tuition_effective_reductions(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.tuition_effective_reductions(uuid,date) TO authenticated;

-- Generated adjustment installments are linked to the approved adjustment so
-- the same inclusive dates govern both receivables and accounting expiry.
ALTER TABLE public.tuition_installments
 ADD COLUMN source_adjustment_id uuid UNIQUE REFERENCES public.tuition_adjustments(id) ON DELETE RESTRICT;

-- Preserve existing records. Backfill only a unique, exact one-to-one match to
-- a generated row from the issuing transaction; never pick an ambiguous match.
WITH candidates AS (
 SELECT i.id installment_id,a.id adjustment_id,
   count(*) OVER(PARTITION BY i.id) installment_matches,
   count(*) OVER(PARTITION BY a.id) adjustment_matches
 FROM public.tuition_installments i
 JOIN public.tuition_adjustments a ON a.account_id=i.account_id
   AND a.adjustment_type=i.installment_type AND a.currency=i.currency AND a.amount=abs(i.original_amount)
   AND a.created_at=i.created_at AND a.approved_at IS NOT NULL
 JOIN public.tuition_installments source ON source.id=a.installment_id AND source.due_date=i.due_date
 WHERE i.source_adjustment_id IS NULL
)
UPDATE public.tuition_installments i SET source_adjustment_id=c.adjustment_id
FROM candidates c WHERE i.id=c.installment_id AND c.installment_matches=1 AND c.adjustment_matches=1;

CREATE FUNCTION private.tuition_effective_installment_amount(p_installment uuid,p_as_of date)
RETURNS numeric LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT CASE WHEN a.id IS NOT NULL AND (a.effective_from>p_as_of OR a.effective_to<p_as_of)
   THEN 0 ELSE i.original_amount END
 FROM public.tuition_installments i
 LEFT JOIN public.tuition_adjustments a ON a.id=i.source_adjustment_id
 WHERE i.id=p_installment
$$;
REVOKE ALL ON FUNCTION private.tuition_effective_installment_amount(uuid,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.tuition_effective_installment_amount(uuid,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.approve_tuition_adjustment_request(
  p_request uuid,
  p_approval_reference text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request public.tuition_adjustment_requests%ROWTYPE;
  v_account public.student_tuition_accounts%ROWTYPE;
  v_installment public.tuition_installments%ROWTYPE;
  v_base numeric;
  v_amount numeric;
  v_existing_discounts numeric;
  v_sequence integer;
  v_adjustment_id uuid;
  v_requires_policy_reference boolean;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition','approve_adjustments')
     OR NOT public.has_permission('tuition','view')
     OR NOT public.has_permission('student_finance','view') THEN
    RAISE EXCEPTION 'Tuition adjustment approval permission required.' USING ERRCODE = '42501';
  END IF;
  IF p_approval_reference IS NULL OR length(btrim(p_approval_reference)) NOT BETWEEN 1 AND 120 THEN
    RAISE EXCEPTION 'A valid approval reference is required.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_request
  FROM public.tuition_adjustment_requests
  WHERE id = p_request AND status = 'pending'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending tuition adjustment request not found.' USING ERRCODE = 'P0002';
  END IF;
  IF v_request.requested_by = auth.uid() THEN
    RAISE EXCEPTION 'The adjustment requester cannot approve the same request.' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_account
  FROM public.student_tuition_accounts
  WHERE id = v_request.account_id AND status = 'active'
  FOR UPDATE;
  SELECT * INTO v_installment
  FROM public.tuition_installments
  WHERE id = v_request.installment_id
    AND account_id = v_request.account_id
    AND installment_type = 'scheduled'
  FOR UPDATE;

  IF v_account.id IS NULL OR v_installment.id IS NULL THEN
    RAISE EXCEPTION 'The active tuition account and scheduled installment are no longer available.' USING ERRCODE = 'P0002';
  END IF;
  IF EXISTS (SELECT 1 FROM public.tuition_payments WHERE installment_id = v_installment.id) THEN
    RAISE EXCEPTION 'Paid installments cannot be adjusted.' USING ERRCODE = '22023';
  END IF;
  IF v_installment.due_date < v_request.effective_from
     OR (v_request.effective_to IS NOT NULL AND v_installment.due_date > v_request.effective_to) THEN
    RAISE EXCEPTION 'Adjustment effective dates must include the installment due date.' USING ERRCODE = '22023';
  END IF;

  IF v_request.adjustment_policy_setting_id IS NULL
     OR NOT EXISTS (
       SELECT 1 FROM public.institutional_policy_settings AS policy
       WHERE policy.id = v_request.adjustment_policy_setting_id
         AND policy.setting_key = 'tuition.adjustments'
         AND policy.status IN ('active','superseded')
         AND policy.value_type = 'json'
         AND policy.effective_from <= v_request.effective_from
         AND (policy.effective_to IS NULL OR policy.effective_to >= v_request.effective_from)
     )
     OR NOT private.tuition_adjustment_policy_option_allowed(v_request.adjustment_policy_setting_id,'adjustment_types',v_request.adjustment_type)
     OR NOT private.tuition_adjustment_policy_option_allowed(v_request.adjustment_policy_setting_id,'calculation_types',v_request.calculation_type) THEN
    RAISE EXCEPTION 'The recorded Tuition adjustment policy version is missing or invalid.' USING ERRCODE = '22023';
  END IF;
  v_requires_policy_reference := private.tuition_adjustment_policy_requires_reference(v_request.adjustment_policy_setting_id);
  IF v_requires_policy_reference IS NULL
     OR (v_requires_policy_reference AND NULLIF(btrim(v_request.policy_reference),'') IS NULL) THEN
    RAISE EXCEPTION 'The recorded Tuition adjustment policy requirements are not satisfied.' USING ERRCODE = '22023';
  END IF;
  IF v_request.currency_policy_setting_id IS NULL
     OR v_request.currency_policy_setting_id IS DISTINCT FROM v_account.currency_policy_setting_id
     OR v_request.currency IS DISTINCT FROM v_account.currency
     OR NOT private.tuition_policy_option_allowed(v_request.currency_policy_setting_id,'currencies',v_request.currency) THEN
    RAISE EXCEPTION 'The recorded Tuition currency-policy provenance is missing or inconsistent.' USING ERRCODE = '22023';
  END IF;

  v_base := v_installment.original_amount;
  v_amount := CASE
    WHEN v_request.calculation_type = 'percentage'
      THEN round(v_base * v_request.rate / 100, 2)
    ELSE v_request.rate
  END;
  IF v_request.adjustment_type = 'waiver' THEN
    v_amount := v_base;
  END IF;
  IF v_amount <= 0 OR v_amount > v_base OR v_request.amount IS NULL OR v_request.amount IS DISTINCT FROM v_amount THEN
    RAISE EXCEPTION 'Adjustment exceeds installment amount.' USING ERRCODE = '22023';
  END IF;

  IF v_request.adjustment_type IN ('discount','waiver') THEN
    SELECT COALESCE(sum(amount), 0) INTO v_existing_discounts
    FROM public.tuition_adjustments
    WHERE installment_id = v_installment.id
      AND adjustment_type IN ('discount','waiver');
    IF v_existing_discounts + v_amount > v_base THEN
      RAISE EXCEPTION 'Combined discounts cannot exceed the installment amount.' USING ERRCODE = '22023';
    END IF;
  END IF;

  SELECT COALESCE(max(sequence_no), 0) + 1 INTO v_sequence
  FROM public.tuition_installments
  WHERE account_id = v_request.account_id;

  INSERT INTO public.tuition_adjustments(
    account_id, installment_id, adjustment_type, calculation_type, rate, amount,
    currency, effective_from, effective_to, reason, policy_reference, approval_reference,
    created_by, request_id, approved_by, approved_at,
    adjustment_policy_setting_id, currency_policy_setting_id
  )
  VALUES (
    v_request.account_id, v_request.installment_id, v_request.adjustment_type,
    v_request.calculation_type, v_request.rate, v_amount, v_account.currency,
    v_request.effective_from, v_request.effective_to, v_request.reason,
    v_request.policy_reference, btrim(p_approval_reference),
    v_request.requested_by, v_request.id, auth.uid(), pg_catalog.now(),
    v_request.adjustment_policy_setting_id, v_request.currency_policy_setting_id
  )
  RETURNING id INTO v_adjustment_id;

  INSERT INTO public.tuition_installments(
    account_id, sequence_no, installment_type, label, due_date, original_amount, currency, source_adjustment_id
  )
  VALUES (
    v_request.account_id, v_sequence, v_request.adjustment_type,
    upper(v_request.adjustment_type) || ' adjustment',
    v_installment.due_date,
    CASE WHEN v_request.adjustment_type = 'increase' THEN v_amount ELSE -v_amount END,
    v_account.currency, v_adjustment_id
  );

  UPDATE public.tuition_adjustment_requests
  SET status = 'approved',
      reviewed_by = auth.uid(),
      reviewed_at = pg_catalog.now(),
      approval_reference = btrim(p_approval_reference)
  WHERE id = v_request.id;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_ADJUSTMENT_APPROVED', 'tuition', 'tuition_adjustments', v_adjustment_id,
    'Tuition adjustment independently approved and applied',
    jsonb_build_object(
      'request_id', v_request.id,
      'account_id', v_request.account_id,
      'installment_id', v_request.installment_id,
      'type', v_request.adjustment_type,
      'amount', v_amount::text,
      'requester_id', v_request.requested_by,
      'approval_reference', btrim(p_approval_reference),
      'adjustment_policy_setting_id', v_request.adjustment_policy_setting_id,
      'currency_policy_setting_id', v_request.currency_policy_setting_id
    )
  );
  RETURN v_adjustment_id;
END;
$function$;;

-- The old keyless entry point cannot bypass the new required request ID.
REVOKE ALL ON FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text) FROM PUBLIC,anon,authenticated,service_role;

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

ALTER FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_tuition_register(p_query text DEFAULT NULL,p_year text DEFAULT NULL,p_mode text DEFAULT NULL,p_status text DEFAULT NULL,p_start date DEFAULT NULL,p_end date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE v_rows jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF (p_query IS NOT NULL AND length(p_query)>80) OR (p_mode IS NOT NULL AND char_length(btrim(p_mode)) NOT BETWEEN 1 AND 60) OR (p_status IS NOT NULL AND p_status NOT IN('unpaid','partial','paid','overdue')) OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid filters' USING ERRCODE='22023';END IF;
 WITH q AS(SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,a.annual_fee::text annual_fee,e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.sequence_no,i.label,i.due_date,private.tuition_effective_installment_amount(i.id,CURRENT_DATE)::text installment_amount,
 i.original_amount::text original_installment_amount,
 (i.installment_type='increase' AND i.source_adjustment_id IS NULL) AS adjustment_link_unresolved,
 private.tuition_payment_net_paid_for_installment(i.id)::text paid_amount,
 CASE WHEN i.installment_type IN('discount','waiver') THEN '0.00' ELSE (private.tuition_effective_installment_amount(i.id,CURRENT_DATE)-private.tuition_payment_net_paid_for_installment(i.id)-private.tuition_effective_reductions(i.id,CURRENT_DATE))::text END outstanding_amount,
 CASE WHEN private.tuition_effective_installment_amount(i.id,CURRENT_DATE)-private.tuition_effective_reductions(i.id,CURRENT_DATE)<=private.tuition_payment_net_paid_for_installment(i.id) THEN 'paid' WHEN private.tuition_payment_net_paid_for_installment(i.id)>0 THEN 'partial' WHEN i.due_date<CURRENT_DATE THEN 'overdue' ELSE 'unpaid' END installment_status
 FROM public.student_tuition_accounts a JOIN public.students s ON s.id=a.student_id JOIN public.student_enrollments e ON e.id=a.enrollment_id JOIN public.tuition_installments i ON i.account_id=a.id
 WHERE a.status='active' AND (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%') AND (p_year IS NULL OR a.academic_year=p_year) AND (p_mode IS NULL OR e.study_mode=p_mode) AND (p_start IS NULL OR i.due_date>=p_start) AND (p_end IS NULL OR i.due_date<=p_end))
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.due_date DESC,x.student_number,x.sequence_no),'[]'::jsonb) INTO v_rows FROM q x WHERE p_status IS NULL OR x.installment_status=p_status;
 RETURN jsonb_build_object('rows',v_rows,'count',jsonb_array_length(v_rows));
END;$$;
