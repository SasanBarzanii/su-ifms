-- Effective-dated Tuition adjustment policy options and immutable request provenance.
-- Existing requests remain unchanged and unlinked; no historical policy version is inferred.

ALTER TABLE public.tuition_adjustment_requests
  ADD COLUMN adjustment_policy_setting_id uuid
    REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
  ADD COLUMN currency_policy_setting_id uuid
    REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
  ADD COLUMN amount numeric,
  ADD COLUMN currency text,
  ADD CONSTRAINT tuition_adjustment_requests_amount_check
    CHECK (amount IS NULL OR amount > 0),
  ADD CONSTRAINT tuition_adjustment_requests_policy_provenance_check
    CHECK (
      (adjustment_policy_setting_id IS NULL AND currency_policy_setting_id IS NULL AND amount IS NULL AND currency IS NULL)
      OR (adjustment_policy_setting_id IS NOT NULL AND currency_policy_setting_id IS NOT NULL AND amount IS NOT NULL AND currency IS NOT NULL AND length(btrim(currency)) > 0)
    );
ALTER TABLE public.tuition_adjustments
  ADD COLUMN IF NOT EXISTS adjustment_policy_setting_id uuid
    REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS currency_policy_setting_id uuid
    REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT;
DO $constraint$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid='public.tuition_adjustments'::regclass
      AND conname='tuition_adjustments_policy_provenance_check'
  ) THEN
    ALTER TABLE public.tuition_adjustments
      ADD CONSTRAINT tuition_adjustments_policy_provenance_check
      CHECK (
        (adjustment_policy_setting_id IS NULL AND currency_policy_setting_id IS NULL)
        OR (adjustment_policy_setting_id IS NOT NULL AND currency_policy_setting_id IS NOT NULL)
      );
  END IF;
END;
$constraint$;
CREATE INDEX IF NOT EXISTS tuition_adjustments_adjustment_policy_idx
  ON public.tuition_adjustments(adjustment_policy_setting_id);
CREATE INDEX IF NOT EXISTS tuition_adjustments_currency_policy_idx
  ON public.tuition_adjustments(currency_policy_setting_id);
CREATE INDEX tuition_adjustment_requests_adjustment_policy_idx
  ON public.tuition_adjustment_requests(adjustment_policy_setting_id);
CREATE INDEX tuition_adjustment_requests_currency_policy_idx
  ON public.tuition_adjustment_requests(currency_policy_setting_id);
CREATE INDEX tuition_adjustment_requests_requested_by_idx
  ON public.tuition_adjustment_requests(requested_by);
CREATE INDEX tuition_adjustment_requests_reviewed_by_idx
  ON public.tuition_adjustment_requests(reviewed_by);
CREATE INDEX tuition_adjustments_approved_by_idx
  ON public.tuition_adjustments(approved_by);

DROP POLICY IF EXISTS tuition_adjustment_requests_select ON public.tuition_adjustment_requests;
CREATE POLICY tuition_adjustment_requests_select
  ON public.tuition_adjustment_requests
  FOR SELECT TO authenticated
  USING (
    public.has_permission('tuition','view')
    AND public.has_permission('student_finance','view')
    AND (
      public.has_permission('tuition','approve_adjustments')
      OR requested_by = (SELECT auth.uid())
    )
  );

CREATE OR REPLACE FUNCTION private.tuition_adjustment_policy_setting_id(p_on_date date)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT s.id
  FROM public.institutional_policy_settings AS s
  WHERE p_on_date IS NOT NULL
    AND s.setting_key = 'tuition.adjustments'
    AND s.status IN ('active','superseded')
    AND s.value_type = 'json'
    AND s.effective_from <= p_on_date
    AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
    AND jsonb_typeof(s.value_text::jsonb) = 'object'
  ORDER BY s.effective_from DESC, s.version DESC
  LIMIT 1;
$function$;
ALTER FUNCTION private.tuition_adjustment_policy_setting_id(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_adjustment_policy_setting_id(date)
  FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_adjustment_policy_option_allowed(
  p_setting_id uuid,
  p_group text,
  p_value text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT p_setting_id IS NOT NULL
    AND p_group IN ('adjustment_types','calculation_types')
    AND NULLIF(btrim(p_value),'') IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM public.institutional_policy_settings AS s
      CROSS JOIN LATERAL jsonb_array_elements(
        CASE
          WHEN s.value_type = 'json'
            AND jsonb_typeof(s.value_text::jsonb) = 'object'
            AND jsonb_typeof(s.value_text::jsonb -> p_group) = 'array'
          THEN s.value_text::jsonb -> p_group
          ELSE '[]'::jsonb
        END
      ) AS options(item)
      WHERE s.id = p_setting_id
        AND s.setting_key = 'tuition.adjustments'
        AND s.status IN ('active','superseded')
        AND jsonb_typeof(options.item) = 'string'
        AND options.item #>> '{}' = p_value
    );
$function$;
ALTER FUNCTION private.tuition_adjustment_policy_option_allowed(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_adjustment_policy_option_allowed(uuid,text,text)
  FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_adjustment_policy_requires_reference(p_setting_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT CASE
    WHEN s.id IS NULL THEN NULL
    WHEN jsonb_typeof(s.value_text::jsonb -> 'require_policy_reference') = 'boolean'
      THEN (s.value_text::jsonb ->> 'require_policy_reference')::boolean
    ELSE NULL
  END
  FROM public.institutional_policy_settings AS s
  WHERE s.id = p_setting_id
    AND s.setting_key = 'tuition.adjustments'
    AND s.status IN ('active','superseded')
    AND s.value_type = 'json';
$function$;
ALTER FUNCTION private.tuition_adjustment_policy_requires_reference(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_adjustment_policy_requires_reference(uuid)
  FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_tuition_adjustment_policy_activation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_group text;
  v_item jsonb;
  v_count integer;
  v_distinct_count integer;
  v_options jsonb;
BEGIN
  IF NEW.setting_key <> 'tuition.adjustments' OR NEW.status <> 'active' THEN
    RETURN NEW;
  END IF;
  IF NEW.value_type <> 'json' OR NEW.value_text IS NULL THEN
    RAISE EXCEPTION 'Tuition adjustment options must be configured JSON before activation.' USING ERRCODE = '23514';
  END IF;
  v_options := NEW.value_text::jsonb;
  IF jsonb_typeof(v_options) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Tuition adjustment options must be a JSON object.' USING ERRCODE = '23514';
  END IF;
  IF jsonb_typeof(v_options -> 'require_policy_reference') IS DISTINCT FROM 'boolean' THEN
    RAISE EXCEPTION 'Choose explicitly whether Tuition adjustments require a policy reference.' USING ERRCODE = '23514';
  END IF;
  FOREACH v_group IN ARRAY ARRAY['adjustment_types','calculation_types']
  LOOP
    IF jsonb_typeof(v_options -> v_group) IS DISTINCT FROM 'array'
       OR jsonb_array_length(v_options -> v_group) = 0 THEN
      RAISE EXCEPTION 'Configure at least one Tuition % option before activation.',v_group USING ERRCODE = '23514';
    END IF;
    v_count := 0;
    FOR v_item IN SELECT value FROM jsonb_array_elements(v_options -> v_group)
    LOOP
      v_count := v_count + 1;
      IF jsonb_typeof(v_item) IS DISTINCT FROM 'string'
         OR NULLIF(btrim(v_item #>> '{}'),'') IS NULL THEN
        RAISE EXCEPTION 'Each Tuition % option must be a non-empty string.',v_group USING ERRCODE = '23514';
      END IF;
      IF (v_group='adjustment_types' AND v_item #>> '{}' NOT IN ('discount','waiver','increase'))
         OR (v_group='calculation_types' AND v_item #>> '{}' NOT IN ('percentage','fixed')) THEN
        RAISE EXCEPTION 'A Tuition adjustment option is not supported by this application.' USING ERRCODE = '23514';
      END IF;
    END LOOP;
    SELECT count(DISTINCT item #>> '{}') INTO v_distinct_count
    FROM jsonb_array_elements(v_options -> v_group) AS entries(item);
    IF v_count <> v_distinct_count THEN
      RAISE EXCEPTION 'Tuition % options must be unique.',v_group USING ERRCODE = '23514';
    END IF;
  END LOOP;
  RETURN NEW;
END;
$function$;
ALTER FUNCTION private.validate_tuition_adjustment_policy_activation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_tuition_adjustment_policy_activation()
  FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER IF EXISTS institutional_policy_validate_tuition_adjustment_activation
  ON public.institutional_policy_settings;
CREATE TRIGGER institutional_policy_validate_tuition_adjustment_activation
BEFORE INSERT OR UPDATE ON public.institutional_policy_settings
FOR EACH ROW
WHEN (NEW.setting_key='tuition.adjustments' AND NEW.status='active')
EXECUTE FUNCTION private.validate_tuition_adjustment_policy_activation();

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
    ), '{}'::jsonb);
$function$;
ALTER FUNCTION private.tuition_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_policy_options(date)
  FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.request_tuition_adjustment(
  p_account uuid,
  p_installment uuid,
  p_type text,
  p_calc text,
  p_rate numeric,
  p_from date,
  p_to date,
  p_reason text,
  p_policy text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_account public.student_tuition_accounts%ROWTYPE;
  v_installment public.tuition_installments%ROWTYPE;
  v_id uuid;
  v_base numeric;
  v_amount numeric;
  v_adjustment_policy_id uuid;
  v_currency_policy_id uuid;
  v_requires_policy_reference boolean;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition','adjust')
     OR NOT public.has_permission('tuition','view')
     OR NOT public.has_permission('student_finance','view') THEN
    RAISE EXCEPTION 'Tuition adjustment request permission required.' USING ERRCODE = '42501';
  END IF;
  IF p_type IS NULL OR p_type NOT IN ('discount','waiver','increase')
     OR p_calc IS NULL OR p_calc NOT IN ('percentage','fixed')
     OR p_rate IS NULL OR p_rate <= 0
     OR p_from IS NULL
     OR (p_to IS NOT NULL AND p_to < p_from)
     OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 5 AND 1000
     OR (p_policy IS NOT NULL AND length(p_policy) > 1000) THEN
    RAISE EXCEPTION 'Invalid tuition adjustment request.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_account
  FROM public.student_tuition_accounts
  WHERE id = p_account AND status = 'active'
  FOR UPDATE;
  SELECT * INTO v_installment
  FROM public.tuition_installments
  WHERE id = p_installment AND account_id = p_account AND installment_type = 'scheduled'
  FOR UPDATE;

  IF v_account.id IS NULL OR v_installment.id IS NULL THEN
    RAISE EXCEPTION 'An active tuition account and scheduled installment are required.' USING ERRCODE = 'P0002';
  END IF;
  IF EXISTS (SELECT 1 FROM public.tuition_payments WHERE installment_id = v_installment.id) THEN
    RAISE EXCEPTION 'Paid installments cannot be adjusted.' USING ERRCODE = '22023';
  END IF;
  IF v_installment.due_date < p_from OR (p_to IS NOT NULL AND v_installment.due_date > p_to) THEN
    RAISE EXCEPTION 'Adjustment effective dates must include the installment due date.' USING ERRCODE = '22023';
  END IF;

  v_adjustment_policy_id := private.tuition_adjustment_policy_setting_id(p_from);
  IF v_adjustment_policy_id IS NULL
     OR NOT private.tuition_adjustment_policy_option_allowed(v_adjustment_policy_id,'adjustment_types',p_type)
     OR NOT private.tuition_adjustment_policy_option_allowed(v_adjustment_policy_id,'calculation_types',p_calc) THEN
    RAISE EXCEPTION 'No effective approved Tuition adjustment policy permits this adjustment type and calculation method.' USING ERRCODE = '22023';
  END IF;
  v_requires_policy_reference := private.tuition_adjustment_policy_requires_reference(v_adjustment_policy_id);
  IF v_requires_policy_reference IS NULL THEN
    RAISE EXCEPTION 'The effective Tuition adjustment policy must explicitly define its policy-reference requirement.' USING ERRCODE = '22023';
  END IF;
  IF v_requires_policy_reference AND NULLIF(btrim(p_policy),'') IS NULL THEN
    RAISE EXCEPTION 'The effective Tuition adjustment policy requires a policy reference.' USING ERRCODE = '22023';
  END IF;

  v_currency_policy_id := v_account.currency_policy_setting_id;
  IF v_currency_policy_id IS NULL
     OR NOT private.tuition_policy_option_allowed(v_currency_policy_id,'currencies',v_account.currency) THEN
    RAISE EXCEPTION 'The assessed tuition account has no valid currency-policy provenance. Review the account before requesting an adjustment.' USING ERRCODE = '22023';
  END IF;

  v_base := v_installment.original_amount;
  v_amount := CASE WHEN p_calc = 'percentage' THEN round(v_base * p_rate / 100, 2) ELSE p_rate END;
  IF p_type = 'waiver' THEN v_amount := v_base; END IF;
  IF v_amount <= 0 OR v_amount > v_base THEN
    RAISE EXCEPTION 'Adjustment amount exceeds the scheduled installment amount.' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.tuition_adjustment_requests(
    account_id, installment_id, adjustment_type, calculation_type, rate, amount, currency,
    effective_from, effective_to, reason, policy_reference, requested_by,
    adjustment_policy_setting_id, currency_policy_setting_id
  )
  VALUES (
    p_account, p_installment, p_type, p_calc, p_rate, v_amount, v_account.currency,
    p_from, p_to, btrim(p_reason), NULLIF(btrim(p_policy), ''), auth.uid(),
    v_adjustment_policy_id, v_currency_policy_id
  )
  RETURNING id INTO v_id;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_ADJUSTMENT_REQUESTED', 'tuition', 'tuition_adjustment_requests', v_id,
    'Tuition adjustment submitted for independent approval',
    jsonb_build_object(
      'account_id', p_account,
      'installment_id', p_installment,
      'type', p_type,
      'calculation', p_calc,
      'rate', p_rate::text,
      'effective_from', p_from,
      'effective_to', p_to,
      'reason', p_reason,
      'policy_reference', p_policy,
      'amount', v_amount::text,
      'currency', v_account.currency,
      'adjustment_policy_setting_id', v_adjustment_policy_id,
      'currency_policy_setting_id', v_currency_policy_id
    )
  );
  RETURN v_id;
END;
$function$;
ALTER FUNCTION public.request_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.request_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.request_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text) TO authenticated;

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
    v_request.effective_from,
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
$function$;
ALTER FUNCTION public.approve_tuition_adjustment_request(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.approve_tuition_adjustment_request(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.approve_tuition_adjustment_request(uuid,text) TO authenticated;

-- Disable the older direct-row approval endpoints. New adjustments must enter
-- through request_tuition_adjustment and the independent request decision workflow.
DO $close_legacy_adjustment_endpoints$
DECLARE
  v_function regprocedure;
BEGIN
  FOREACH v_function IN ARRAY ARRAY[
    to_regprocedure('public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text)'),
    to_regprocedure('public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text)'),
    to_regprocedure('public.approve_tuition_adjustment(uuid,text)'),
    to_regprocedure('public.reject_tuition_adjustment(uuid,text,text)')
  ]::regprocedure[]
  LOOP
    IF v_function IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC,anon,authenticated,service_role',v_function);
    END IF;
  END LOOP;
END;
$close_legacy_adjustment_endpoints$;

CREATE OR REPLACE FUNCTION public.get_tuition_adjustment_requests(p_status text DEFAULT NULL)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_rows jsonb;
BEGIN
  IF auth.uid() IS NULL
     OR NOT public.has_permission('tuition','view')
     OR NOT public.has_permission('student_finance','view') THEN
    RAISE EXCEPTION 'Tuition adjustment request access is not authorized.' USING ERRCODE = '42501';
  END IF;
  IF p_status IS NOT NULL AND p_status NOT IN ('pending','approved','rejected','cancelled') THEN
    RAISE EXCEPTION 'Invalid adjustment request status.' USING ERRCODE = '22023';
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', r.id,
    'account_id', r.account_id,
    'installment_id', r.installment_id,
    'adjustment_type', r.adjustment_type,
    'calculation_type', r.calculation_type,
    'rate', r.rate::text,
    'amount', r.amount::text,
    'adjustment_policy_setting_id', r.adjustment_policy_setting_id,
    'currency_policy_setting_id', r.currency_policy_setting_id,
    'effective_from', r.effective_from,
    'effective_to', r.effective_to,
    'reason', r.reason,
    'policy_reference', r.policy_reference,
    'status', r.status,
    'can_cancel', r.requested_by = auth.uid(),
    'requested_at', r.requested_at,
    'reviewed_by', r.reviewed_by,
    'reviewed_at', r.reviewed_at,
    'approval_reference', r.approval_reference,
    'rejection_reason', r.rejection_reason,
    'student_number', s.student_number,
    'full_name', s.full_name,
    'installment_label', i.label,
    'due_date', i.due_date,
    'original_amount', i.original_amount::text,
    'currency', i.currency
  ) ORDER BY r.requested_at DESC), '[]'::jsonb)
  INTO v_rows
  FROM public.tuition_adjustment_requests AS r
  JOIN public.student_tuition_accounts AS a ON a.id = r.account_id
  JOIN public.students AS s ON s.id = a.student_id
  JOIN public.tuition_installments AS i ON i.id = r.installment_id
  WHERE (p_status IS NULL OR r.status = p_status)
    AND (
      public.has_permission('tuition','approve_adjustments')
      OR r.requested_by = (SELECT auth.uid())
    );

  RETURN v_rows;
END;
$function$;
ALTER FUNCTION public.get_tuition_adjustment_requests(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_adjustment_requests(text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_adjustment_requests(text) TO authenticated;
