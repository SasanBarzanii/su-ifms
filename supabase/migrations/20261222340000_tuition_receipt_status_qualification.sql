-- Remove the PL/pgSQL status-variable ambiguity in the receipt detail RPC.
-- This changes no payment or correction records.
CREATE OR REPLACE FUNCTION public.get_tuition_receipt(p_payment uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE refunded numeric;reversed numeric;v_receipt_status text;result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501'; END IF;
 SELECT COALESCE(sum(amount),0) INTO refunded FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='refund';
 SELECT COALESCE(sum(amount),0) INTO reversed FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='payment_reversal';
 SELECT CASE WHEN EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='receipt_void') THEN 'voided'
  WHEN reversed>0 THEN 'reversed' WHEN refunded>0 AND refunded>=(SELECT amount FROM public.tuition_payments WHERE id=p_payment) THEN 'refunded'
  WHEN refunded>0 THEN 'partially_refunded' ELSE 'valid' END INTO v_receipt_status;
 SELECT jsonb_build_object('receipt_number',p.receipt_number,'payment_id',p.id,'payment_date',p.payment_date,
  'amount',p.amount::text,'currency',p.currency,'payment_method',p.payment_method,'reference_number',p.reference_number,
  'received_by',p.received_by,'student_number',s.student_number,'student_name',s.full_name,'academic_year',a.academic_year,
  'faculty_name',e.faculty_name,'department_name',e.department_name,'study_mode',e.study_mode,
  'installment_label',i.label,'installment_amount',i.original_amount::text,'receipt_status',v_receipt_status,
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
REVOKE ALL ON FUNCTION public.get_tuition_receipt(uuid) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_receipt(uuid) TO authenticated;
