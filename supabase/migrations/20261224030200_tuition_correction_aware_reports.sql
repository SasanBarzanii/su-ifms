-- This report uses the same correction eligibility and event dates as accounting.
-- Access is gated by all four existing report and source permissions.
CREATE OR REPLACE FUNCTION public.get_tuition_financial_report_page(
  p_report integer,p_start date,p_end date,p_year text,p_limit integer,p_offset integer)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('reports','view')
   OR NOT public.has_permission('reports','view_student_finance')
   OR NOT public.has_permission('student_finance','view')
   OR NOT public.has_permission('tuition','view') THEN
  RAISE EXCEPTION 'Report permission denied' USING ERRCODE='42501';
 END IF;
 IF p_report IS NULL OR p_report NOT BETWEEN 15 AND 23 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 500
   OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 1000000
   OR (p_year IS NOT NULL AND p_year !~ '^[0-9]{4}-[0-9]{4}$')
   OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN
  RAISE EXCEPTION 'Invalid report filters' USING ERRCODE='22023';
 END IF;

 -- One consistent snapshot for rows, complete counts, and currency totals.
 WITH base AS MATERIALIZED (
  SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,
    e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.label,i.due_date,
    i.original_amount,i.installment_type,
    (i.installment_type='increase' AND i.source_adjustment_id IS NULL) AS reconciliation_required
  FROM public.student_tuition_accounts a
  JOIN public.students s ON s.id=a.student_id
  JOIN public.student_enrollments e ON e.id=a.enrollment_id
  JOIN public.tuition_installments i ON i.account_id=a.id
  WHERE (a.status='active' OR p_report IN(17,18,23)) AND (p_year IS NULL OR a.academic_year=p_year)
 ), installments AS (
  SELECT b.*,private.tuition_effective_installment_amount(b.installment_id,CURRENT_DATE) effective_amount,
    private.tuition_payment_net_paid_for_installment(b.installment_id) net_paid,
    private.tuition_effective_reductions(b.installment_id,CURRENT_DATE) reductions
  FROM base b WHERE p_report NOT IN(17,18,23)
    AND (p_start IS NULL OR b.due_date>=p_start) AND (p_end IS NULL OR b.due_date<=p_end)
 ), movements AS (
  SELECT b.*,ev.event_id,ev.event_date,ev.reference receipt_number,ev.dimension payment_method,ev.kind,
    CASE WHEN ev.kind='tuition_receipt' THEN ev.amount ELSE -ev.amount END net_paid
  FROM private.tuition_journal_events ev JOIN public.tuition_payments p ON p.id=COALESCE(ev.receipt_id,ev.event_id)
  JOIN base b ON b.installment_id=p.installment_id
  WHERE p_report IN(17,18)
    AND (p_start IS NULL OR ev.event_date>=p_start) AND (p_end IS NULL OR ev.event_date<=p_end)
 ), receipts AS (
  SELECT b.*,p.id receipt_id,p.payment_date,p.receipt_number,p.payment_method,p.amount,
    private.tuition_payment_correction_effective_amount(p.id,'refund') refunded,
    private.tuition_payment_correction_effective_amount(p.id,'payment_reversal') reversed,
    EXISTS(SELECT 1 FROM public.tuition_payment_correction_events ev
      WHERE ev.payment_id=p.id AND ev.event_type='receipt_void') voided
  FROM public.tuition_payments p JOIN base b ON b.installment_id=p.installment_id
  WHERE p_report=23
    AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
 ), q AS (
  SELECT i.installment_id row_id,i.student_number,i.full_name,i.academic_year,i.department_name,i.study_mode,
    i.currency,i.label,i.due_date,NULL::text receipt_number,NULL::text payment_method,NULL::text receipt_status,
    CASE WHEN p_report=21 THEN abs(i.original_amount) WHEN p_report=22 THEN i.original_amount ELSE i.effective_amount END assessed,
    i.net_paid collected,
    CASE WHEN i.installment_type IN('discount','waiver') THEN 0 ELSE i.effective_amount-i.net_paid-i.reductions END outstanding,
    NULL::numeric refunded,NULL::numeric reversed,i.reconciliation_required
  FROM installments i
  WHERE (p_report NOT IN(19,20) OR (i.installment_type NOT IN('discount','waiver') AND i.effective_amount-i.net_paid-i.reductions>0))
    AND (p_report<>21 OR i.installment_type IN('discount','waiver'))
    AND (p_report<>22 OR i.installment_type='increase')
  UNION ALL
  SELECT i.event_id,i.student_number,i.full_name,i.academic_year,i.department_name,i.study_mode,i.currency,
    i.label,i.event_date,i.receipt_number,i.payment_method,i.kind,
    NULL,i.net_paid,NULL,NULL,NULL,false
  FROM movements i
  UNION ALL
  SELECT i.receipt_id,i.student_number,i.full_name,i.academic_year,i.department_name,i.study_mode,i.currency,
    i.label,i.payment_date,i.receipt_number,i.payment_method,
    CASE WHEN i.voided THEN 'voided' WHEN i.reversed>0 THEN 'reversed'
      WHEN i.refunded>=i.amount THEN 'refunded' WHEN i.refunded>0 THEN 'partially_refunded' ELSE 'valid' END,
    i.amount,i.amount-i.refunded-i.reversed,NULL,i.refunded,i.reversed,false
  FROM receipts i
 ), totals AS (
  SELECT currency,sum(assessed)::text assessed,sum(collected)::text collected,sum(outstanding)::text outstanding
  FROM q GROUP BY currency
 ), page AS (
  SELECT row_id,student_number,full_name,academic_year,department_name,study_mode,currency,label,due_date,
    to_char(due_date,CASE WHEN p_report IN(16,18,20,22) THEN 'YYYY' ELSE 'YYYY-MM' END) period,
    receipt_number,payment_method,receipt_status,COALESCE(assessed,collected)::text installment_amount,
    collected::text paid_amount,outstanding::text outstanding_amount,refunded::text refunded_amount,reversed::text reversed_amount
  FROM q ORDER BY due_date DESC,student_number,row_id LIMIT p_limit OFFSET p_offset
 )
 SELECT jsonb_build_object(
   'rows',COALESCE((SELECT jsonb_agg(to_jsonb(page) ORDER BY due_date DESC,student_number,row_id) FROM page),'[]'::jsonb),
   'count',(SELECT count(*) FROM q),
   'reconciliation_required',EXISTS(SELECT 1 FROM q WHERE reconciliation_required),
   'totals',jsonb_build_object(
      'assessed',CASE WHEN (SELECT count(*) FROM totals)=1 THEN (SELECT assessed FROM totals) END,
      'collected',CASE WHEN (SELECT count(*) FROM totals)=1 THEN (SELECT collected FROM totals) END,
      'outstanding',CASE WHEN (SELECT count(*) FROM totals)=1 THEN (SELECT outstanding FROM totals) END,
      'by_currency',COALESCE((SELECT jsonb_agg(to_jsonb(totals) ORDER BY currency) FROM totals),'[]'::jsonb)))
 INTO result;
 RETURN result;
END;$$;
ALTER FUNCTION public.get_tuition_financial_report_page(integer,date,date,text,integer,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_financial_report_page(integer,date,date,text,integer,integer) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_financial_report_page(integer,date,date,text,integer,integer) TO authenticated;
