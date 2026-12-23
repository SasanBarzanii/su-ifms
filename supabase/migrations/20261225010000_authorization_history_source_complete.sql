-- Classify recorded permission changes by their actual source tables as well as actions.
-- Preserve the existing invoker, report permissions, filters and historical audit rows.
CREATE OR REPLACE FUNCTION public.get_financial_report_page(
  p_report_number integer,
  p_filters jsonb,
  p_limit integer,
  p_offset integer
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $function$
DECLARE
  v_module text;
  v_rows jsonb;
  v_count bigint;
  v_debit text;
  v_credit text;
  v_totals jsonb;
  v_num integer := p_report_number;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required.' USING ERRCODE = '42501'; END IF;
  IF NOT public.has_permission('reports', 'view') THEN RAISE EXCEPTION 'Report access denied.' USING ERRCODE = '42501'; END IF;
  IF v_num NOT BETWEEN 1 AND 63 OR p_limit NOT BETWEEN 1 AND 101 OR p_offset NOT BETWEEN 0 AND 1000000 OR
     p_filters IS NULL OR pg_catalog.jsonb_typeof(p_filters) <> 'object' OR pg_catalog.octet_length(p_filters::text) > 4096 THEN
    RAISE EXCEPTION 'Invalid report query.' USING ERRCODE = '22023';
  END IF;
  IF v_num NOT IN (1,4,5,6,7,8,9,10,11,12,13,14,24,27,30,31,33,36,50,51,52,53,54,55,56,57,58,59,61) THEN
    RAISE EXCEPTION 'This report has no approved source query.' USING ERRCODE = '42501';
  END IF;
  v_module := CASE WHEN v_num BETWEEN 38 AND 43 THEN 'payroll'
                   WHEN v_num BETWEEN 44 AND 49 THEN 'assets'
                   WHEN v_num BETWEEN 50 AND 55 THEN 'audit'
                   WHEN v_num BETWEEN 32 AND 37 THEN 'budget'
                   WHEN v_num BETWEEN 15 AND 23 THEN 'student_finance'
                   WHEN v_num = 27 THEN 'procurement'
                   ELSE 'accounting' END;
  IF NOT public.has_permission('reports', 'view_' || v_module) THEN RAISE EXCEPTION 'Report permission denied: reports.view_%', v_module USING ERRCODE = '42501'; END IF;

  IF v_num IN (27) THEN
    IF NOT public.has_permission('procurement', 'view') THEN RAISE EXCEPTION 'Source permission denied.' USING ERRCODE = '42501'; END IF;
    WITH q AS (
      SELECT po.id, po.po_number, po.order_date, po.status, po.description, po.created_at,
             s.supplier_name, s.supplier_code
      FROM public.purchase_orders po JOIN public.suppliers s ON s.id = po.supplier_id
      WHERE (p_filters->>'start_date' IS NULL OR po.order_date >= (p_filters->>'start_date')::date)
        AND (p_filters->>'end_date' IS NULL OR po.order_date <= (p_filters->>'end_date')::date)
        AND (p_filters->>'supplier_id' IS NULL OR po.supplier_id = (p_filters->>'supplier_id')::uuid)
        AND (p_filters->>'status' IS NULL OR po.status = p_filters->>'status')
    )
    SELECT COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(p)) FROM (SELECT * FROM q ORDER BY order_date DESC, id LIMIT p_limit OFFSET p_offset) p), '[]'::jsonb), (SELECT count(*) FROM q)
      INTO v_rows, v_count;
    RETURN pg_catalog.jsonb_build_object('rows', v_rows, 'count', v_count, 'totals', '{}'::jsonb, 'financial_values_available', false);
  ELSIF v_num IN (33,36) THEN
    IF NOT public.has_permission('budget', 'view') OR NOT public.has_permission('accounting', 'view') THEN RAISE EXCEPTION 'Source permission denied.' USING ERRCODE = '42501'; END IF;
    WITH q AS (
      SELECT bl.id AS budget_line_id, bl.financial_year::text AS planned_year, coa.id AS account_id,
        coa.account_code, coa.account_name, bl.planned_amount::text AS planned_amount,
        COALESCE(actual.amount, 0)::text AS posted_expense,
        (bl.planned_amount - COALESCE(actual.amount, 0))::text AS provisional_difference
      FROM public.budget_lines bl
      JOIN public.chart_of_accounts coa ON coa.id = bl.account_id
      LEFT JOIN LATERAL (
        SELECT sum(l.debit - l.credit) AS amount
        FROM public.journal_entry_lines l
        JOIN public.journal_entries je ON je.id = l.journal_entry_id AND je.status = 'posted'
        JOIN public.accounting_periods ap ON ap.id = je.accounting_period_id AND ap.financial_year = bl.financial_year::text
        WHERE l.account_id = bl.account_id AND coa.account_type = 'expense'
      ) actual ON true
      WHERE coa.account_type = 'expense'
        AND (p_filters->>'financial_year' IS NULL OR bl.financial_year = (p_filters->>'financial_year')::integer)
        AND (p_filters->>'account_id' IS NULL OR bl.account_id = (p_filters->>'account_id')::uuid)
    ), totals AS (
      SELECT COALESCE(sum(planned_amount::numeric),0)::text planned,
             COALESCE(sum(posted_expense::numeric),0)::text actual,
             COALESCE(sum(provisional_difference::numeric),0)::text difference FROM q
    )
    SELECT COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(p)) FROM
      (SELECT * FROM q ORDER BY planned_year DESC, account_code LIMIT p_limit OFFSET p_offset) p), '[]'::jsonb),
      (SELECT count(*) FROM q),
      (SELECT pg_catalog.jsonb_build_object('planned',planned,'posted_expense',actual,'provisional_difference',difference) FROM totals)
      INTO v_rows, v_count, v_totals;
    RETURN pg_catalog.jsonb_build_object('rows',v_rows,'count',v_count,'totals',v_totals,'currency',NULL,
      'complete_history',false,'coverage_note','Comparison is provisional; only expense accounts with a matching stored accounting_periods.financial_year and planned budget year are included.');
  ELSIF v_num IN (50, 51, 53, 54, 55) THEN
    IF NOT public.has_permission('audit', 'view') THEN RAISE EXCEPTION 'Source permission denied.' USING ERRCODE = '42501'; END IF;
    WITH q AS (
      SELECT id, user_id, action, module, table_name, record_id, description, created_at
      FROM public.audit_logs
      WHERE (p_filters->>'start_date' IS NULL OR created_at >= ((p_filters->>'start_date')::date::timestamp AT TIME ZONE 'UTC'))
        AND (p_filters->>'end_date' IS NULL OR created_at < (((p_filters->>'end_date')::date + 1)::timestamp AT TIME ZONE 'UTC'))
        AND (p_filters->>'action' IS NULL OR action = p_filters->>'action')
        AND (p_filters->>'module' IS NULL OR module = p_filters->>'module')
        AND (p_filters->>'user_id' IS NULL OR user_id = (p_filters->>'user_id')::uuid)
        AND (v_num <> 51 OR module IN ('accounting','tuition','student_finance','student_grants','expenses','budget','assets','fixed_assets','procurement','payroll'))
        AND (v_num <> 53 OR module = 'accounting' AND table_name = 'accounting_periods')
        AND (v_num <> 54 OR module IN ('authorization','roles','users') OR
             (module='settings_users' AND table_name IN ('roles','permissions','role_permissions','user_roles')) OR
             lower(action) ~ '(^|_)(approve|approved|reject|rejected|authorize|authorized|authorization|roles?|permissions?)(_|$)')
    )
    SELECT COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(p)) FROM (SELECT * FROM q ORDER BY created_at DESC, id LIMIT p_limit OFFSET p_offset) p), '[]'::jsonb), (SELECT count(*) FROM q)
      INTO v_rows, v_count;
    RETURN pg_catalog.jsonb_build_object('rows', v_rows, 'count', v_count, 'totals', '{}'::jsonb,
      'coverage_note', 'Only existing audit_logs events are shown; unrecorded actions cannot be reconstructed.');
  ELSIF v_num IN (7, 13) THEN
    IF NOT public.has_permission('accounting', 'view') THEN RAISE EXCEPTION 'Source permission denied.' USING ERRCODE = '42501'; END IF;
    WITH q AS (
      SELECT je.id, je.entry_number, je.entry_date, je.description, je.reference_number, je.status,
        je.created_by, je.approved_by, je.posted_at, je.accounting_period_id, je.reversal_of_id, je.reversal_reason,
        je.created_at,
        (SELECT count(*) FROM public.journal_entry_lines l WHERE l.journal_entry_id = je.id) AS line_count,
        (SELECT COALESCE(sum(l.debit),0)::text FROM public.journal_entry_lines l WHERE l.journal_entry_id = je.id) AS debit,
        (SELECT COALESCE(sum(l.credit),0)::text FROM public.journal_entry_lines l WHERE l.journal_entry_id = je.id) AS credit
      FROM public.journal_entries je
      WHERE (p_filters->>'start_date' IS NULL OR je.entry_date >= (p_filters->>'start_date')::date)
        AND (p_filters->>'end_date' IS NULL OR je.entry_date <= (p_filters->>'end_date')::date)
        AND (p_filters->>'status' IS NULL OR je.status = p_filters->>'status')
        AND (v_num <> 13 OR je.status IN ('draft','submitted'))
        AND (v_num <> 7 OR je.status <> 'draft' OR p_filters->>'status' = 'draft')
    )
    SELECT COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(p) - CASE WHEN v_num = 13 THEN ARRAY['debit','credit'] ELSE ARRAY[]::text[] END) FROM (SELECT * FROM q ORDER BY entry_date DESC, created_at DESC, id LIMIT p_limit OFFSET p_offset) p), '[]'::jsonb), (SELECT count(*) FROM q)
      INTO v_rows, v_count;
    RETURN pg_catalog.jsonb_build_object('rows', v_rows, 'count', v_count, 'totals', '{}'::jsonb);
  ELSIF v_num IN (14) THEN
    IF NOT public.has_permission('accounting', 'view') THEN RAISE EXCEPTION 'Source permission denied.' USING ERRCODE = '42501'; END IF;
    WITH q AS (
      SELECT ap.id, ap.period_name, ap.financial_year, ap.period_type, ap.start_date, ap.end_date, ap.status,
        ap.closed_by, ap.closed_at,
        (SELECT count(*) FROM public.journal_entries je WHERE je.accounting_period_id = ap.id AND je.status = 'posted') AS posted_journals,
        (SELECT count(*) FROM public.journal_entries je WHERE je.accounting_period_id = ap.id AND je.status IN ('draft','submitted')) AS pending_journals
      FROM public.accounting_periods ap
      WHERE (p_filters->>'period_id' IS NULL OR ap.id = (p_filters->>'period_id')::uuid)
        AND (p_filters->>'start_date' IS NULL OR ap.end_date >= (p_filters->>'start_date')::date)
        AND (p_filters->>'end_date' IS NULL OR ap.start_date <= (p_filters->>'end_date')::date)
        AND (p_filters->>'status' IS NULL OR ap.status = p_filters->>'status')
    )
    SELECT COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.to_jsonb(p)) FROM (SELECT * FROM q ORDER BY start_date DESC, id LIMIT p_limit OFFSET p_offset) p), '[]'::jsonb), (SELECT count(*) FROM q)
      INTO v_rows, v_count;
    RETURN pg_catalog.jsonb_build_object('rows', v_rows, 'count', v_count, 'totals', '{}'::jsonb);
  ELSE
    IF NOT public.has_permission('accounting', 'view') THEN RAISE EXCEPTION 'Source permission denied.' USING ERRCODE = '42501'; END IF;
    WITH q AS (
      SELECT je.id AS journal_entry_id, je.entry_number AS journal_number, je.entry_date AS date,
        je.status AS journal_status, je.description AS journal_description, je.reversal_of_id, je.reversal_reason,
        l.id AS line_id, l.line_number, l.description AS line_description,
        coa.id AS account_id, coa.account_code, coa.account_name, coa.account_name_ku, coa.account_name_ar,
        coa.account_type, coa.normal_balance, coa.is_active,
        l.debit::text AS debit, l.credit::text AS credit,
        CASE WHEN v_num IN (24,30,31) THEN date_trunc('month', je.entry_date)::date::text
             WHEN v_num IN (11,58) THEN date_trunc('year', je.entry_date)::date::text
             ELSE NULL END AS grouping_period
      FROM public.journal_entry_lines l
      JOIN public.journal_entries je ON je.id = l.journal_entry_id
      JOIN public.chart_of_accounts coa ON coa.id = l.account_id
      WHERE (je.status = 'posted' OR v_num = 52 AND je.status IN ('draft','submitted'))
        AND (p_filters->>'start_date' IS NULL OR je.entry_date >= (p_filters->>'start_date')::date)
        AND (p_filters->>'end_date' IS NULL OR je.entry_date <= (p_filters->>'end_date')::date)
        AND (p_filters->>'account_id' IS NULL OR coa.id = (p_filters->>'account_id')::uuid)
        AND (p_filters->>'period_id' IS NULL OR je.accounting_period_id = (p_filters->>'period_id')::uuid)
        AND (v_num NOT IN (24,30,31) OR coa.account_type = 'expense')
        AND (v_num NOT IN (1,56,57,58,59,61) OR coa.account_type IN ('revenue','expense'))
        AND (v_num <> 52 OR je.reversal_of_id IS NOT NULL)
        AND (v_num NOT IN (9) OR je.entry_date <= COALESCE((p_filters->>'end_date')::date, CURRENT_DATE))
    ), filtered AS (
      SELECT * FROM q
      WHERE (v_num <> 30 OR grouping_period IS NOT NULL)
        AND (v_num <> 1 OR account_type IN ('revenue','expense'))
        AND (v_num <> 4 OR TRUE)
    ), totals AS (
      SELECT COALESCE(sum(CASE WHEN v_num <> 52 OR journal_status = 'posted' THEN debit::numeric ELSE 0 END),0)::text AS debit,
             COALESCE(sum(CASE WHEN v_num <> 52 OR journal_status = 'posted' THEN credit::numeric ELSE 0 END),0)::text AS credit FROM filtered
    ), aggregates AS (
      SELECT CASE WHEN v_num IN (10,30,56,61) THEN pg_catalog.to_char(date_trunc('month', date::date), 'YYYY-MM')
                  WHEN v_num IN (11,31,58) THEN pg_catalog.to_char(date_trunc('year', date::date), 'YYYY')
                  WHEN v_num = 57 THEN pg_catalog.to_char(date_trunc('quarter', date::date), 'YYYY') || '-Q' || pg_catalog.date_part('quarter', date::date)::integer::text
                  ELSE NULL END AS period,
        account_id, account_code, account_name, account_name_ku, account_name_ar, account_type, normal_balance, is_active,
        COALESCE(sum(debit::numeric),0)::text AS debit, COALESCE(sum(credit::numeric),0)::text AS credit,
        (CASE WHEN normal_balance = 'debit' THEN sum(debit::numeric)-sum(credit::numeric) ELSE sum(credit::numeric)-sum(debit::numeric) END)::text AS net_movement,
        count(*)::text AS line_count
      FROM filtered
      GROUP BY CASE WHEN v_num IN (10,30,56,61) THEN pg_catalog.to_char(date_trunc('month', date::date), 'YYYY-MM')
                    WHEN v_num IN (11,31,58) THEN pg_catalog.to_char(date_trunc('year', date::date), 'YYYY')
                    WHEN v_num = 57 THEN pg_catalog.to_char(date_trunc('quarter', date::date), 'YYYY') || '-Q' || pg_catalog.date_part('quarter', date::date)::integer::text
                    ELSE NULL END,
        account_id, account_code, account_name, account_name_ku, account_name_ar, account_type, normal_balance, is_active
    ), result_rows AS (
      SELECT pg_catalog.to_jsonb(a) AS payload, COALESCE(a.period,'') AS sort_period, a.account_code, a.account_code AS sort_tie
      FROM aggregates a
      WHERE v_num IN (1,4,9,10,11,12,24,30,31,56,57,58,59,61)
      UNION ALL
      SELECT pg_catalog.to_jsonb(f) AS payload, f.date::text AS sort_period, f.account_code,
        f.journal_entry_id::text || pg_catalog.lpad(f.line_number::text,10,'0') AS sort_tie
      FROM filtered f
      WHERE v_num NOT IN (1,4,9,10,11,12,24,30,31,56,57,58,59,61)
    ), page AS (
      SELECT payload, sort_period, account_code, sort_tie FROM result_rows ORDER BY sort_period DESC, account_code, sort_tie LIMIT p_limit OFFSET p_offset
    )
    SELECT COALESCE((SELECT pg_catalog.jsonb_agg(payload ORDER BY sort_period DESC, account_code, sort_tie) FROM page), '[]'::jsonb),
      (SELECT count(*) FROM result_rows), (SELECT debit FROM totals), (SELECT credit FROM totals)
      INTO v_rows, v_count, v_debit, v_credit;
    RETURN pg_catalog.jsonb_build_object('rows', v_rows, 'count', v_count,
      'totals', pg_catalog.jsonb_build_object('debit', v_debit, 'credit', v_credit),
      'currency', NULL, 'complete_history', false);
  END IF;
END;
$function$;
