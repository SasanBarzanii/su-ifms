-- Require explicit effective-balance stages for refunds and reversals.
-- Settlement evidence is collected when execution is confirmed, not when the request is first submitted.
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
  IF jsonb_typeof(v->'refund_effective_stage') IS DISTINCT FROM 'string'
   OR v->>'refund_effective_stage' NOT IN('approval','settlement_confirmation') THEN
   RAISE EXCEPTION 'Choose the effective stage for approved refunds.' USING ERRCODE='23514';
  END IF;
  IF v->>'require_settlement_evidence'='true' AND v->>'refund_effective_stage'<>'settlement_confirmation' THEN
   RAISE EXCEPTION 'Refund settlement evidence requires settlement-confirmation effective stage.' USING ERRCODE='23514';
  END IF;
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
  IF jsonb_typeof(v->'reversal_effective_stage') IS DISTINCT FROM 'string'
   OR v->>'reversal_effective_stage' NOT IN('approval','settlement_confirmation') THEN
   RAISE EXCEPTION 'Choose the effective stage for approved payment reversals.' USING ERRCODE='23514';
  END IF;
  IF jsonb_typeof(v->'require_settlement_evidence') IS DISTINCT FROM 'boolean' THEN
   RAISE EXCEPTION 'Choose explicitly whether correction settlement evidence is required.' USING ERRCODE='23514';
  END IF;
  IF v->>'require_settlement_evidence'='true' AND v->>'reversal_effective_stage'<>'settlement_confirmation' THEN
   RAISE EXCEPTION 'Payment-reversal settlement evidence requires settlement-confirmation effective stage.' USING ERRCODE='23514';
  END IF;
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
 IF p_type IN('refund','payment_reversal')
  AND COALESCE(private.tuition_payment_correction_effective_stage(policy_id,p_type),'') NOT IN('approval','settlement_confirmation') THEN
  RAISE EXCEPTION 'The effective policy must explicitly define when this correction changes the student balance.' USING ERRCODE='22023';
 END IF;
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
  IF original_period IN('closed','locked') AND NOT closed_ok THEN RAISE EXCEPTION 'Policy does not permit refunds against a closed or locked original period.' USING ERRCODE='22023'; END IF;
  IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type IN('payment_reversal','receipt_void')) THEN RAISE EXCEPTION 'A reversed or voided receipt cannot be refunded.' USING ERRCODE='22023'; END IF;
  SELECT COALESCE(sum(amount),0) INTO refunded FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='refund';
  remaining:=p.amount-refunded;
  IF remaining<=0 OR p_amount>remaining THEN RAISE EXCEPTION 'Refund amount exceeds the remaining refundable amount.' USING ERRCODE='22023'; END IF;
  IF refunded>0 AND NOT multiple_ok THEN RAISE EXCEPTION 'Policy does not permit multiple refunds for one receipt.' USING ERRCODE='22023'; END IF;
  IF NOT partial_ok AND p_amount<>remaining THEN RAISE EXCEPTION 'Policy requires a full refund of the remaining amount.' USING ERRCODE='22023'; END IF;
 ELSIF p_type='payment_reversal' THEN
  IF p_amount IS NOT NULL OR p_refund_method IS NOT NULL OR NOT private.tuition_payment_correction_policy_option_allowed(policy_id,'reversal_reasons',p_reason_code) THEN RAISE EXCEPTION 'Invalid payment-reversal request.' USING ERRCODE='22023'; END IF;
  require_settlement:=private.tuition_payment_correction_policy_boolean(policy_id,'require_settlement_evidence');
  closed_ok:=private.tuition_payment_correction_policy_boolean(policy_id,'allow_reversal_after_period_close');
  IF require_settlement IS NULL OR closed_ok IS NULL OR (original_period IN('closed','locked') AND NOT closed_ok) THEN RAISE EXCEPTION 'Payment-reversal policy is incomplete or does not permit this reversal.' USING ERRCODE='22023'; END IF;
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
 IF r.request_type IN('refund','payment_reversal')
  AND COALESCE(private.tuition_payment_correction_effective_stage(r.policy_setting_id,r.request_type),'') NOT IN('approval','settlement_confirmation') THEN
  RAISE EXCEPTION 'Recorded policy does not define when this correction changes the student balance.' USING ERRCODE='22023';
 END IF;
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
  IF req_settlement IS NULL OR partial_ok IS NULL OR multiple_ok IS NULL OR closed_ok IS NULL THEN RAISE EXCEPTION 'Recorded refund policy requirements are incomplete.' USING ERRCODE='22023'; END IF;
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
  req_settlement:=private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'require_settlement_evidence');
  closed_ok:=private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'allow_reversal_after_period_close');
  IF req_settlement IS NULL OR closed_ok IS NULL OR (original_period IN('closed','locked') AND NOT closed_ok) THEN RAISE EXCEPTION 'Recorded payment-reversal policy is incomplete or does not permit this reversal.' USING ERRCODE='22023'; END IF;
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
