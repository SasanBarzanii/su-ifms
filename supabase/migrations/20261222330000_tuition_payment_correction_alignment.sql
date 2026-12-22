-- Reapply payment-correction integration after later Tuition migrations.
-- The currency-options and adjustment-provenance migrations also replace these
-- shared functions; keep correction policy options and net-paid balance logic.
CREATE OR REPLACE FUNCTION private.tuition_policy_options(p_on_date date)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT
    COALESCE((
      SELECT jsonb_build_object('policy_setting_id', s.id, 'version', s.version)
        || s.value_text::jsonb
      FROM public.institutional_policy_settings AS s
      WHERE p_on_date IS NOT NULL
        AND s.setting_key = 'tuition.options'
        AND s.status IN ('active','superseded')
        AND s.value_type = 'json'
        AND s.effective_from <= p_on_date
        AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
        AND jsonb_typeof(s.value_text::jsonb) = 'object'
      ORDER BY s.effective_from DESC, s.version DESC
      LIMIT 1
    ), '{}'::jsonb)
    ||
    COALESCE((
      SELECT jsonb_build_object(
        'adjustment_policy_setting_id', s.id,
        'adjustment_policy_version', s.version,
        'adjustment_types', s.value_text::jsonb -> 'adjustment_types',
        'calculation_types', s.value_text::jsonb -> 'calculation_types',
        'require_policy_reference', s.value_text::jsonb -> 'require_policy_reference'
      )
      FROM public.institutional_policy_settings AS s
      WHERE p_on_date IS NOT NULL
        AND s.setting_key = 'tuition.adjustments'
        AND s.status IN ('active','superseded')
        AND s.value_type = 'json'
        AND s.effective_from <= p_on_date
        AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
        AND jsonb_typeof(s.value_text::jsonb) = 'object'
      ORDER BY s.effective_from DESC, s.version DESC
      LIMIT 1
    ), '{}'::jsonb)
    || COALESCE((
      SELECT jsonb_build_object('payment_correction_policy_setting_id',s.id,'payment_correction_policy_version',s.version,'payment_correction_options',s.value_text::jsonb)
      FROM public.institutional_policy_settings s
      WHERE p_on_date IS NOT NULL AND s.setting_key='tuition.payment_corrections'
        AND s.status IN ('active','superseded') AND s.value_type='json'
        AND s.effective_from<=p_on_date AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
        AND jsonb_typeof(s.value_text::jsonb)='object'
      ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
    ), '{}'::jsonb);
$function$;
ALTER FUNCTION private.tuition_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.record_tuition_payment(
  p_installment uuid,
  p_amount numeric,
  p_date date,
  p_method text,
  p_reference text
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
  v_method_policy_id uuid;
  v_currency_policy_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition', 'record_payments') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_date IS NULL
     OR p_method IS NULL OR (p_reference IS NOT NULL AND length(p_reference) > 120) THEN
    RAISE EXCEPTION 'Invalid payment' USING ERRCODE = '22023';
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
  SELECT COALESCE(sum(amount), 0) INTO v_adjustments
  FROM public.tuition_adjustments
  WHERE installment_id = i.id AND adjustment_type IN ('discount', 'waiver');
  v_due := i.original_amount - v_paid - v_adjustments;
  IF v_due <= 0 OR p_amount > v_due THEN
    RAISE EXCEPTION 'Payment exceeds outstanding balance' USING ERRCODE = '22023';
  END IF;

  v_receipt := 'SU-TU-' || to_char(p_date, 'YYYYMMDD') || '-'
    || lpad(nextval('public.tuition_receipt_number_seq')::text, 8, '0');
  INSERT INTO public.tuition_payments(
    receipt_number, installment_id, amount, currency, payment_date,
    payment_method, reference_number, received_by,
    currency_policy_setting_id, payment_method_policy_setting_id
  )
  VALUES (
    v_receipt, i.id, p_amount, i.currency, p_date,
    p_method, NULLIF(btrim(p_reference), ''), auth.uid(),
    v_currency_policy_id, v_method_policy_id
  )
  RETURNING id INTO v_id;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_PAYMENT_RECEIVED', 'tuition', 'tuition_payments', v_id,
    'Tuition payment received',
    jsonb_build_object(
      'receipt_number', v_receipt,
      'installment_id', i.id,
      'amount', p_amount::text,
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
ALTER FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text) TO authenticated;
