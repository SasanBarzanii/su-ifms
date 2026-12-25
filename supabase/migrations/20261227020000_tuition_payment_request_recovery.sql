-- Read-only, actor-scoped reconciliation of a pending cashier request.
CREATE FUNCTION public.get_tuition_payment_request(p_installment uuid,p_request_id uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE p public.tuition_payments%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','record_payments')
    OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN
  RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';
 END IF;
 IF p_installment IS NULL OR p_request_id IS NULL THEN
  RAISE EXCEPTION 'Invalid request' USING ERRCODE='22023';
 END IF;
 SELECT * INTO p FROM public.tuition_payments
 WHERE received_by=auth.uid() AND payment_request_id=p_request_id;
 IF FOUND THEN
  IF p.installment_id IS DISTINCT FROM p_installment THEN
   RAISE EXCEPTION 'Request belongs to another installment' USING ERRCODE='22023';
  END IF;
  RETURN jsonb_build_object('actor',auth.uid(),'receipt',jsonb_build_object(
   'id',p.id,'receipt_number',p.receipt_number,'amount',p.amount::text,
   'currency',p.currency,'payment_date',p.payment_date,'payment_method',p.payment_method,
   'reference_number',p.reference_number));
 END IF;
 -- A different operator must never treat another cashier's recorded key as available.
 IF EXISTS(SELECT 1 FROM public.tuition_payments WHERE payment_request_id=p_request_id) THEN
  RAISE EXCEPTION 'Payment request belongs to another operator' USING ERRCODE='42501';
 END IF;
 RETURN jsonb_build_object('actor',auth.uid(),'receipt',NULL);
END
$$;
ALTER FUNCTION public.get_tuition_payment_request(uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_payment_request(uuid,uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_payment_request(uuid,uuid) TO authenticated;

-- Printing an individual receipt is part of the normal cashier workflow. Retain
-- its existing read permissions while recording the explicit document request.
CREATE FUNCTION public.get_tuition_receipt_for_print(p_payment uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE receipt jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view')
    OR NOT public.has_permission('student_finance','view') THEN
  RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';
 END IF;
 receipt:=public.get_tuition_receipt(p_payment);
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description)
 VALUES(auth.uid(),'TUITION_RECEIPT_PRINT_REQUESTED','tuition','tuition_payments',p_payment,'Tuition receipt document requested');
 RETURN receipt;
END
$$;
ALTER FUNCTION public.get_tuition_receipt_for_print(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_receipt_for_print(uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_receipt_for_print(uuid) TO authenticated;
