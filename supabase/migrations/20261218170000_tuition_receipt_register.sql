CREATE OR REPLACE FUNCTION public.get_tuition_receipt_register(p_query text DEFAULT NULL,p_year text DEFAULT NULL,p_start date DEFAULT NULL,p_end date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $receipt$
DECLARE v_rows jsonb; v_count bigint; v_by_currency jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN
  RAISE EXCEPTION 'Receipt register permission denied' USING ERRCODE='42501';
 END IF;
 IF (p_query IS NOT NULL AND length(p_query)>80) OR (p_year IS NOT NULL AND p_year !~ '^[0-9]{4}-[0-9]{4}$') OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN
  RAISE EXCEPTION 'Invalid receipt filters' USING ERRCODE='22023';
 END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.payment_date DESC,x.receipt_number),'[]'::jsonb) INTO v_rows
 FROM (
  SELECT p.id AS receipt_id,p.receipt_number,p.amount::text AS amount,p.currency,p.payment_date,p.payment_method,p.reference_number,
   s.student_number,s.full_name,a.academic_year,e.faculty_name,e.department_name,e.study_mode,i.label AS installment_label
  FROM public.tuition_payments p
  JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id
  JOIN public.students s ON s.id=a.student_id
  JOIN public.student_enrollments e ON e.id=a.enrollment_id
  WHERE (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%' OR p.receipt_number ILIKE '%'||p_query||'%')
   AND (p_year IS NULL OR a.academic_year=p_year)
   AND (p_start IS NULL OR p.payment_date>=p_start)
   AND (p_end IS NULL OR p.payment_date<=p_end)
  ORDER BY p.payment_date DESC,p.receipt_number
  LIMIT 500
 ) x;
 SELECT count(*) INTO v_count
 FROM public.tuition_payments p
 JOIN public.tuition_installments i ON i.id=p.installment_id
 JOIN public.student_tuition_accounts a ON a.id=i.account_id
 JOIN public.students s ON s.id=a.student_id
 WHERE (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%' OR p.receipt_number ILIKE '%'||p_query||'%')
  AND (p_year IS NULL OR a.academic_year=p_year)
  AND (p_start IS NULL OR p.payment_date>=p_start)
  AND (p_end IS NULL OR p.payment_date<=p_end);
 SELECT coalesce(jsonb_agg(jsonb_build_object('currency',x.currency,'collected',x.collected::text) ORDER BY x.currency),'[]'::jsonb) INTO v_by_currency
 FROM (
  SELECT p.currency,sum(p.amount) AS collected
  FROM public.tuition_payments p
  JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id
  JOIN public.students s ON s.id=a.student_id
  WHERE (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%' OR p.receipt_number ILIKE '%'||p_query||'%')
   AND (p_year IS NULL OR a.academic_year=p_year)
   AND (p_start IS NULL OR p.payment_date>=p_start)
   AND (p_end IS NULL OR p.payment_date<=p_end)
  GROUP BY p.currency
 ) x;
 RETURN jsonb_build_object('rows',v_rows,'count',v_count,'by_currency',v_by_currency);
END;$receipt$;
ALTER FUNCTION public.get_tuition_receipt_register(text,text,date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_receipt_register(text,text,date,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_receipt_register(text,text,date,date) TO authenticated;
REVOKE ALL ON FUNCTION public.get_tuition_receipt_register(text,text,date,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_receipt_register(text,text,date,date) TO authenticated;