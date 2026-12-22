-- Tuition adjustments are requests until an independent approver applies them.
-- Legacy applied adjustments remain unchanged and are not assigned invented approvers.

INSERT INTO public.permissions(module, action, description)
VALUES ('tuition', 'approve_adjustments', 'Approve or reject tuition adjustment requests independently')
ON CONFLICT (module, action) DO NOTHING;

CREATE TABLE public.tuition_adjustment_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  account_id uuid NOT NULL REFERENCES public.student_tuition_accounts(id) ON DELETE RESTRICT,
  installment_id uuid NOT NULL REFERENCES public.tuition_installments(id) ON DELETE RESTRICT,
  adjustment_type text NOT NULL CHECK (adjustment_type IN ('discount','waiver','increase')),
  calculation_type text NOT NULL CHECK (calculation_type IN ('percentage','fixed')),
  rate numeric(9,4) NOT NULL CHECK (rate > 0),
  effective_from date NOT NULL,
  effective_to date,
  reason text NOT NULL CHECK (length(btrim(reason)) BETWEEN 5 AND 1000),
  policy_reference text,
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','cancelled')),
  requested_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
  requested_at timestamptz NOT NULL DEFAULT now(),
  reviewed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  reviewed_at timestamptz,
  approval_reference text,
  rejection_reason text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CHECK (effective_to IS NULL OR effective_to >= effective_from),
  CHECK (
    (status = 'pending' AND reviewed_by IS NULL AND reviewed_at IS NULL AND approval_reference IS NULL AND rejection_reason IS NULL)
    OR (status = 'approved' AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL
        AND NULLIF(btrim(approval_reference), '') IS NOT NULL AND rejection_reason IS NULL)
    OR (status = 'rejected' AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL
        AND approval_reference IS NULL AND NULLIF(btrim(rejection_reason), '') IS NOT NULL)
    OR (status = 'cancelled' AND reviewed_by IS NULL AND reviewed_at IS NULL
        AND approval_reference IS NULL AND rejection_reason IS NULL)
  )
);

ALTER TABLE public.tuition_adjustments
  ADD COLUMN request_id uuid UNIQUE
    REFERENCES public.tuition_adjustment_requests(id) ON DELETE RESTRICT,
  ADD COLUMN approved_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
  ADD COLUMN approved_at timestamptz;
ALTER TABLE public.tuition_adjustments
  ADD CONSTRAINT tuition_adjustments_approval_evidence_check CHECK (
    (request_id IS NULL AND approved_by IS NULL AND approved_at IS NULL)
    OR (request_id IS NOT NULL AND approved_by IS NOT NULL AND approved_at IS NOT NULL
     AND approved_by IS DISTINCT FROM created_by
     AND NULLIF(btrim(approval_reference), '') IS NOT NULL)
  );

CREATE INDEX tuition_adjustment_requests_status_date_idx
  ON public.tuition_adjustment_requests(status, requested_at DESC);
CREATE INDEX tuition_adjustment_requests_account_idx
  ON public.tuition_adjustment_requests(account_id, requested_at DESC);
CREATE INDEX tuition_adjustment_requests_installment_idx
  ON public.tuition_adjustment_requests(installment_id, status);

ALTER TABLE public.tuition_adjustment_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tuition_adjustment_requests FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.tuition_adjustment_requests
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.tuition_adjustment_requests TO authenticated;

DROP POLICY IF EXISTS tuition_adjustment_requests_select ON public.tuition_adjustment_requests;
CREATE POLICY tuition_adjustment_requests_select
  ON public.tuition_adjustment_requests
  FOR SELECT TO authenticated
  USING (public.has_permission('tuition','view') AND public.has_permission('student_finance','view'));

-- The old one-step RPC applied adjustments immediately and is no longer a
-- permitted entry point. Requests must pass through the approval workflow.
REVOKE ALL ON FUNCTION public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text)
  FROM PUBLIC, anon, authenticated, service_role;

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

  INSERT INTO public.tuition_adjustment_requests(
    account_id, installment_id, adjustment_type, calculation_type, rate,
    effective_from, effective_to, reason, policy_reference, requested_by
  )
  VALUES (
    p_account, p_installment, p_type, p_calc, p_rate,
    p_from, p_to, btrim(p_reason), NULLIF(btrim(p_policy), ''), auth.uid()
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
      'policy_reference', p_policy
    )
  );
  RETURN v_id;
END;
$function$;
ALTER FUNCTION public.request_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.request_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.request_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text)
  TO authenticated;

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

  v_base := v_installment.original_amount;
  v_amount := CASE
    WHEN v_request.calculation_type = 'percentage'
      THEN round(v_base * v_request.rate / 100, 2)
    ELSE v_request.rate
  END;
  IF v_request.adjustment_type = 'waiver' THEN
    v_amount := v_base;
  END IF;
  IF v_amount <= 0 OR v_amount > v_base THEN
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
    created_by, request_id, approved_by, approved_at
  )
  VALUES (
    v_request.account_id, v_request.installment_id, v_request.adjustment_type,
    v_request.calculation_type, v_request.rate, v_amount, v_account.currency,
    v_request.effective_from, v_request.effective_to, v_request.reason,
    v_request.policy_reference, btrim(p_approval_reference),
    v_request.requested_by, v_request.id, auth.uid(), pg_catalog.now()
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
      'approval_reference', btrim(p_approval_reference)
    )
  );
  RETURN v_adjustment_id;
END;
$function$;
ALTER FUNCTION public.approve_tuition_adjustment_request(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.approve_tuition_adjustment_request(uuid,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.approve_tuition_adjustment_request(uuid,text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.reject_tuition_adjustment_request(
  p_request uuid,
  p_rejection_reason text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request public.tuition_adjustment_requests%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition','approve_adjustments')
     OR NOT public.has_permission('tuition','view')
     OR NOT public.has_permission('student_finance','view') THEN
    RAISE EXCEPTION 'Tuition adjustment approval permission required.' USING ERRCODE = '42501';
  END IF;
  IF p_rejection_reason IS NULL OR length(btrim(p_rejection_reason)) NOT BETWEEN 5 AND 1000 THEN
    RAISE EXCEPTION 'A rejection reason is required.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_request
  FROM public.tuition_adjustment_requests
  WHERE id = p_request AND status = 'pending'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending tuition adjustment request not found.' USING ERRCODE = 'P0002';
  END IF;
  IF v_request.requested_by = auth.uid() THEN
    RAISE EXCEPTION 'The adjustment requester cannot reject the same request.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.tuition_adjustment_requests
  SET status = 'rejected',
      reviewed_by = auth.uid(),
      reviewed_at = pg_catalog.now(),
      rejection_reason = btrim(p_rejection_reason)
  WHERE id = v_request.id;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_ADJUSTMENT_REJECTED', 'tuition', 'tuition_adjustment_requests', v_request.id,
    'Tuition adjustment request rejected',
    jsonb_build_object('requester_id', v_request.requested_by, 'reason', btrim(p_rejection_reason))
  );
END;
$function$;
ALTER FUNCTION public.reject_tuition_adjustment_request(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.reject_tuition_adjustment_request(uuid,text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.reject_tuition_adjustment_request(uuid,text)
  TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_tuition_adjustment_request(p_request uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_request public.tuition_adjustment_requests%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition','adjust')
     OR NOT public.has_permission('tuition','view')
     OR NOT public.has_permission('student_finance','view') THEN
    RAISE EXCEPTION 'Tuition adjustment request permission required.' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_request
  FROM public.tuition_adjustment_requests
  WHERE id = p_request AND status = 'pending'
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pending tuition adjustment request not found.' USING ERRCODE = 'P0002';
  END IF;
  IF v_request.requested_by <> auth.uid() THEN
    RAISE EXCEPTION 'Only the requester can cancel a pending adjustment request.' USING ERRCODE = '42501';
  END IF;

  UPDATE public.tuition_adjustment_requests
  SET status = 'cancelled'
  WHERE id = v_request.id;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description)
  VALUES (
    auth.uid(), 'TUITION_ADJUSTMENT_CANCELLED', 'tuition', 'tuition_adjustment_requests', v_request.id,
    'Tuition adjustment request cancelled by requester'
  );
END;
$function$;
ALTER FUNCTION public.cancel_tuition_adjustment_request(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.cancel_tuition_adjustment_request(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.cancel_tuition_adjustment_request(uuid)
  TO authenticated;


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
  WHERE p_status IS NULL OR r.status = p_status;

  RETURN v_rows;
END;
$function$;
ALTER FUNCTION public.get_tuition_adjustment_requests(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_adjustment_requests(text)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_adjustment_requests(text)
  TO authenticated;
