-- Page eligible period decisions against complete database history, not a bounded browser snapshot.
CREATE OR REPLACE FUNCTION public.attendance_handoff_eligible_page(p_offset integer DEFAULT 0,p_limit integer DEFAULT 51)
RETURNS SETOF jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_offset NOT BETWEEN 0 AND 999950 OR p_limit NOT BETWEEN 1 AND 51 THEN RAISE EXCEPTION 'Invalid page.'; END IF;
 RETURN QUERY
 SELECT to_jsonb(p)||jsonb_build_object('impact_count',cardinality(p.impact_ids),'approval',to_jsonb(d))
 FROM public.attendance_financial_impact_periods p
 JOIN public.attendance_financial_impact_period_decisions d ON d.period_id=p.id AND d.decision='approved'
 WHERE private.attendance_period_evidence_is_current(p)
 AND ((p.period_status='calculated' AND cardinality(p.impact_ids) BETWEEN 1 AND 500 AND p.currency_code IS NOT NULL AND p.total_amount IS NOT NULL)
 OR (p.period_status='no_impact' AND cardinality(p.impact_ids)=0 AND p.currency_code IS NULL AND p.total_amount IS NULL AND EXISTS(
  SELECT 1 FROM public.attendance_financial_impact_periods older JOIN public.attendance_payroll_handoff_periods hp ON hp.period_id=older.id
  WHERE older.employee_id=p.employee_id AND older.period_start=p.period_start AND older.period_end=p.period_end AND older.version<p.version)))
 AND NOT EXISTS(SELECT 1 FROM public.attendance_financial_impact_periods newer WHERE newer.employee_id=p.employee_id AND newer.period_start=p.period_start AND newer.period_end=p.period_end AND newer.version>p.version)
 AND NOT EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_periods hp WHERE hp.period_id=p.id)
 AND NOT EXISTS(SELECT 1 FROM public.attendance_financial_impact_periods older JOIN public.attendance_payroll_handoff_periods hp ON hp.period_id=older.id
  LEFT JOIN public.attendance_payroll_handoff_acknowledgements a ON a.batch_id=hp.batch_id
  WHERE older.employee_id=p.employee_id AND older.period_start=p.period_start AND older.period_end=p.period_end AND older.version<p.version AND a.id IS NULL)
 AND NOT EXISTS(SELECT 1 FROM unnest(p.impact_ids) q(id)
  LEFT JOIN public.attendance_financial_impacts i ON i.id=q.id
  LEFT JOIN public.attendance_financial_impact_decisions id ON id.impact_id=i.id AND id.decision='approved'
  LEFT JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=i.policy_version_id AND pd.decision='approved'
  WHERE i.id IS NULL OR id.id IS NULL OR pd.id IS NULL OR i.impact_status<>'calculated' OR i.proposed_amount IS NULL OR i.proposed_amount<0 OR i.currency_code IS NULL OR i.policy_version_id IS NULL)
 AND NOT EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_items x WHERE x.impact_id=ANY(p.impact_ids)
 AND NOT EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_periods hp JOIN public.attendance_financial_impact_periods older ON older.id=hp.period_id
 WHERE hp.batch_id=x.batch_id AND older.employee_id=p.employee_id AND older.period_start=p.period_start AND older.period_end=p.period_end AND older.version<p.version))
 ORDER BY p.created_at DESC,p.id DESC OFFSET p_offset LIMIT p_limit;
END $$;
REVOKE ALL ON FUNCTION public.attendance_handoff_eligible_page(integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_handoff_eligible_page(integer,integer) TO authenticated;
