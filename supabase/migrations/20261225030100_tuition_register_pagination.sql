CREATE FUNCTION public.get_tuition_register_page(p_query text,p_year text,p_mode text,p_status text,p_start date,p_end date,p_offset integer,p_limit integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE v_rows jsonb; v_count bigint;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_offset IS NULL OR p_offset<0 OR (p_query IS NOT NULL AND length(p_query)>80) OR (p_mode IS NOT NULL AND char_length(btrim(p_mode)) NOT BETWEEN 1 AND 60) OR (p_status IS NOT NULL AND p_status NOT IN('unpaid','partial','paid','overdue')) OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid filters' USING ERRCODE='22023';END IF;
 WITH q AS(SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,a.annual_fee::text annual_fee,e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.sequence_no,i.label,i.due_date,private.tuition_effective_installment_amount(i.id,CURRENT_DATE)::text installment_amount,
 i.original_amount::text original_installment_amount,
 (i.installment_type='increase' AND i.source_adjustment_id IS NULL) AS adjustment_link_unresolved,
 EXISTS(SELECT 1 FROM public.tuition_payments p WHERE p.installment_id=i.id AND p.payment_date>CURRENT_DATE) AS future_receipt_needs_review,
 private.tuition_payment_net_paid_for_installment(i.id)::text paid_amount,
 CASE WHEN i.installment_type IN('discount','waiver') THEN '0.00' ELSE (private.tuition_effective_installment_amount(i.id,CURRENT_DATE)-private.tuition_payment_net_paid_for_installment(i.id)-private.tuition_effective_reductions(i.id,CURRENT_DATE))::text END outstanding_amount,
 CASE WHEN private.tuition_effective_installment_amount(i.id,CURRENT_DATE)-private.tuition_effective_reductions(i.id,CURRENT_DATE)<=private.tuition_payment_net_paid_for_installment(i.id) THEN 'paid' WHEN private.tuition_payment_net_paid_for_installment(i.id)>0 THEN 'partial' WHEN i.due_date<CURRENT_DATE THEN 'overdue' ELSE 'unpaid' END installment_status
 FROM public.student_tuition_accounts a JOIN public.students s ON s.id=a.student_id JOIN public.tuition_fee_schedules e ON e.id=a.fee_schedule_id JOIN public.tuition_installments i ON i.account_id=a.id
 WHERE a.status='active' AND (p_query IS NULL OR strpos(lower(s.student_number),lower(p_query))>0 OR strpos(lower(s.full_name),lower(p_query))>0 OR strpos(lower(s.full_name_ku),lower(p_query))>0 OR strpos(lower(s.full_name_ar),lower(p_query))>0) AND (p_year IS NULL OR a.academic_year=p_year) AND (p_mode IS NULL OR e.study_mode=p_mode) AND (p_start IS NULL OR i.due_date>=p_start) AND (p_end IS NULL OR i.due_date<=p_end))
 ,filtered AS MATERIALIZED (SELECT * FROM q WHERE p_status IS NULL OR installment_status=p_status),
 page AS (SELECT * FROM filtered ORDER BY due_date DESC,student_number,sequence_no,installment_id OFFSET p_offset LIMIT p_limit)
 SELECT coalesce((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.due_date DESC,x.student_number,x.sequence_no,x.installment_id) FROM page x),'[]'::jsonb),
   (SELECT count(*) FROM filtered) INTO v_rows,v_count;
 RETURN jsonb_build_object('rows',v_rows,'count',v_count);
END;$$;

CREATE FUNCTION public.get_tuition_receipt_register_page(p_query text,p_year text,p_start date,p_end date,p_offset integer,p_limit integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE rows jsonb;total bigint;by_currency jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Receipt register permission denied' USING ERRCODE='42501'; END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_offset IS NULL OR p_offset<0 OR (p_query IS NOT NULL AND length(p_query)>80) OR (p_year IS NOT NULL AND p_year !~ '^[0-9]{4}-[0-9]{4}$')
  OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid receipt filters.' USING ERRCODE='22023'; END IF;
 WITH pt AS (
  SELECT p.id,p.receipt_number,p.amount,p.currency,p.payment_date,p.payment_method,p.reference_number,p.installment_id,
   private.tuition_payment_correction_effective_amount(p.id,'refund') refunded,
   private.tuition_payment_correction_effective_amount(p.id,'payment_reversal') reversed,
   EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='receipt_void') voided,
   EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='refund'
    AND NOT e.predates_settlement_workflow AND private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='settlement_confirmation'
    AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed')) refund_pending,
   EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='payment_reversal'
    AND NOT e.predates_settlement_workflow AND private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='settlement_confirmation'
    AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed')) reversal_pending
  FROM public.tuition_payments p
 )
 SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.payment_date DESC,x.receipt_number),'[]'::jsonb) INTO rows
 FROM (
  SELECT p.id AS receipt_id,p.receipt_number,p.amount::text AS amount,p.currency,p.payment_date,p.payment_method,p.reference_number,
   p.refunded::text AS refunded_amount,p.reversed::text AS reversed_amount,(p.amount-p.refunded-p.reversed)::text AS net_amount,
   CASE WHEN p.payment_date>CURRENT_DATE THEN 'future_dated' WHEN p.voided THEN 'voided' WHEN p.reversed>0 THEN 'reversed' WHEN p.refunded>0 AND p.refunded>=p.amount THEN 'refunded'
    WHEN p.refund_pending AND p.refunded>0 THEN 'partially_refunded_pending_settlement' WHEN p.refunded>0 THEN 'partially_refunded' WHEN p.reversal_pending THEN 'reversal_pending_settlement' WHEN p.refund_pending THEN 'refund_pending_settlement' ELSE 'valid' END AS receipt_status,
   s.student_number,s.full_name,a.academic_year,e.faculty_name,e.department_name,e.study_mode,i.label AS installment_label
  FROM pt p JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
  JOIN public.tuition_fee_schedules e ON e.id=a.fee_schedule_id
  WHERE (p_query IS NULL OR strpos(lower(s.student_number),lower(p_query))>0 OR strpos(lower(s.full_name),lower(p_query))>0 OR strpos(lower(s.full_name_ku),lower(p_query))>0 OR strpos(lower(s.full_name_ar),lower(p_query))>0 OR strpos(lower(p.receipt_number),lower(p_query))>0)
   AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
  ORDER BY p.payment_date DESC,p.receipt_number OFFSET p_offset LIMIT p_limit
 ) x;
 SELECT count(*) INTO total FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
 JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
 WHERE (p_query IS NULL OR strpos(lower(s.student_number),lower(p_query))>0 OR strpos(lower(s.full_name),lower(p_query))>0 OR strpos(lower(s.full_name_ku),lower(p_query))>0 OR strpos(lower(s.full_name_ar),lower(p_query))>0 OR strpos(lower(p.receipt_number),lower(p_query))>0)
  AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end);
 WITH pt AS (
  SELECT p.id,p.amount,p.currency,
   private.tuition_payment_correction_effective_amount(p.id,'refund') refunded,
   private.tuition_payment_correction_effective_amount(p.id,'payment_reversal') reversed
  FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
  WHERE p.payment_date<=CURRENT_DATE AND (p_query IS NULL OR strpos(lower(s.student_number),lower(p_query))>0 OR strpos(lower(s.full_name),lower(p_query))>0 OR strpos(lower(s.full_name_ku),lower(p_query))>0 OR strpos(lower(s.full_name_ar),lower(p_query))>0 OR strpos(lower(p.receipt_number),lower(p_query))>0)
   AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
 )
 SELECT COALESCE(jsonb_agg(jsonb_build_object('currency',x.currency,'gross_collected',x.gross::text,
  'refunded',x.refunded::text,'reversed',x.reversed::text,'net_collected',(x.gross-x.refunded-x.reversed)::text) ORDER BY x.currency),'[]'::jsonb)
 INTO by_currency FROM (SELECT currency,sum(amount) gross,sum(refunded) refunded,sum(reversed) reversed FROM pt GROUP BY currency) x;
 RETURN jsonb_build_object('rows',rows,'count',total,'by_currency',by_currency);
END;
$function$;

REVOKE ALL ON FUNCTION public.get_tuition_register_page(text,text,text,text,date,date,integer,integer),
 public.get_tuition_receipt_register_page(text,text,date,date,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_register_page(text,text,text,text,date,date,integer,integer),
 public.get_tuition_receipt_register_page(text,text,date,date,integer,integer) TO authenticated;

-- The assessment pickers resolve against every approved version, independently
-- of whatever page the operator is viewing in the management registers.
CREATE FUNCTION public.get_tuition_assessment_choices(p_student uuid,p_plan_offset integer,p_plan_limit integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE enrollment public.student_enrollments%ROWTYPE; result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('tuition','view')
   OR NOT public.has_permission('tuition','create_accounts') THEN
  RAISE EXCEPTION 'Assessment permission denied' USING ERRCODE='42501';
 END IF;
 IF p_student IS NULL OR p_plan_offset IS NULL OR p_plan_offset<0 OR p_plan_limit IS NULL OR p_plan_limit NOT BETWEEN 1 AND 100 THEN
  RAISE EXCEPTION 'Invalid assessment selection' USING ERRCODE='22023';
 END IF;
 SELECT e.* INTO enrollment FROM public.student_enrollments e JOIN public.students s ON s.id=e.student_id
 WHERE e.student_id=p_student AND e.is_current AND s.archived_at IS NULL;
 IF enrollment.id IS NULL THEN
  RETURN jsonb_build_object('schedule',null,'plans','[]'::jsonb,'plan_count',0);
 END IF;
 WITH fee AS (
  SELECT f.* FROM public.tuition_fee_schedules f
  WHERE f.status IN ('active','superseded') AND f.academic_year=enrollment.academic_year
    AND lower(f.faculty_name)=lower(enrollment.faculty_name) AND lower(f.department_name)=lower(enrollment.department_name)
    AND f.study_level=enrollment.study_level AND f.study_mode=enrollment.study_mode
    AND f.approval_reference IS NOT NULL AND f.approved_by IS NOT NULL AND f.approved_at IS NOT NULL
    AND f.created_by IS DISTINCT FROM f.approved_by AND f.effective_from<=enrollment.enrollment_start_date
  ORDER BY f.effective_from DESC,f.version DESC,f.id LIMIT 1
 ), choices AS MATERIALIZED (
  SELECT p.id,p.name,p.academic_year,p.version_no,p.effective_from,p.effective_to FROM public.tuition_installment_plans p
  WHERE p.academic_year=enrollment.academic_year AND p.status IN ('active','superseded')
    AND p.approved_by IS NOT NULL AND p.approved_at IS NOT NULL AND p.approval_reference IS NOT NULL
    AND p.created_by IS DISTINCT FROM p.approved_by AND p.effective_from<=enrollment.enrollment_start_date
    AND (p.effective_to IS NULL OR p.effective_to>=enrollment.enrollment_start_date)
    AND NOT EXISTS(SELECT 1 FROM public.tuition_installment_plans newer WHERE newer.series_id=p.series_id
      AND newer.version_no>p.version_no AND newer.status IN ('active','superseded') AND newer.approved_by IS NOT NULL
      AND newer.approved_at IS NOT NULL AND newer.approval_reference IS NOT NULL AND newer.effective_from<=enrollment.enrollment_start_date)
 ), page AS (
  SELECT * FROM choices ORDER BY name,version_no DESC,id OFFSET p_plan_offset LIMIT p_plan_limit
 )
 SELECT jsonb_build_object('schedule',(SELECT jsonb_build_object(
    'id',id,'academic_year',academic_year,'faculty_name',faculty_name,'department_name',department_name,
    'study_mode',study_mode,'annual_fee',annual_fee::text,'currency',currency,'version',version)
   FROM fee WHERE currency_policy_setting_id IS NOT NULL AND (effective_to IS NULL OR effective_to>=enrollment.enrollment_start_date)),
   'plans',coalesce((SELECT jsonb_agg(to_jsonb(page) ORDER BY name,version_no DESC,id) FROM page),'[]'::jsonb),
   'plan_count',(SELECT count(*) FROM choices)) INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.get_tuition_assessment_choices(uuid,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_assessment_choices(uuid,integer,integer) TO authenticated;

-- Student-facing audit history only needs event metadata; no stored snapshots or network data.
CREATE FUNCTION public.student_finance_audit_page(p_student uuid,p_offset integer,p_limit integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_finance','view_audit') OR NOT public.has_permission('audit','view') THEN
  RAISE EXCEPTION 'Student finance audit permission denied' USING ERRCODE='42501';
 END IF;
 IF p_student IS NULL OR p_offset IS NULL OR p_offset<0 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 THEN
  RAISE EXCEPTION 'Invalid student audit pagination' USING ERRCODE='22023';
 END IF;
 WITH events AS (
  SELECT a.id,a.action,a.description,a.created_at FROM public.audit_logs a
  WHERE a.module='student_finance' AND a.record_id=p_student
 ), page AS (
  SELECT * FROM events ORDER BY created_at DESC,id DESC OFFSET p_offset LIMIT p_limit
 )
 SELECT jsonb_build_object('count',(SELECT count(*) FROM events),'rows',coalesce(
   (SELECT jsonb_agg(jsonb_build_object('action',action,'description',description,'created_at',created_at) ORDER BY created_at DESC,id DESC)
    FROM page),'[]'::jsonb)) INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.student_finance_audit_page(uuid,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.student_finance_audit_page(uuid,integer,integer) TO authenticated;
