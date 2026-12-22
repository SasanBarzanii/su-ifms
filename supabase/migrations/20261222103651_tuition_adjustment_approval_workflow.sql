-- Tuition adjustment requests require independent maker/checker decisions.
-- Existing adjustments are preserved as legacy_unverified; no historical approval is inferred.

INSERT INTO public.permissions(module,action,description)
VALUES ('tuition','approve_adjustments','Approve or reject Tuition financial adjustments independently of their creator')
ON CONFLICT (module,action) DO NOTHING;

ALTER TABLE public.tuition_adjustments
  ADD COLUMN status text NOT NULL DEFAULT 'legacy_unverified'
    CHECK (status IN ('pending','approved','rejected','legacy_unverified')),
  ADD COLUMN submitted_at timestamptz,
  ADD COLUMN adjustment_policy_setting_id uuid REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
  ADD COLUMN currency_policy_setting_id uuid REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT;
CREATE INDEX tuition_adjustments_pending_idx ON public.tuition_adjustments(status,submitted_at DESC) WHERE status='pending';
CREATE INDEX tuition_adjustments_policy_provenance_idx ON public.tuition_adjustments(adjustment_policy_setting_id,currency_policy_setting_id);
CREATE TABLE public.tuition_adjustment_decisions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), adjustment_id uuid NOT NULL UNIQUE REFERENCES public.tuition_adjustments(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK (decision IN ('approved','rejected')),
 decision_reference varchar(120) NOT NULL CHECK (length(btrim(decision_reference)) BETWEEN 1 AND 120),
 decision_reason text, decided_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now(),
 CHECK ((decision='approved' AND decision_reason IS NULL) OR (decision='rejected' AND decision_reason IS NOT NULL AND length(btrim(decision_reason)) BETWEEN 5 AND 1000))
);
CREATE INDEX tuition_adjustment_decisions_actor_idx ON public.tuition_adjustment_decisions(decided_by,decided_at DESC);
ALTER TABLE public.tuition_adjustment_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tuition_adjustment_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.tuition_adjustment_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.tuition_adjustment_decisions TO authenticated;
CREATE POLICY tuition_adjustment_decisions_select_permission ON public.tuition_adjustment_decisions FOR SELECT TO authenticated USING ((SELECT auth.uid()) IS NOT NULL AND public.has_permission('tuition','view'));
REVOKE ALL ON public.tuition_adjustments FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.tuition_adjustments TO authenticated;
DROP FUNCTION IF EXISTS public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text);

CREATE OR REPLACE FUNCTION private.guard_tuition_adjustment_decision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
  IF OLD.status = 'pending' AND NEW.status IN ('approved','rejected') THEN
    IF NOT EXISTS (
      SELECT 1
      FROM public.tuition_adjustment_decisions AS d
      WHERE d.adjustment_id = NEW.id
        AND d.decision = NEW.status
        AND d.decided_by = (SELECT auth.uid())
    ) THEN
      RAISE EXCEPTION 'A separate recorded approval or rejection decision is required.'
        USING ERRCODE = '23514';
    END IF;
  ELSIF OLD.status IS DISTINCT FROM NEW.status THEN
    RAISE EXCEPTION 'Invalid Tuition adjustment status transition.'
      USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;

ALTER FUNCTION private.guard_tuition_adjustment_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.guard_tuition_adjustment_decision() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_adjustment_policy_option_allowed(p_setting_id uuid, p_group text, p_value text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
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
REVOKE ALL ON FUNCTION private.tuition_adjustment_policy_option_allowed(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_adjustment_policy_requires_reference(p_setting_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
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
REVOKE ALL ON FUNCTION private.tuition_adjustment_policy_requires_reference(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_adjustment_policy_setting_id(p_on_date date)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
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
REVOKE ALL ON FUNCTION private.tuition_adjustment_policy_setting_id(date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_tuition_adjustment_policy_activation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_options jsonb;
  v_group text;
  v_item jsonb;
  v_count integer;
  v_distinct_count integer;
BEGIN
  IF NEW.setting_key <> 'tuition.adjustments' OR NEW.status <> 'active' THEN
    RETURN NEW;
  END IF;
  IF NEW.value_type <> 'json' OR NEW.value_text IS NULL THEN
    RAISE EXCEPTION 'Tuition adjustment options must be configured JSON before activation.'
      USING ERRCODE = '23514';
  END IF;
  v_options := NEW.value_text::jsonb;
  IF jsonb_typeof(v_options) IS DISTINCT FROM 'object' THEN
    RAISE EXCEPTION 'Tuition adjustment options must be a JSON object.'
      USING ERRCODE = '23514';
  END IF;
  IF jsonb_typeof(v_options -> 'require_policy_reference') IS DISTINCT FROM 'boolean' THEN
    RAISE EXCEPTION 'Choose explicitly whether Tuition adjustments require a policy reference.'
      USING ERRCODE = '23514';
  END IF;

  FOREACH v_group IN ARRAY ARRAY['adjustment_types','calculation_types']
  LOOP
    IF jsonb_typeof(v_options -> v_group) IS DISTINCT FROM 'array'
       OR jsonb_array_length(v_options -> v_group) = 0 THEN
      RAISE EXCEPTION 'Configure at least one Tuition % option before activation.', v_group
        USING ERRCODE = '23514';
    END IF;
    v_count := 0;
    FOR v_item IN SELECT value FROM jsonb_array_elements(v_options -> v_group)
    LOOP
      v_count := v_count + 1;
      IF jsonb_typeof(v_item) IS DISTINCT FROM 'string'
         OR NULLIF(btrim(v_item #>> '{}'),'') IS NULL THEN
        RAISE EXCEPTION 'Each Tuition % option must be a non-empty string.', v_group
          USING ERRCODE = '23514';
      END IF;
      IF (v_group = 'adjustment_types' AND v_item #>> '{}' NOT IN ('discount','waiver','increase'))
         OR (v_group = 'calculation_types' AND v_item #>> '{}' NOT IN ('percentage','fixed')) THEN
        RAISE EXCEPTION 'A Tuition adjustment option is not supported by this application.'
          USING ERRCODE = '23514';
      END IF;
    END LOOP;
    SELECT count(DISTINCT item #>> '{}')
      INTO v_distinct_count
    FROM jsonb_array_elements(v_options -> v_group) AS entries(item);
    IF v_count <> v_distinct_count THEN
      RAISE EXCEPTION 'Tuition % options must be unique.', v_group
        USING ERRCODE = '23514';
    END IF;
  END LOOP;
  RETURN NEW;
END;
$function$;

ALTER FUNCTION private.validate_tuition_adjustment_policy_activation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_tuition_adjustment_policy_activation() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.add_tuition_adjustment(p_account uuid, p_installment uuid, p_type text, p_calc text, p_rate numeric, p_from date, p_to date, p_reason text, p_policy text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  a public.student_tuition_accounts%ROWTYPE;
  i public.tuition_installments%ROWTYPE;
  v_base numeric;
  v_amount numeric;
  v_existing_adjustments numeric;
  v_id uuid;
  v_adjustment_policy_id uuid;
  v_currency_policy_id uuid;
  v_requires_policy_reference boolean;
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT public.has_permission('tuition','adjust') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;
  IF p_type NOT IN ('discount','waiver','increase')
     OR p_calc NOT IN ('percentage','fixed')
     OR p_rate IS NULL OR p_rate <= 0
     OR p_from IS NULL
     OR (p_to IS NOT NULL AND p_to < p_from)
     OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 5 AND 1000
     OR (p_policy IS NOT NULL AND length(p_policy) > 1000) THEN
    RAISE EXCEPTION 'Invalid Tuition adjustment request.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO a
  FROM public.student_tuition_accounts
  WHERE id = p_account AND status = 'active'
  FOR UPDATE;
  SELECT * INTO i
  FROM public.tuition_installments
  WHERE id = p_installment AND account_id = p_account AND installment_type = 'scheduled'
  FOR UPDATE;
  IF a.id IS NULL OR i.id IS NULL THEN
    RAISE EXCEPTION 'An active account and scheduled installment are required.'
      USING ERRCODE = 'P0002';
  END IF;
  IF EXISTS (SELECT 1 FROM public.tuition_payments WHERE installment_id = i.id) THEN
    RAISE EXCEPTION 'Paid installments cannot receive a new adjustment request.'
      USING ERRCODE = '22023';
  END IF;
  IF i.due_date < p_from OR (p_to IS NOT NULL AND i.due_date > p_to) THEN
    RAISE EXCEPTION 'Adjustment effective dates must include the installment due date.'
      USING ERRCODE = '22023';
  END IF;

  v_adjustment_policy_id := private.tuition_adjustment_policy_setting_id(p_from);
  IF v_adjustment_policy_id IS NULL
     OR NOT private.tuition_adjustment_policy_option_allowed(v_adjustment_policy_id,'adjustment_types',p_type)
     OR NOT private.tuition_adjustment_policy_option_allowed(v_adjustment_policy_id,'calculation_types',p_calc) THEN
    RAISE EXCEPTION 'No effective approved Tuition adjustment policy permits this adjustment type and calculation method.'
      USING ERRCODE = '22023';
  END IF;
  v_requires_policy_reference :=
    private.tuition_adjustment_policy_requires_reference(v_adjustment_policy_id);
  IF v_requires_policy_reference IS NULL THEN
    RAISE EXCEPTION 'The effective Tuition adjustment policy must explicitly define its policy-reference requirement.'
      USING ERRCODE = '22023';
  END IF;
  IF v_requires_policy_reference AND NULLIF(btrim(p_policy),'') IS NULL THEN
    RAISE EXCEPTION 'The effective Tuition adjustment policy requires a policy reference.'
      USING ERRCODE = '22023';
  END IF;

  v_currency_policy_id := a.currency_policy_setting_id;
  IF v_currency_policy_id IS NULL
     OR NOT private.tuition_policy_option_allowed(v_currency_policy_id,'currencies',a.currency) THEN
    RAISE EXCEPTION 'The assessed account has no valid currency-policy provenance. Review the account before requesting an adjustment.'
      USING ERRCODE = '22023';
  END IF;

  v_base := i.original_amount;
  v_amount := CASE WHEN p_calc = 'percentage'
    THEN round(v_base * p_rate / 100, 2)
    ELSE p_rate END;
  IF p_type = 'waiver' THEN
    v_amount := v_base;
  END IF;
  IF v_amount <= 0 OR v_amount > v_base THEN
    RAISE EXCEPTION 'Adjustment amount exceeds the scheduled installment amount.'
      USING ERRCODE = '22023';
  END IF;

  IF p_type IN ('discount','waiver') THEN
    SELECT COALESCE(sum(amount),0)
    INTO v_existing_adjustments
    FROM public.tuition_adjustments
    WHERE installment_id = i.id
      AND adjustment_type IN ('discount','waiver')
      AND status IN ('approved','legacy_unverified');
    IF v_existing_adjustments + v_amount > v_base THEN
      RAISE EXCEPTION 'Combined approved discounts cannot exceed the installment amount.'
        USING ERRCODE = '22023';
    END IF;
  END IF;

  INSERT INTO public.tuition_adjustments(
    account_id, installment_id, adjustment_type, calculation_type, rate, amount,
    currency, effective_from, effective_to, reason, policy_reference,
    approval_reference, created_by, status, submitted_at,
    adjustment_policy_setting_id, currency_policy_setting_id
  )
  VALUES (
    p_account, p_installment, p_type, p_calc, p_rate, v_amount,
    a.currency, p_from, p_to, btrim(p_reason), NULLIF(btrim(p_policy),''),
    NULL, (SELECT auth.uid()), 'pending', now(),
    v_adjustment_policy_id, v_currency_policy_id
  )
  RETURNING id INTO v_id;

  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES (
    (SELECT auth.uid()), 'TUITION_ADJUSTMENT_SUBMITTED', 'tuition',
    'tuition_adjustments', v_id, 'Tuition adjustment submitted for independent approval',
    jsonb_build_object(
      'account_id',p_account,'installment_id',p_installment,
      'type',p_type,'calculation',p_calc,'rate',p_rate::text,
      'amount',v_amount::text,'currency',a.currency,
      'adjustment_policy_setting_id',v_adjustment_policy_id,
      'currency_policy_setting_id',v_currency_policy_id,
      'effective_from',p_from,'effective_to',p_to
    )
  );
  RETURN v_id;
END;
$function$;

ALTER FUNCTION public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.approve_tuition_adjustment(p_adjustment uuid, p_decision_reference text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  a public.tuition_adjustments%ROWTYPE;
  i public.tuition_installments%ROWTYPE;
  v_base numeric;
  v_existing_adjustments numeric;
  v_seq integer;
  v_requires_policy_reference boolean;
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT public.has_permission('tuition','approve_adjustments') THEN
    RAISE EXCEPTION 'Tuition adjustment approval permission required.' USING ERRCODE = '42501';
  END IF;
  IF p_decision_reference IS NULL
     OR length(btrim(p_decision_reference)) NOT BETWEEN 1 AND 120 THEN
    RAISE EXCEPTION 'A valid adjustment decision reference is required.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO a
  FROM public.tuition_adjustments
  WHERE id = p_adjustment AND status = 'pending'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending Tuition adjustment not found.' USING ERRCODE = 'P0002';
  END IF;
  IF a.created_by = (SELECT auth.uid()) THEN
    RAISE EXCEPTION 'The adjustment requester cannot approve their own request.' USING ERRCODE = '42501';
  END IF;

  PERFORM 1 FROM public.student_tuition_accounts
  WHERE id = a.account_id AND status = 'active'
  FOR UPDATE;
  SELECT * INTO i
  FROM public.tuition_installments
  WHERE id = a.installment_id AND account_id = a.account_id
    AND installment_type = 'scheduled'
  FOR UPDATE;
  IF NOT FOUND OR i.id IS NULL THEN
    RAISE EXCEPTION 'The original scheduled installment is no longer available.'
      USING ERRCODE = 'P0002';
  END IF;
  IF EXISTS (SELECT 1 FROM public.tuition_payments WHERE installment_id = i.id) THEN
    RAISE EXCEPTION 'An installment with payments cannot receive an adjustment.'
      USING ERRCODE = '22023';
  END IF;
  IF i.due_date < a.effective_from
     OR (a.effective_to IS NOT NULL AND i.due_date > a.effective_to) THEN
    RAISE EXCEPTION 'The adjustment effective period no longer covers the installment due date.'
      USING ERRCODE = '22023';
  END IF;

  IF a.adjustment_policy_setting_id IS NULL
     OR NOT private.tuition_adjustment_policy_option_allowed(
       a.adjustment_policy_setting_id,'adjustment_types',a.adjustment_type)
     OR NOT private.tuition_adjustment_policy_option_allowed(
       a.adjustment_policy_setting_id,'calculation_types',a.calculation_type) THEN
    RAISE EXCEPTION 'The recorded adjustment policy version is missing or invalid.'
      USING ERRCODE = '22023';
  END IF;
  v_requires_policy_reference :=
    private.tuition_adjustment_policy_requires_reference(a.adjustment_policy_setting_id);
  IF v_requires_policy_reference IS NULL
     OR (v_requires_policy_reference AND NULLIF(btrim(a.policy_reference),'') IS NULL) THEN
    RAISE EXCEPTION 'The recorded adjustment policy requirements are not satisfied.'
      USING ERRCODE = '22023';
  END IF;
  IF a.currency_policy_setting_id IS NULL
     OR NOT private.tuition_policy_option_allowed(
       a.currency_policy_setting_id,'currencies',a.currency) THEN
    RAISE EXCEPTION 'The recorded currency policy version is missing or invalid.'
      USING ERRCODE = '22023';
  END IF;

  v_base := i.original_amount;
  IF a.amount <= 0 OR a.amount > v_base THEN
    RAISE EXCEPTION 'The stored adjustment amount is no longer valid for the installment.'
      USING ERRCODE = '22023';
  END IF;
  IF a.adjustment_type IN ('discount','waiver') THEN
    SELECT COALESCE(sum(amount),0)
    INTO v_existing_adjustments
    FROM public.tuition_adjustments
    WHERE installment_id = i.id
      AND adjustment_type IN ('discount','waiver')
      AND status IN ('approved','legacy_unverified');
    IF v_existing_adjustments + a.amount > v_base THEN
      RAISE EXCEPTION 'Combined approved discounts cannot exceed the installment amount.'
        USING ERRCODE = '22023';
    END IF;
  END IF;

  SELECT COALESCE(max(sequence_no),0)+1 INTO v_seq
  FROM public.tuition_installments
  WHERE account_id = a.account_id;

  INSERT INTO public.tuition_adjustment_decisions(
    adjustment_id,decision,decision_reference,decided_by
  )
  VALUES (a.id,'approved',btrim(p_decision_reference),(SELECT auth.uid()));

  UPDATE public.tuition_adjustments
  SET status = 'approved',
      approval_reference = btrim(p_decision_reference)
  WHERE id = a.id;

  INSERT INTO public.tuition_installments(
    account_id,sequence_no,installment_type,label,due_date,original_amount,currency
  )
  VALUES (
    a.account_id,v_seq,a.adjustment_type,
    upper(a.adjustment_type) || ' adjustment',a.effective_from,
    CASE WHEN a.adjustment_type = 'increase' THEN a.amount ELSE -a.amount END,
    a.currency
  );

  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES (
    (SELECT auth.uid()),'TUITION_ADJUSTMENT_APPROVED','tuition',
    'tuition_adjustments',a.id,'Tuition adjustment independently approved and applied',
    jsonb_build_object(
      'decision_reference',btrim(p_decision_reference),
      'adjustment_policy_setting_id',a.adjustment_policy_setting_id,
      'currency_policy_setting_id',a.currency_policy_setting_id,
      'amount',a.amount::text,'currency',a.currency
    )
  );
END;
$function$;

ALTER FUNCTION public.approve_tuition_adjustment(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.approve_tuition_adjustment(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.approve_tuition_adjustment(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_tuition_register(p_query text DEFAULT NULL::text, p_year text DEFAULT NULL::text, p_mode text DEFAULT NULL::text, p_status text DEFAULT NULL::text, p_start date DEFAULT NULL::date, p_end date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_rows jsonb;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;
  IF (p_query IS NOT NULL AND length(p_query)>80)
     OR (p_mode IS NOT NULL AND p_mode NOT IN ('morning','parallel','evening'))
     OR (p_status IS NOT NULL AND p_status NOT IN ('unpaid','partial','paid','overdue'))
     OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN
    RAISE EXCEPTION 'Invalid filters' USING ERRCODE = '22023';
  END IF;

  WITH q AS (
    SELECT
      a.id account_id,a.student_id,s.student_number,s.full_name,
      a.academic_year,a.currency,a.annual_fee::text annual_fee,
      e.faculty_name,e.department_name,e.study_mode,
      i.id installment_id,i.sequence_no,i.label,i.due_date,
      i.original_amount::text installment_amount,
      COALESCE((SELECT sum(p.amount) FROM public.tuition_payments p
        WHERE p.installment_id=i.id),0)::text paid_amount,
      CASE WHEN i.installment_type IN ('discount','waiver') THEN '0.00'
        ELSE (
          i.original_amount
          - COALESCE((SELECT sum(p.amount) FROM public.tuition_payments p
            WHERE p.installment_id=i.id),0)
          - COALESCE((SELECT sum(ad.amount) FROM public.tuition_adjustments ad
            WHERE ad.installment_id=i.id
              AND ad.adjustment_type IN ('discount','waiver')
              AND ad.status IN ('approved','legacy_unverified')),0)
        )::text
      END outstanding_amount,
      CASE
        WHEN i.original_amount
          - COALESCE((SELECT sum(ad.amount) FROM public.tuition_adjustments ad
            WHERE ad.installment_id=i.id
              AND ad.adjustment_type IN ('discount','waiver')
              AND ad.status IN ('approved','legacy_unverified')),0)
          <= COALESCE((SELECT sum(p.amount) FROM public.tuition_payments p
            WHERE p.installment_id=i.id),0) THEN 'paid'
        WHEN COALESCE((SELECT sum(p.amount) FROM public.tuition_payments p
          WHERE p.installment_id=i.id),0)>0 THEN 'partial'
        WHEN i.due_date<CURRENT_DATE THEN 'overdue'
        ELSE 'unpaid'
      END installment_status
    FROM public.student_tuition_accounts a
    JOIN public.students s ON s.id=a.student_id
    JOIN public.student_enrollments e ON e.id=a.enrollment_id
    JOIN public.tuition_installments i ON i.account_id=a.id
    WHERE a.status='active'
      AND (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%')
      AND (p_year IS NULL OR a.academic_year=p_year)
      AND (p_mode IS NULL OR e.study_mode=p_mode)
      AND (p_start IS NULL OR i.due_date>=p_start)
      AND (p_end IS NULL OR i.due_date<=p_end)
  )
  SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.due_date DESC,x.student_number,x.sequence_no),'[]'::jsonb)
  INTO v_rows
  FROM q x
  WHERE p_status IS NULL OR x.installment_status=p_status;
  RETURN jsonb_build_object('rows',v_rows,'count',jsonb_array_length(v_rows));
END;
$function$;

ALTER FUNCTION public.get_tuition_register(text,text,text,text,date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_register(text,text,text,text,date,date) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.get_tuition_register(text,text,text,text,date,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.record_tuition_payment(p_installment uuid, p_amount numeric, p_date date, p_method text, p_reference text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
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
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition','record_payments') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_date IS NULL
     OR p_method IS NULL OR (p_reference IS NOT NULL AND length(p_reference) > 120) THEN
    RAISE EXCEPTION 'Invalid payment' USING ERRCODE = '22023';
  END IF;

  v_method_policy_id := private.tuition_policy_setting_id(p_date);
  IF v_method_policy_id IS NULL
     OR NOT private.tuition_policy_option_allowed(v_method_policy_id,'payment_methods',p_method) THEN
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

  SELECT COALESCE(sum(amount),0) INTO v_paid
  FROM public.tuition_payments WHERE installment_id = i.id;
  SELECT COALESCE(sum(amount),0) INTO v_adjustments
  FROM public.tuition_adjustments
  WHERE installment_id = i.id
    AND adjustment_type IN ('discount','waiver')
    AND status IN ('approved','legacy_unverified');
  v_due := i.original_amount - v_paid - v_adjustments;
  IF v_due <= 0 OR p_amount > v_due THEN
    RAISE EXCEPTION 'Payment exceeds outstanding balance' USING ERRCODE = '22023';
  END IF;

  v_receipt := 'SU-TU-' || to_char(p_date,'YYYYMMDD') || '-'
    || lpad(nextval('public.tuition_receipt_number_seq')::text,8,'0');
  INSERT INTO public.tuition_payments(
    receipt_number,installment_id,amount,currency,payment_date,
    payment_method,reference_number,received_by,
    currency_policy_setting_id,payment_method_policy_setting_id
  )
  VALUES (
    v_receipt,i.id,p_amount,i.currency,p_date,p_method,
    NULLIF(btrim(p_reference),''),auth.uid(),
    v_currency_policy_id,v_method_policy_id
  )
  RETURNING id INTO v_id;

  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES (
    auth.uid(),'TUITION_PAYMENT_RECEIVED','tuition','tuition_payments',v_id,
    'Tuition payment received',
    jsonb_build_object(
      'receipt_number',v_receipt,'installment_id',i.id,
      'amount',p_amount::text,'currency',i.currency,
      'currency_policy_setting_id',v_currency_policy_id,
      'payment_date',p_date,'method',p_method,
      'payment_method_policy_setting_id',v_method_policy_id
    )
  );
  RETURN v_id;
END;
$function$;

ALTER FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.reject_tuition_adjustment(p_adjustment uuid, p_decision_reference text, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  a public.tuition_adjustments%ROWTYPE;
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT public.has_permission('tuition','approve_adjustments') THEN
    RAISE EXCEPTION 'Tuition adjustment decision permission required.' USING ERRCODE = '42501';
  END IF;
  IF p_decision_reference IS NULL
     OR length(btrim(p_decision_reference)) NOT BETWEEN 1 AND 120
     OR p_reason IS NULL
     OR length(btrim(p_reason)) NOT BETWEEN 5 AND 1000 THEN
    RAISE EXCEPTION 'A decision reference and rejection reason are required.' USING ERRCODE = '22023';
  END IF;
  SELECT * INTO a
  FROM public.tuition_adjustments
  WHERE id = p_adjustment AND status = 'pending'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending Tuition adjustment not found.' USING ERRCODE = 'P0002';
  END IF;
  IF a.created_by = (SELECT auth.uid()) THEN
    RAISE EXCEPTION 'The adjustment requester cannot reject their own request.' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.tuition_adjustment_decisions(
    adjustment_id,decision,decision_reference,decision_reason,decided_by
  )
  VALUES (a.id,'rejected',btrim(p_decision_reference),btrim(p_reason),(SELECT auth.uid()));

  UPDATE public.tuition_adjustments
  SET status = 'rejected',
      approval_reference = btrim(p_decision_reference)
  WHERE id = a.id;

  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES (
    (SELECT auth.uid()),'TUITION_ADJUSTMENT_REJECTED','tuition',
    'tuition_adjustments',a.id,'Tuition adjustment request rejected',
    jsonb_build_object(
      'decision_reference',btrim(p_decision_reference),
      'reason',btrim(p_reason),
      'adjustment_policy_setting_id',a.adjustment_policy_setting_id,
      'currency_policy_setting_id',a.currency_policy_setting_id
    )
  );
END;
$function$;

ALTER FUNCTION public.reject_tuition_adjustment(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.reject_tuition_adjustment(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

GRANT EXECUTE ON FUNCTION public.reject_tuition_adjustment(uuid,text,text) TO authenticated;

DROP TRIGGER IF EXISTS institutional_policy_validate_tuition_adjustment_activation ON public.institutional_policy_settings;
CREATE TRIGGER institutional_policy_validate_tuition_adjustment_activation BEFORE INSERT OR UPDATE ON public.institutional_policy_settings FOR EACH ROW WHEN (NEW.setting_key='tuition.adjustments' AND NEW.status='active') EXECUTE FUNCTION private.validate_tuition_adjustment_policy_activation();
DROP TRIGGER IF EXISTS tuition_adjustment_decision_guard ON public.tuition_adjustments;
CREATE TRIGGER tuition_adjustment_decision_guard BEFORE UPDATE OF status ON public.tuition_adjustments FOR EACH ROW EXECUTE FUNCTION private.guard_tuition_adjustment_decision();
