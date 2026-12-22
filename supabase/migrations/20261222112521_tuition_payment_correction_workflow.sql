
-- Tuition payment corrections: refunds, payment reversals and receipt voids.
-- Receipt voids invalidate the receipt document only; they do not reverse the payment.
INSERT INTO public.permissions(module,action,description) VALUES
 ('tuition','request_payment_corrections','Request a Tuition refund, payment reversal or receipt void'),
 ('tuition','approve_payment_corrections','Independently approve or reject Tuition payment corrections')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.tuition_payment_correction_requests(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 payment_id uuid NOT NULL REFERENCES public.tuition_payments(id) ON DELETE RESTRICT,
 request_type text NOT NULL CHECK(request_type IN('refund','payment_reversal','receipt_void')),
 requested_amount numeric,
 currency text NOT NULL CHECK(length(btrim(currency))>0),
 refund_method text,
 reason_code text NOT NULL CHECK(length(btrim(reason_code)) BETWEEN 1 AND 120),
 reason_details text NOT NULL CHECK(length(btrim(reason_details)) BETWEEN 5 AND 1000),
 policy_reference text,
 supporting_document_reference text,
 settlement_evidence_reference text,
 request_date date NOT NULL DEFAULT CURRENT_DATE,
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 currency_policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 requested_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 status text NOT NULL DEFAULT 'pending' CHECK(status IN('pending','approved','rejected','cancelled')),
 reviewed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 reviewed_at timestamptz,
 approval_reference varchar(120),
 rejection_reason text,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(id,payment_id),
 CHECK(
  (request_type='refund' AND requested_amount IS NOT NULL AND requested_amount>0 AND refund_method IS NOT NULL AND length(btrim(refund_method))>0)
  OR (request_type IN('payment_reversal','receipt_void') AND requested_amount IS NULL AND refund_method IS NULL)
 ),
 CHECK(
  (status IN('pending','cancelled') AND reviewed_by IS NULL AND reviewed_at IS NULL AND approval_reference IS NULL AND rejection_reason IS NULL)
  OR (status='approved' AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL AND reviewed_by<>requested_by AND approval_reference IS NOT NULL AND length(btrim(approval_reference)) BETWEEN 1 AND 120 AND rejection_reason IS NULL)
  OR (status='rejected' AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL AND reviewed_by<>requested_by AND approval_reference IS NOT NULL AND length(btrim(approval_reference)) BETWEEN 1 AND 120 AND rejection_reason IS NOT NULL AND length(btrim(rejection_reason)) BETWEEN 5 AND 1000)
 )
);
CREATE UNIQUE INDEX tuition_payment_correction_one_pending_per_payment_idx ON public.tuition_payment_correction_requests(payment_id) WHERE status='pending';
CREATE INDEX tuition_payment_correction_requests_status_created_idx ON public.tuition_payment_correction_requests(status,created_at DESC);
CREATE INDEX tuition_payment_correction_requests_requested_by_idx ON public.tuition_payment_correction_requests(requested_by);
CREATE INDEX tuition_payment_correction_requests_reviewed_by_idx ON public.tuition_payment_correction_requests(reviewed_by);
CREATE INDEX tuition_payment_correction_requests_policy_idx ON public.tuition_payment_correction_requests(policy_setting_id);
CREATE INDEX tuition_payment_correction_requests_currency_policy_idx ON public.tuition_payment_correction_requests(currency_policy_setting_id);

CREATE TABLE public.tuition_payment_correction_events(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 payment_id uuid NOT NULL REFERENCES public.tuition_payments(id) ON DELETE RESTRICT,
 request_id uuid NOT NULL UNIQUE,
 event_type text NOT NULL CHECK(event_type IN('refund','payment_reversal','receipt_void')),
 amount numeric,
 currency text NOT NULL CHECK(length(btrim(currency))>0),
 refund_method text,
 reason_code text NOT NULL,
 reason_details text NOT NULL,
 policy_reference text,
 supporting_document_reference text,
 settlement_evidence_reference text,
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 currency_policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 event_date date NOT NULL DEFAULT CURRENT_DATE,
 requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 approved_at timestamptz NOT NULL DEFAULT now(),
 approval_reference varchar(120) NOT NULL CHECK(length(btrim(approval_reference)) BETWEEN 1 AND 120),
 created_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(request_id,payment_id) REFERENCES public.tuition_payment_correction_requests(id,payment_id) ON DELETE RESTRICT,
 CHECK(
  (event_type='refund' AND amount IS NOT NULL AND amount>0 AND refund_method IS NOT NULL AND length(btrim(refund_method))>0)
  OR (event_type='payment_reversal' AND amount IS NOT NULL AND amount>0 AND refund_method IS NULL)
  OR (event_type='receipt_void' AND amount IS NULL AND refund_method IS NULL)
 )
);
CREATE INDEX tuition_payment_correction_events_payment_idx ON public.tuition_payment_correction_events(payment_id,event_date DESC);
CREATE INDEX tuition_payment_correction_events_approved_by_idx ON public.tuition_payment_correction_events(approved_by);
CREATE INDEX tuition_payment_correction_events_policy_idx ON public.tuition_payment_correction_events(policy_setting_id);

ALTER TABLE public.tuition_payment_correction_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tuition_payment_correction_requests FORCE ROW LEVEL SECURITY;
ALTER TABLE public.tuition_payment_correction_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tuition_payment_correction_events FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.tuition_payment_correction_requests,public.tuition_payment_correction_events FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON public.tuition_payment_correction_requests,public.tuition_payment_correction_events TO authenticated;
CREATE POLICY tuition_payment_correction_requests_select ON public.tuition_payment_correction_requests FOR SELECT TO authenticated
USING(public.has_permission('tuition','view') AND public.has_permission('student_finance','view')
 AND (public.has_permission('tuition','approve_payment_corrections') OR requested_by=(SELECT auth.uid())));
CREATE POLICY tuition_payment_correction_events_select ON public.tuition_payment_correction_events FOR SELECT TO authenticated
USING(public.has_permission('tuition','view') AND public.has_permission('student_finance','view')
 AND (public.has_permission('tuition','approve_payment_corrections')
  OR EXISTS(SELECT 1 FROM public.tuition_payment_correction_requests r WHERE r.id=request_id AND r.requested_by=(SELECT auth.uid()))));

CREATE OR REPLACE FUNCTION private.tuition_payment_correction_policy_setting_id(p_on_date date)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $function$
 SELECT s.id FROM public.institutional_policy_settings s
 WHERE p_on_date IS NOT NULL AND s.setting_key='tuition.payment_corrections'
  AND s.status IN('active','superseded') AND s.value_type='json'
  AND s.effective_from<=p_on_date AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  AND jsonb_typeof(s.value_text::jsonb)='object'
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
$function$;
ALTER FUNCTION private.tuition_payment_correction_policy_setting_id(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_correction_policy_setting_id(date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_payment_correction_policy_option_allowed(p_setting_id uuid,p_group text,p_value text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $function$
 SELECT p_setting_id IS NOT NULL AND p_group IN('request_types','refund_methods','refund_reasons','reversal_reasons','receipt_void_reasons')
  AND NULLIF(btrim(p_value),'') IS NOT NULL
  AND EXISTS(SELECT 1 FROM public.institutional_policy_settings s
   CROSS JOIN LATERAL jsonb_array_elements(CASE WHEN s.value_type='json' AND jsonb_typeof(s.value_text::jsonb)='object'
    AND jsonb_typeof(s.value_text::jsonb->p_group)='array' THEN s.value_text::jsonb->p_group ELSE '[]'::jsonb END) x(item)
   WHERE s.id=p_setting_id AND s.setting_key='tuition.payment_corrections' AND s.status IN('active','superseded')
    AND jsonb_typeof(x.item)='string' AND x.item #>> '{}'=p_value);
$function$;
ALTER FUNCTION private.tuition_payment_correction_policy_option_allowed(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_correction_policy_option_allowed(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_payment_correction_policy_boolean(p_setting_id uuid,p_key text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $function$
 SELECT CASE WHEN s.id IS NULL THEN NULL WHEN jsonb_typeof(s.value_text::jsonb->p_key)='boolean'
  THEN (s.value_text::jsonb->>p_key)::boolean ELSE NULL END
 FROM public.institutional_policy_settings s WHERE s.id=p_setting_id AND s.setting_key='tuition.payment_corrections'
  AND s.status IN('active','superseded') AND s.value_type='json';
$function$;
ALTER FUNCTION private.tuition_payment_correction_policy_boolean(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_correction_policy_boolean(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_tuition_payment_correction_policy_activation()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE v jsonb;g text;item jsonb;n integer;d integer;required text[];
BEGIN
 IF NEW.setting_key<>'tuition.payment_corrections' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RAISE EXCEPTION 'Tuition payment-correction options must be configured JSON before activation.' USING ERRCODE='23514'; END IF;
 v:=NEW.value_text::jsonb;
 IF jsonb_typeof(v) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Tuition payment-correction options must be a JSON object.' USING ERRCODE='23514'; END IF;
 FOREACH g IN ARRAY ARRAY['require_policy_reference','require_supporting_document'] LOOP
  IF jsonb_typeof(v->g) IS DISTINCT FROM 'boolean' THEN RAISE EXCEPTION 'Choose explicitly whether payment corrections require %.',g USING ERRCODE='23514'; END IF;
 END LOOP;
 IF jsonb_typeof(v->'request_types') IS DISTINCT FROM 'array' OR jsonb_array_length(v->'request_types')=0 THEN
  RAISE EXCEPTION 'Configure at least one payment-correction request type before activation.' USING ERRCODE='23514';
 END IF;
 n:=0;
 FOR item IN SELECT value FROM jsonb_array_elements(v->'request_types') LOOP
  n:=n+1;
  IF jsonb_typeof(item) IS DISTINCT FROM 'string' OR item #>> '{}' NOT IN('refund','payment_reversal','receipt_void') THEN
   RAISE EXCEPTION 'Unsupported payment-correction request type.' USING ERRCODE='23514';
  END IF;
 END LOOP;
 SELECT count(DISTINCT x #>> '{}') INTO d FROM jsonb_array_elements(v->'request_types') x;
 IF n<>d THEN RAISE EXCEPTION 'Payment-correction request types must be unique.' USING ERRCODE='23514'; END IF;
 IF v->'request_types' @> '["refund"]'::jsonb THEN
  required:=ARRAY['allow_partial_refunds','allow_multiple_refunds','require_settlement_evidence','allow_refund_after_period_close'];
  FOREACH g IN ARRAY ARRAY['refund_methods','refund_reasons'] LOOP
   IF jsonb_typeof(v->g) IS DISTINCT FROM 'array' OR jsonb_array_length(v->g)=0 THEN RAISE EXCEPTION 'Configure at least one % before enabling refunds.',g USING ERRCODE='23514'; END IF;
   n:=0; FOR item IN SELECT value FROM jsonb_array_elements(v->g) LOOP
    n:=n+1; IF jsonb_typeof(item) IS DISTINCT FROM 'string' OR NULLIF(btrim(item #>> '{}'),'') IS NULL THEN RAISE EXCEPTION 'Each % option must be a non-empty string.',g USING ERRCODE='23514'; END IF;
   END LOOP;
   SELECT count(DISTINCT x #>> '{}') INTO d FROM jsonb_array_elements(v->g) x;
   IF n<>d THEN RAISE EXCEPTION '% options must be unique.',g USING ERRCODE='23514'; END IF;
  END LOOP;
  FOREACH g IN ARRAY required LOOP IF jsonb_typeof(v->g) IS DISTINCT FROM 'boolean' THEN RAISE EXCEPTION 'Choose explicitly whether % is enabled.',g USING ERRCODE='23514'; END IF; END LOOP;
 END IF;
 IF v->'request_types' @> '["payment_reversal"]'::jsonb THEN
  IF jsonb_typeof(v->'reversal_reasons') IS DISTINCT FROM 'array' OR jsonb_array_length(v->'reversal_reasons')=0
   OR jsonb_typeof(v->'allow_reversal_after_period_close') IS DISTINCT FROM 'boolean' THEN
   RAISE EXCEPTION 'Configure reversal reasons and the closed-period reversal rule.' USING ERRCODE='23514';
  END IF;
  n:=0;FOR item IN SELECT value FROM jsonb_array_elements(v->'reversal_reasons') LOOP n:=n+1;IF jsonb_typeof(item) IS DISTINCT FROM 'string' OR NULLIF(btrim(item #>> '{}'),'') IS NULL THEN RAISE EXCEPTION 'Reversal reasons must be non-empty strings.' USING ERRCODE='23514';END IF;END LOOP;
  SELECT count(DISTINCT x #>> '{}') INTO d FROM jsonb_array_elements(v->'reversal_reasons') x;IF n<>d THEN RAISE EXCEPTION 'Reversal reasons must be unique.' USING ERRCODE='23514';END IF;
 END IF;
 IF v->'request_types' @> '["receipt_void"]'::jsonb THEN
  IF jsonb_typeof(v->'receipt_void_reasons') IS DISTINCT FROM 'array' OR jsonb_array_length(v->'receipt_void_reasons')=0
   OR jsonb_typeof(v->'allow_receipt_void_after_period_close') IS DISTINCT FROM 'boolean' THEN
   RAISE EXCEPTION 'Configure receipt-void reasons and the closed-period receipt-void rule.' USING ERRCODE='23514';
  END IF;
  n:=0;FOR item IN SELECT value FROM jsonb_array_elements(v->'receipt_void_reasons') LOOP n:=n+1;IF jsonb_typeof(item) IS DISTINCT FROM 'string' OR NULLIF(btrim(item #>> '{}'),'') IS NULL THEN RAISE EXCEPTION 'Receipt-void reasons must be non-empty strings.' USING ERRCODE='23514';END IF;END LOOP;
  SELECT count(DISTINCT x #>> '{}') INTO d FROM jsonb_array_elements(v->'receipt_void_reasons') x;IF n<>d THEN RAISE EXCEPTION 'Receipt-void reasons must be unique.' USING ERRCODE='23514';END IF;
 END IF;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION private.validate_tuition_payment_correction_policy_activation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_tuition_payment_correction_policy_activation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_tuition_payment_correction_activation
BEFORE INSERT OR UPDATE ON public.institutional_policy_settings
FOR EACH ROW WHEN(NEW.setting_key='tuition.payment_corrections' AND NEW.status='active')
EXECUTE FUNCTION private.validate_tuition_payment_correction_policy_activation();

CREATE OR REPLACE FUNCTION private.tuition_payment_correction_request_guard()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION 'Tuition payment-correction requests cannot be deleted.' USING ERRCODE='23514'; END IF;
 IF OLD.status<>'pending' OR NEW.payment_id IS DISTINCT FROM OLD.payment_id OR NEW.request_type IS DISTINCT FROM OLD.request_type
  OR NEW.requested_amount IS DISTINCT FROM OLD.requested_amount OR NEW.currency IS DISTINCT FROM OLD.currency
  OR NEW.refund_method IS DISTINCT FROM OLD.refund_method OR NEW.reason_code IS DISTINCT FROM OLD.reason_code
  OR NEW.reason_details IS DISTINCT FROM OLD.reason_details OR NEW.policy_reference IS DISTINCT FROM OLD.policy_reference
  OR NEW.supporting_document_reference IS DISTINCT FROM OLD.supporting_document_reference
  OR NEW.settlement_evidence_reference IS DISTINCT FROM OLD.settlement_evidence_reference
  OR NEW.request_date IS DISTINCT FROM OLD.request_date OR NEW.policy_setting_id IS DISTINCT FROM OLD.policy_setting_id
  OR NEW.currency_policy_setting_id IS DISTINCT FROM OLD.currency_policy_setting_id
  OR NEW.requested_by IS DISTINCT FROM OLD.requested_by OR NEW.created_at IS DISTINCT FROM OLD.created_at
  OR NEW.status NOT IN('approved','rejected','cancelled') THEN
  RAISE EXCEPTION 'Only a pending correction request may receive one final decision; request details are immutable.' USING ERRCODE='23514';
 END IF;
 IF NEW.status='approved' AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.request_id=OLD.id AND e.approved_by=NEW.reviewed_by) THEN
  RAISE EXCEPTION 'Independent approval event is required.' USING ERRCODE='23514';
 END IF;
 IF NEW.status='cancelled' AND OLD.requested_by IS DISTINCT FROM (SELECT auth.uid()) THEN RAISE EXCEPTION 'Only the requester may cancel a pending correction.' USING ERRCODE='42501'; END IF;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION private.tuition_payment_correction_request_guard() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_correction_request_guard() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER tuition_payment_correction_request_guard BEFORE UPDATE OR DELETE ON public.tuition_payment_correction_requests
FOR EACH ROW EXECUTE FUNCTION private.tuition_payment_correction_request_guard();

CREATE OR REPLACE FUNCTION private.tuition_payment_correction_event_immutable()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
BEGIN RAISE EXCEPTION 'Tuition payment-correction events are immutable.' USING ERRCODE='23514'; END;
$function$;
ALTER FUNCTION private.tuition_payment_correction_event_immutable() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_correction_event_immutable() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER tuition_payment_correction_event_immutable BEFORE UPDATE OR DELETE ON public.tuition_payment_correction_events
FOR EACH ROW EXECUTE FUNCTION private.tuition_payment_correction_event_immutable();

CREATE OR REPLACE FUNCTION private.tuition_payment_net_paid_for_installment(p_installment uuid)
RETURNS numeric LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $function$
DECLARE gross numeric;corrections numeric;
BEGIN
 SELECT COALESCE(sum(p.amount),0) INTO gross FROM public.tuition_payments p WHERE p.installment_id=p_installment;
 SELECT COALESCE(sum(e.amount),0) INTO corrections FROM public.tuition_payment_correction_events e
 JOIN public.tuition_payments p ON p.id=e.payment_id
 WHERE p.installment_id=p_installment AND e.event_type IN('refund','payment_reversal');
 IF corrections>gross THEN RAISE EXCEPTION 'Payment corrections exceed recorded payments.' USING ERRCODE='23514'; END IF;
 RETURN gross-corrections;
END;
$function$;
ALTER FUNCTION private.tuition_payment_net_paid_for_installment(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_net_paid_for_installment(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.tuition_payment_net_paid_for_installment(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.request_tuition_payment_correction(
 p_payment uuid,p_type text,p_amount numeric,p_refund_method text,p_reason_code text,p_reason_details text,
 p_policy_reference text,p_supporting_document_reference text,p_settlement_evidence_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE
 p public.tuition_payments%ROWTYPE;inst uuid;policy_id uuid;currency_policy_id uuid;
 original_period text;current_period text;refunded numeric;remaining numeric;
 require_policy boolean;require_doc boolean;require_settlement boolean;partial_ok boolean;multiple_ok boolean;closed_ok boolean;new_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','request_payment_corrections')
  OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501'; END IF;
 IF p_payment IS NULL OR p_type NOT IN('refund','payment_reversal','receipt_void')
  OR p_reason_details IS NULL OR length(btrim(p_reason_details)) NOT BETWEEN 5 AND 1000
  OR (p_policy_reference IS NOT NULL AND length(p_policy_reference)>1000)
  OR (p_supporting_document_reference IS NOT NULL AND length(p_supporting_document_reference)>1024)
  OR (p_settlement_evidence_reference IS NOT NULL AND length(p_settlement_evidence_reference)>1024) THEN RAISE EXCEPTION 'Invalid payment-correction request.' USING ERRCODE='22023'; END IF;
 SELECT installment_id INTO inst FROM public.tuition_payments WHERE id=p_payment;
 IF inst IS NULL THEN RAISE EXCEPTION 'Original payment not found.' USING ERRCODE='P0002'; END IF;
 PERFORM 1 FROM public.tuition_installments WHERE id=inst FOR UPDATE;
 SELECT * INTO p FROM public.tuition_payments WHERE id=p_payment FOR UPDATE;
 IF p.id IS NULL THEN RAISE EXCEPTION 'Original payment not found.' USING ERRCODE='P0002'; END IF;
 IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_requests WHERE payment_id=p_payment AND status='pending') THEN RAISE EXCEPTION 'A pending correction request already exists for this receipt.' USING ERRCODE='23505'; END IF;
 policy_id:=private.tuition_payment_correction_policy_setting_id(CURRENT_DATE);
 IF policy_id IS NULL OR NOT private.tuition_payment_correction_policy_option_allowed(policy_id,'request_types',p_type) THEN RAISE EXCEPTION 'No effective approved policy permits this correction type.' USING ERRCODE='22023'; END IF;
 require_policy:=private.tuition_payment_correction_policy_boolean(policy_id,'require_policy_reference');
 require_doc:=private.tuition_payment_correction_policy_boolean(policy_id,'require_supporting_document');
 IF require_policy IS NULL OR require_doc IS NULL THEN RAISE EXCEPTION 'Payment-correction policy reference and document requirements must be explicit.' USING ERRCODE='22023'; END IF;
 IF require_policy AND NULLIF(btrim(p_policy_reference),'') IS NULL THEN RAISE EXCEPTION 'A policy reference is required.' USING ERRCODE='22023'; END IF;
 IF require_doc AND NULLIF(btrim(p_supporting_document_reference),'') IS NULL THEN RAISE EXCEPTION 'Supporting-document evidence is required.' USING ERRCODE='22023'; END IF;
 currency_policy_id:=p.currency_policy_setting_id;
 IF currency_policy_id IS NULL OR NOT private.tuition_policy_option_allowed(currency_policy_id,'currencies',p.currency) THEN RAISE EXCEPTION 'Original payment currency-policy provenance is missing or invalid.' USING ERRCODE='22023'; END IF;
 SELECT status INTO original_period FROM public.accounting_periods WHERE p.payment_date BETWEEN start_date AND end_date ORDER BY start_date DESC LIMIT 1;
 SELECT status INTO current_period FROM public.accounting_periods WHERE CURRENT_DATE BETWEEN start_date AND end_date ORDER BY start_date DESC LIMIT 1;
 IF original_period IS NULL OR current_period IS DISTINCT FROM 'open' THEN RAISE EXCEPTION 'An original payment period and a current open accounting period are required.' USING ERRCODE='22023'; END IF;

 IF p_type='refund' THEN
  IF p_amount IS NULL OR p_amount<=0 OR NOT private.tuition_payment_correction_policy_option_allowed(policy_id,'refund_methods',p_refund_method)
   OR NOT private.tuition_payment_correction_policy_option_allowed(policy_id,'refund_reasons',p_reason_code) THEN RAISE EXCEPTION 'Refund amount, method or reason is not permitted by policy.' USING ERRCODE='22023'; END IF;
  require_settlement:=private.tuition_payment_correction_policy_boolean(policy_id,'require_settlement_evidence');
  partial_ok:=private.tuition_payment_correction_policy_boolean(policy_id,'allow_partial_refunds');
  multiple_ok:=private.tuition_payment_correction_policy_boolean(policy_id,'allow_multiple_refunds');
  closed_ok:=private.tuition_payment_correction_policy_boolean(policy_id,'allow_refund_after_period_close');
  IF require_settlement IS NULL OR partial_ok IS NULL OR multiple_ok IS NULL OR closed_ok IS NULL THEN RAISE EXCEPTION 'Refund policy is incomplete.' USING ERRCODE='22023'; END IF;
  IF require_settlement AND NULLIF(btrim(p_settlement_evidence_reference),'') IS NULL THEN RAISE EXCEPTION 'Settlement evidence is required by policy.' USING ERRCODE='22023'; END IF;
  IF original_period IN('closed','locked') AND NOT closed_ok THEN RAISE EXCEPTION 'Policy does not permit refunds against a closed or locked original period.' USING ERRCODE='22023'; END IF;
  IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type IN('payment_reversal','receipt_void')) THEN RAISE EXCEPTION 'A reversed or voided receipt cannot be refunded.' USING ERRCODE='22023'; END IF;
  SELECT COALESCE(sum(amount),0) INTO refunded FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='refund';
  remaining:=p.amount-refunded;
  IF remaining<=0 OR p_amount>remaining THEN RAISE EXCEPTION 'Refund amount exceeds the remaining refundable amount.' USING ERRCODE='22023'; END IF;
  IF refunded>0 AND NOT multiple_ok THEN RAISE EXCEPTION 'Policy does not permit multiple refunds for one receipt.' USING ERRCODE='22023'; END IF;
  IF NOT partial_ok AND p_amount<>remaining THEN RAISE EXCEPTION 'Policy requires a full refund of the remaining amount.' USING ERRCODE='22023'; END IF;
 ELSIF p_type='payment_reversal' THEN
  IF p_amount IS NOT NULL OR p_refund_method IS NOT NULL OR NOT private.tuition_payment_correction_policy_option_allowed(policy_id,'reversal_reasons',p_reason_code) THEN RAISE EXCEPTION 'Invalid payment-reversal request.' USING ERRCODE='22023'; END IF;
  closed_ok:=private.tuition_payment_correction_policy_boolean(policy_id,'allow_reversal_after_period_close');
  IF closed_ok IS NULL OR (original_period IN('closed','locked') AND NOT closed_ok) THEN RAISE EXCEPTION 'Policy does not permit this payment reversal.' USING ERRCODE='22023'; END IF;
  IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p_payment) THEN RAISE EXCEPTION 'A receipt with prior correction events cannot be reversed.' USING ERRCODE='22023'; END IF;
 ELSE
  IF p_amount IS NOT NULL OR p_refund_method IS NOT NULL OR NOT private.tuition_payment_correction_policy_option_allowed(policy_id,'receipt_void_reasons',p_reason_code) THEN RAISE EXCEPTION 'Invalid receipt-void request.' USING ERRCODE='22023'; END IF;
  closed_ok:=private.tuition_payment_correction_policy_boolean(policy_id,'allow_receipt_void_after_period_close');
  IF closed_ok IS NULL OR (original_period IN('closed','locked') AND NOT closed_ok) THEN RAISE EXCEPTION 'Policy does not permit this receipt void.' USING ERRCODE='22023'; END IF;
  IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p_payment) THEN RAISE EXCEPTION 'A receipt with prior correction events cannot be voided.' USING ERRCODE='22023'; END IF;
 END IF;
 INSERT INTO public.tuition_payment_correction_requests(payment_id,request_type,requested_amount,currency,refund_method,reason_code,reason_details,
  policy_reference,supporting_document_reference,settlement_evidence_reference,request_date,policy_setting_id,currency_policy_setting_id,requested_by)
 VALUES(p_payment,p_type,p_amount,p.currency,NULLIF(btrim(p_refund_method),''),btrim(p_reason_code),btrim(p_reason_details),
  NULLIF(btrim(p_policy_reference),''),NULLIF(btrim(p_supporting_document_reference),''),NULLIF(btrim(p_settlement_evidence_reference),''),
  CURRENT_DATE,policy_id,currency_policy_id,auth.uid()) RETURNING id INTO new_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'TUITION_PAYMENT_CORRECTION_REQUESTED','tuition','tuition_payment_correction_requests',new_id,
  'Tuition payment correction submitted for independent approval',jsonb_build_object('payment_id',p_payment,'request_type',p_type,'amount',p_amount::text,
   'currency',p.currency,'policy_setting_id',policy_id,'currency_policy_setting_id',currency_policy_id,'request_date',CURRENT_DATE));
 RETURN new_id;
END;
$function$;
ALTER FUNCTION public.request_tuition_payment_correction(uuid,text,numeric,text,text,text,text,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.request_tuition_payment_correction(uuid,text,numeric,text,text,text,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.request_tuition_payment_correction(uuid,text,numeric,text,text,text,text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.approve_tuition_payment_correction(p_request uuid,p_approval_reference text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE
 r public.tuition_payment_correction_requests%ROWTYPE;p public.tuition_payments%ROWTYPE;pid uuid;inst uuid;
 original_period text;current_period text;refunded numeric;remaining numeric;
 req_policy boolean;req_doc boolean;req_settlement boolean;partial_ok boolean;multiple_ok boolean;closed_ok boolean;event_amount numeric;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','approve_payment_corrections')
  OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Payment-correction approval permission required.' USING ERRCODE='42501'; END IF;
 IF p_request IS NULL OR p_approval_reference IS NULL OR length(btrim(p_approval_reference)) NOT BETWEEN 1 AND 120 THEN RAISE EXCEPTION 'A valid request and approval reference are required.' USING ERRCODE='22023'; END IF;
 SELECT payment_id INTO pid FROM public.tuition_payment_correction_requests WHERE id=p_request;
 IF pid IS NULL THEN RAISE EXCEPTION 'Pending payment-correction request not found.' USING ERRCODE='P0002'; END IF;
 SELECT installment_id INTO inst FROM public.tuition_payments WHERE id=pid;
 IF inst IS NULL THEN RAISE EXCEPTION 'Original payment not found.' USING ERRCODE='P0002'; END IF;
 PERFORM 1 FROM public.tuition_installments WHERE id=inst FOR UPDATE;
 SELECT * INTO p FROM public.tuition_payments WHERE id=pid FOR UPDATE;
 SELECT * INTO r FROM public.tuition_payment_correction_requests WHERE id=p_request FOR UPDATE;
 IF r.id IS NULL OR r.status<>'pending' THEN RAISE EXCEPTION 'Pending correction request not found.' USING ERRCODE='P0002'; END IF;
 IF r.requested_by=auth.uid() THEN RAISE EXCEPTION 'The requester cannot approve their own correction.' USING ERRCODE='42501'; END IF;
 IF r.currency IS DISTINCT FROM p.currency OR r.currency_policy_setting_id IS DISTINCT FROM p.currency_policy_setting_id
  OR NOT private.tuition_policy_option_allowed(r.currency_policy_setting_id,'currencies',r.currency) THEN RAISE EXCEPTION 'Original payment currency-policy provenance is invalid.' USING ERRCODE='22023'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.institutional_policy_settings s WHERE s.id=r.policy_setting_id AND s.setting_key='tuition.payment_corrections'
  AND s.status IN('active','superseded') AND s.value_type='json' AND s.effective_from<=r.request_date
  AND (s.effective_to IS NULL OR s.effective_to>=r.request_date)) THEN RAISE EXCEPTION 'Recorded payment-correction policy version is invalid.' USING ERRCODE='22023'; END IF;
 IF NOT private.tuition_payment_correction_policy_option_allowed(r.policy_setting_id,'request_types',r.request_type) THEN RAISE EXCEPTION 'Recorded policy does not permit this correction type.' USING ERRCODE='22023'; END IF;
 req_policy:=private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'require_policy_reference');
 req_doc:=private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'require_supporting_document');
 IF req_policy IS NULL OR req_doc IS NULL OR (req_policy AND r.policy_reference IS NULL) OR (req_doc AND r.supporting_document_reference IS NULL) THEN RAISE EXCEPTION 'Recorded policy reference/document requirements are not satisfied.' USING ERRCODE='22023'; END IF;
 SELECT status INTO original_period FROM public.accounting_periods WHERE p.payment_date BETWEEN start_date AND end_date ORDER BY start_date DESC LIMIT 1;
 SELECT status INTO current_period FROM public.accounting_periods WHERE CURRENT_DATE BETWEEN start_date AND end_date ORDER BY start_date DESC LIMIT 1;
 IF original_period IS NULL OR current_period IS DISTINCT FROM 'open' THEN RAISE EXCEPTION 'Original payment period or current open period is unavailable.' USING ERRCODE='22023'; END IF;
 IF r.request_type='refund' THEN
  IF NOT private.tuition_payment_correction_policy_option_allowed(r.policy_setting_id,'refund_methods',r.refund_method)
   OR NOT private.tuition_payment_correction_policy_option_allowed(r.policy_setting_id,'refund_reasons',r.reason_code) THEN RAISE EXCEPTION 'Recorded policy does not permit this refund method or reason.' USING ERRCODE='22023'; END IF;
  req_settlement:=private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'require_settlement_evidence');
  partial_ok:=private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'allow_partial_refunds');
  multiple_ok:=private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'allow_multiple_refunds');
  closed_ok:=private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'allow_refund_after_period_close');
  IF req_settlement IS NULL OR partial_ok IS NULL OR multiple_ok IS NULL OR closed_ok IS NULL OR (req_settlement AND r.settlement_evidence_reference IS NULL) THEN RAISE EXCEPTION 'Recorded refund policy requirements are incomplete.' USING ERRCODE='22023'; END IF;
  IF original_period IN('closed','locked') AND NOT closed_ok THEN RAISE EXCEPTION 'Recorded policy does not permit refund against a closed period.' USING ERRCODE='22023'; END IF;
  IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p.id AND event_type IN('payment_reversal','receipt_void')) THEN RAISE EXCEPTION 'A reversed or voided receipt cannot be refunded.' USING ERRCODE='22023'; END IF;
  SELECT COALESCE(sum(amount),0) INTO refunded FROM public.tuition_payment_correction_events WHERE payment_id=p.id AND event_type='refund';
  remaining:=p.amount-refunded;
  IF remaining<=0 OR r.requested_amount IS NULL OR r.requested_amount>remaining THEN RAISE EXCEPTION 'Refund exceeds the remaining refundable amount.' USING ERRCODE='22023'; END IF;
  IF refunded>0 AND NOT multiple_ok THEN RAISE EXCEPTION 'Recorded policy does not permit multiple refunds.' USING ERRCODE='22023'; END IF;
  IF NOT partial_ok AND r.requested_amount<>remaining THEN RAISE EXCEPTION 'Recorded policy requires a full refund of the remaining amount.' USING ERRCODE='22023'; END IF;
  event_amount:=r.requested_amount;
 ELSIF r.request_type='payment_reversal' THEN
  IF NOT private.tuition_payment_correction_policy_option_allowed(r.policy_setting_id,'reversal_reasons',r.reason_code) THEN RAISE EXCEPTION 'Recorded policy does not permit this reversal reason.' USING ERRCODE='22023'; END IF;
  closed_ok:=private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'allow_reversal_after_period_close');
  IF closed_ok IS NULL OR (original_period IN('closed','locked') AND NOT closed_ok) THEN RAISE EXCEPTION 'Recorded policy does not permit this reversal.' USING ERRCODE='22023'; END IF;
  IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p.id) THEN RAISE EXCEPTION 'Receipt with prior correction events cannot be reversed.' USING ERRCODE='22023'; END IF;
  event_amount:=p.amount;
 ELSE
  IF NOT private.tuition_payment_correction_policy_option_allowed(r.policy_setting_id,'receipt_void_reasons',r.reason_code) THEN RAISE EXCEPTION 'Recorded policy does not permit this void reason.' USING ERRCODE='22023'; END IF;
  closed_ok:=private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'allow_receipt_void_after_period_close');
  IF closed_ok IS NULL OR (original_period IN('closed','locked') AND NOT closed_ok) THEN RAISE EXCEPTION 'Recorded policy does not permit this receipt void.' USING ERRCODE='22023'; END IF;
  IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p.id) THEN RAISE EXCEPTION 'Receipt with prior correction events cannot be voided.' USING ERRCODE='22023'; END IF;
  event_amount:=NULL;
 END IF;
 INSERT INTO public.tuition_payment_correction_events(payment_id,request_id,event_type,amount,currency,refund_method,reason_code,reason_details,
  policy_reference,supporting_document_reference,settlement_evidence_reference,policy_setting_id,currency_policy_setting_id,
  event_date,requested_by,approved_by,approved_at,approval_reference)
 VALUES(p.id,r.id,r.request_type,event_amount,p.currency,r.refund_method,r.reason_code,r.reason_details,r.policy_reference,
  r.supporting_document_reference,r.settlement_evidence_reference,r.policy_setting_id,r.currency_policy_setting_id,
  CURRENT_DATE,r.requested_by,auth.uid(),now(),btrim(p_approval_reference));
 UPDATE public.tuition_payment_correction_requests SET status='approved',reviewed_by=auth.uid(),reviewed_at=now(),approval_reference=btrim(p_approval_reference) WHERE id=r.id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'TUITION_PAYMENT_CORRECTION_APPROVED','tuition','tuition_payment_correction_requests',r.id,
  'Tuition payment correction independently approved and applied',
  jsonb_build_object('payment_id',p.id,'request_type',r.request_type,'amount',event_amount::text,'currency',p.currency,
   'policy_setting_id',r.policy_setting_id,'currency_policy_setting_id',r.currency_policy_setting_id,'approval_reference',btrim(p_approval_reference)));
END;
$function$;
ALTER FUNCTION public.approve_tuition_payment_correction(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.approve_tuition_payment_correction(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.approve_tuition_payment_correction(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.reject_tuition_payment_correction(p_request uuid,p_decision_reference text,p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE r public.tuition_payment_correction_requests%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','approve_payment_corrections') OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501'; END IF;
 IF p_request IS NULL OR p_decision_reference IS NULL OR length(btrim(p_decision_reference)) NOT BETWEEN 1 AND 120 OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 5 AND 1000 THEN RAISE EXCEPTION 'Decision reference and rejection reason are required.' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.tuition_payment_correction_requests WHERE id=p_request AND status='pending' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Pending correction request not found.' USING ERRCODE='P0002'; END IF;
 IF r.requested_by=auth.uid() THEN RAISE EXCEPTION 'The requester cannot reject their own correction.' USING ERRCODE='42501'; END IF;
 UPDATE public.tuition_payment_correction_requests SET status='rejected',reviewed_by=auth.uid(),reviewed_at=now(),approval_reference=btrim(p_decision_reference),rejection_reason=btrim(p_reason) WHERE id=r.id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'TUITION_PAYMENT_CORRECTION_REJECTED','tuition','tuition_payment_correction_requests',r.id,'Tuition payment correction rejected',jsonb_build_object('payment_id',r.payment_id,'reason',btrim(p_reason),'decision_reference',btrim(p_decision_reference)));
END;
$function$;
ALTER FUNCTION public.reject_tuition_payment_correction(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.reject_tuition_payment_correction(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reject_tuition_payment_correction(uuid,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.cancel_tuition_payment_correction(p_request uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE r public.tuition_payment_correction_requests%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','request_payment_corrections') OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501'; END IF;
 SELECT * INTO r FROM public.tuition_payment_correction_requests WHERE id=p_request AND status='pending' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Pending correction request not found.' USING ERRCODE='P0002'; END IF;
 IF r.requested_by<>auth.uid() THEN RAISE EXCEPTION 'Only the requester may cancel a pending correction.' USING ERRCODE='42501'; END IF;
 UPDATE public.tuition_payment_correction_requests SET status='cancelled' WHERE id=r.id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'TUITION_PAYMENT_CORRECTION_CANCELLED','tuition','tuition_payment_correction_requests',r.id,'Tuition payment correction cancelled',jsonb_build_object('payment_id',r.payment_id,'request_type',r.request_type));
END;
$function$;
ALTER FUNCTION public.cancel_tuition_payment_correction(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.cancel_tuition_payment_correction(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.cancel_tuition_payment_correction(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_tuition_payment_correction_requests(p_status text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE rows jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501'; END IF;
 IF p_status IS NOT NULL AND p_status NOT IN('pending','approved','rejected','cancelled') THEN RAISE EXCEPTION 'Invalid status.' USING ERRCODE='22023'; END IF;
 SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC),'[]'::jsonb) INTO rows
 FROM (
  SELECT r.id,r.payment_id,r.request_type,r.requested_amount::text AS amount,r.currency,r.refund_method,r.reason_code,r.reason_details,
   r.policy_reference,r.supporting_document_reference,r.settlement_evidence_reference,r.request_date,r.status,r.requested_by,
   r.reviewed_by,r.reviewed_at,r.approval_reference,r.rejection_reason,r.created_at,
   p.receipt_number,p.amount::text AS original_payment_amount,p.payment_date,s.student_number,s.full_name,i.label AS installment_label,
   (r.status='pending' AND r.requested_by=auth.uid()) AS can_cancel,
   (r.status='pending' AND public.has_permission('tuition','approve_payment_corrections') AND r.requested_by<>auth.uid()) AS can_approve
  FROM public.tuition_payment_correction_requests r
  JOIN public.tuition_payments p ON p.id=r.payment_id
  JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id
  JOIN public.students s ON s.id=a.student_id
  WHERE (p_status IS NULL OR r.status=p_status)
   AND (public.has_permission('tuition','approve_payment_corrections') OR r.requested_by=auth.uid())
 ) x;
 RETURN jsonb_build_object('rows',rows,'count',jsonb_array_length(rows));
END;
$function$;
ALTER FUNCTION public.get_tuition_payment_correction_requests(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_payment_correction_requests(text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_payment_correction_requests(text) TO authenticated;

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

CREATE OR REPLACE FUNCTION public.get_tuition_register(p_query text DEFAULT NULL,p_year text DEFAULT NULL,p_mode text DEFAULT NULL,p_status text DEFAULT NULL,p_start date DEFAULT NULL,p_end date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE v_rows jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF (p_query IS NOT NULL AND length(p_query)>80) OR (p_mode IS NOT NULL AND p_mode NOT IN('morning','parallel','evening')) OR (p_status IS NOT NULL AND p_status NOT IN('unpaid','partial','paid','overdue')) OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid filters' USING ERRCODE='22023';END IF;
 WITH q AS(SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,a.annual_fee::text annual_fee,e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.sequence_no,i.label,i.due_date,i.original_amount::text installment_amount,
 private.tuition_payment_net_paid_for_installment(i.id)::text paid_amount,
 CASE WHEN i.installment_type IN('discount','waiver') THEN '0.00' ELSE (i.original_amount-private.tuition_payment_net_paid_for_installment(i.id)-coalesce((SELECT sum(ad.amount) FROM public.tuition_adjustments ad WHERE ad.installment_id=i.id AND ad.adjustment_type IN('discount','waiver')),0))::text END outstanding_amount,
 CASE WHEN i.original_amount-coalesce((SELECT sum(ad.amount) FROM public.tuition_adjustments ad WHERE ad.installment_id=i.id AND ad.adjustment_type IN('discount','waiver')),0)<=private.tuition_payment_net_paid_for_installment(i.id) THEN 'paid' WHEN private.tuition_payment_net_paid_for_installment(i.id)>0 THEN 'partial' WHEN i.due_date<CURRENT_DATE THEN 'overdue' ELSE 'unpaid' END installment_status
 FROM public.student_tuition_accounts a JOIN public.students s ON s.id=a.student_id JOIN public.student_enrollments e ON e.id=a.enrollment_id JOIN public.tuition_installments i ON i.account_id=a.id
 WHERE a.status='active' AND (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%') AND (p_year IS NULL OR a.academic_year=p_year) AND (p_mode IS NULL OR e.study_mode=p_mode) AND (p_start IS NULL OR i.due_date>=p_start) AND (p_end IS NULL OR i.due_date<=p_end))
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.due_date DESC,x.student_number,x.sequence_no),'[]'::jsonb) INTO v_rows FROM q x WHERE p_status IS NULL OR x.installment_status=p_status;
 RETURN jsonb_build_object('rows',v_rows,'count',jsonb_array_length(v_rows));
END;$$;
ALTER FUNCTION public.get_tuition_register(text,text,text,text,date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_register(text,text,text,text,date,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_register(text,text,text,text,date,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_tuition_receipt(p_payment uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE refunded numeric;reversed numeric;status text;result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501'; END IF;
 SELECT COALESCE(sum(amount),0) INTO refunded FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='refund';
 SELECT COALESCE(sum(amount),0) INTO reversed FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='payment_reversal';
 SELECT CASE WHEN EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='receipt_void') THEN 'voided'
  WHEN reversed>0 THEN 'reversed' WHEN refunded>0 AND refunded>=(SELECT amount FROM public.tuition_payments WHERE id=p_payment) THEN 'refunded'
  WHEN refunded>0 THEN 'partially_refunded' ELSE 'valid' END INTO status;
 SELECT jsonb_build_object('receipt_number',p.receipt_number,'payment_id',p.id,'payment_date',p.payment_date,
  'amount',p.amount::text,'currency',p.currency,'payment_method',p.payment_method,'reference_number',p.reference_number,
  'received_by',p.received_by,'student_number',s.student_number,'student_name',s.full_name,'academic_year',a.academic_year,
  'faculty_name',e.faculty_name,'department_name',e.department_name,'study_mode',e.study_mode,
  'installment_label',i.label,'installment_amount',i.original_amount::text,'receipt_status',status,
  'refunded_amount',refunded::text,'reversed_amount',reversed::text,'net_amount',(p.amount-refunded-reversed)::text)
 INTO result
 FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
 JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
 JOIN public.student_enrollments e ON e.id=a.enrollment_id WHERE p.id=p_payment;
 IF result IS NULL THEN RAISE EXCEPTION 'Receipt not found.' USING ERRCODE='P0002'; END IF;
 RETURN result;
END;
$function$;
ALTER FUNCTION public.get_tuition_receipt(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_receipt(uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_receipt(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_tuition_receipt_register(p_query text DEFAULT NULL,p_year text DEFAULT NULL,p_start date DEFAULT NULL,p_end date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE rows jsonb;total bigint;by_currency jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Receipt register permission denied' USING ERRCODE='42501'; END IF;
 IF (p_query IS NOT NULL AND length(p_query)>80) OR (p_year IS NOT NULL AND p_year !~ '^[0-9]{4}-[0-9]{4}$')
  OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid receipt filters.' USING ERRCODE='22023'; END IF;
 WITH pt AS (
  SELECT p.id,p.receipt_number,p.amount,p.currency,p.payment_date,p.payment_method,p.reference_number,p.installment_id,
   COALESCE((SELECT sum(e.amount) FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='refund'),0) refunded,
   COALESCE((SELECT sum(e.amount) FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='payment_reversal'),0) reversed,
   EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='receipt_void') voided
  FROM public.tuition_payments p
 )
 SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.payment_date DESC,x.receipt_number),'[]'::jsonb) INTO rows
 FROM (
  SELECT p.id AS receipt_id,p.receipt_number,p.amount::text AS amount,p.currency,p.payment_date,p.payment_method,p.reference_number,
   p.refunded::text AS refunded_amount,p.reversed::text AS reversed_amount,(p.amount-p.refunded-p.reversed)::text AS net_amount,
   CASE WHEN p.voided THEN 'voided' WHEN p.reversed>0 THEN 'reversed' WHEN p.refunded>0 AND p.refunded>=p.amount THEN 'refunded'
    WHEN p.refunded>0 THEN 'partially_refunded' ELSE 'valid' END AS receipt_status,
   s.student_number,s.full_name,a.academic_year,e.faculty_name,e.department_name,e.study_mode,i.label AS installment_label
  FROM pt p JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
  JOIN public.student_enrollments e ON e.id=a.enrollment_id
  WHERE (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%' OR p.receipt_number ILIKE '%'||p_query||'%')
   AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
  ORDER BY p.payment_date DESC,p.receipt_number LIMIT 500
 ) x;
 SELECT count(*) INTO total FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
 JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
 WHERE (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%' OR p.receipt_number ILIKE '%'||p_query||'%')
  AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end);
 WITH pt AS (
  SELECT p.id,p.amount,p.currency,
   COALESCE((SELECT sum(e.amount) FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='refund'),0) refunded,
   COALESCE((SELECT sum(e.amount) FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='payment_reversal'),0) reversed
  FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
  WHERE (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%' OR p.receipt_number ILIKE '%'||p_query||'%')
   AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
 )
 SELECT COALESCE(jsonb_agg(jsonb_build_object('currency',x.currency,'gross_collected',x.gross::text,
  'refunded',x.refunded::text,'reversed',x.reversed::text,'net_collected',(x.gross-x.refunded-x.reversed)::text) ORDER BY x.currency),'[]'::jsonb)
 INTO by_currency FROM (SELECT currency,sum(amount) gross,sum(refunded) refunded,sum(reversed) reversed FROM pt GROUP BY currency) x;
 RETURN jsonb_build_object('rows',rows,'count',total,'by_currency',by_currency);
END;
$function$;
ALTER FUNCTION public.get_tuition_receipt_register(text,text,date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_receipt_register(text,text,date,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_receipt_register(text,text,date,date) TO authenticated;
