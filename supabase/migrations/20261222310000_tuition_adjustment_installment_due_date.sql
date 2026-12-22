-- An approved adjustment is attached to the original installment's due date.
-- The policy effective period is validated separately and must include that due date.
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
    account_id, sequence_no, installment_type, label, due_date, original_amount, currency
  )
  VALUES (
    v_request.account_id, v_sequence, v_request.adjustment_type,
    upper(v_request.adjustment_type) || ' adjustment',
    v_installment.due_date,
    CASE WHEN v_request.adjustment_type = 'increase' THEN v_amount ELSE -v_amount END,
    v_account.currency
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
ALTER FUNCTION public.approve_tuition_adjustment_request(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.approve_tuition_adjustment_request(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.approve_tuition_adjustment_request(uuid,text) TO authenticated;
