-- Operational payroll reports show the settlement on its recorded date and
-- the offset on the reversal date. Never rewrite an earlier closed window or
-- treat an unsettled cancellation as a cash event. Amounts are in run currency;
-- these are payroll movements, not proof that the linked journal was posted.
ALTER FUNCTION private.operational_report_rows(integer,date,date,integer,uuid)
 RENAME TO operational_report_rows_pre_payroll_history;

CREATE FUNCTION private.operational_report_rows(p_number integer,p_from date,p_to date,p_year integer,p_unit uuid)
 RETURNS TABLE(sort_key text,data jsonb)
 LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=''
 AS $$
BEGIN
 IF p_number NOT BETWEEN 38 AND 43 THEN
  RETURN QUERY SELECT * FROM private.operational_report_rows_pre_payroll_history(p_number,p_from,p_to,p_year,p_unit);
  RETURN;
 END IF;
 RETURN QUERY WITH run_events AS (
  SELECT r.id,r.currency_code,per.id period_id,per.name period_name,e.event_day,e.kind,e.direction
  FROM public.payroll_runs r
  JOIN public.payroll_periods per ON (per.org_unit_id,per.id)=(r.org_unit_id,r.period_id)
  CROSS JOIN LATERAL (VALUES
    ((r.settled_at AT TIME ZONE 'UTC')::date,'settlement',1),
    (CASE WHEN r.status='reversed' THEN (r.reversed_at AT TIME ZONE 'UTC')::date END,'payroll_reversal',-1)
  ) e(event_day,kind,direction)
  WHERE r.org_unit_id=p_unit AND r.status IN ('settled','reconciled','reversed')
   AND r.settled_at IS NOT NULL AND e.event_day BETWEEN p_from AND p_to
 ), totals AS (
  SELECT concat(e.event_day,':',e.direction,':',e.id),jsonb_build_object(
   'period_name',e.period_name,'date',e.event_day,'event',e.kind,'organization',u.unit_name,'currency',e.currency_code,
   'employee_count',e.direction*count(rr.id),'gross_pay',(e.direction*sum(rr.gross_pay))::text,
   'deductions',(e.direction*sum(rr.deductions))::text,'net_pay',(e.direction*sum(rr.net_pay))::text,
   'employer_contributions',(e.direction*sum(rr.employer_contributions))::text,
   'staff_cost',(e.direction*sum(rr.gross_pay+rr.employer_contributions))::text)
  FROM run_events e JOIN public.payroll_run_results rr ON rr.run_id=e.id
  LEFT JOIN LATERAL (SELECT x.unit_name FROM public.organizational_unit_versions x
    WHERE x.organizational_unit_id=p_unit ORDER BY x.recorded_at DESC,x.id DESC LIMIT 1) u ON true
  WHERE p_number IN (38,39,43)
  GROUP BY e.id,e.period_name,e.event_day,e.kind,e.direction,e.currency_code,u.unit_name
 ), components AS (
  SELECT concat(e.event_day,':',e.direction,':',e.id,':',l.component_code),jsonb_build_object(
   'period_name',e.period_name,'date',e.event_day,'event',e.kind,'currency',e.currency_code,
   'component',l.component_code,'amount',(e.direction*sum(l.amount))::text)
  FROM run_events e JOIN public.payroll_run_results rr ON rr.run_id=e.id
  JOIN public.payroll_result_lines l ON l.result_id=rr.id
  JOIN public.payroll_policy_versions cfg ON cfg.id=l.policy_id
  WHERE (p_number=41 AND l.component_kind='deduction')
   OR (p_number IN (40,42) AND l.component_kind='earning'
    AND EXISTS (SELECT FROM jsonb_array_elements(cfg.configuration->'components') x
     WHERE x->>'code'=l.component_code AND x->>'report_category'=CASE p_number WHEN 40 THEN 'benefits_allowances' ELSE 'overtime' END))
  GROUP BY e.id,e.period_name,e.event_day,e.kind,e.direction,e.currency_code,l.component_code
 )
 SELECT totals.* FROM totals
 UNION ALL SELECT components.* FROM components;
END $$;
REVOKE ALL ON FUNCTION private.operational_report_rows(integer,date,date,integer,uuid),
 private.operational_report_rows_pre_payroll_history(integer,date,date,integer,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
