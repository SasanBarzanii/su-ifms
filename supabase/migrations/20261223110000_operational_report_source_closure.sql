-- Financial registers use recorded inputs; they neither create policy nor certify statements.
-- The institution chooses which revenue accounts are reported as other income.
CREATE FUNCTION private.other_income_policy(p_date date)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $$
 SELECT s.value_text::jsonb FROM public.institutional_policy_settings s
 WHERE s.setting_key='reports.other_income' AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
   AND s.value_type='json' AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;
CREATE FUNCTION private.validate_other_income_report_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE config jsonb; ids uuid[];
BEGIN
 IF NEW.value_type<>'json' THEN RAISE EXCEPTION 'report_other_income_policy_required' USING ERRCODE='23514'; END IF;
 config:=NEW.value_text::jsonb;
 IF jsonb_typeof(config->'account_ids') IS DISTINCT FROM 'array' OR jsonb_array_length(config->'account_ids') NOT BETWEEN 1 AND 500 THEN
   RAISE EXCEPTION 'report_other_income_policy_required' USING ERRCODE='23514';
 END IF;
 BEGIN
   SELECT array_agg(x.v::uuid) INTO ids FROM jsonb_array_elements_text(config->'account_ids') x(v);
 EXCEPTION WHEN invalid_text_representation THEN
   RAISE EXCEPTION 'report_other_income_policy_required' USING ERRCODE='23514';
 END;
 IF (SELECT count(*) FROM public.chart_of_accounts WHERE id=ANY(ids) AND account_type='revenue' AND is_postable)<>cardinality(ids) THEN
   RAISE EXCEPTION 'report_other_income_policy_required' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER validate_other_income_report_policy BEFORE INSERT OR UPDATE OF status ON public.institutional_policy_settings
 FOR EACH ROW WHEN (NEW.setting_key='reports.other_income' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_other_income_report_policy();
REVOKE ALL ON FUNCTION private.other_income_policy(date),private.validate_other_income_report_policy() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.operational_report_capability(p_number integer,p_unit uuid,p_export boolean DEFAULT false)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE domain text; source text; extra text;
BEGIN
 CASE
  WHEN p_number IN (15,20,21,22) THEN domain:='student_finance'; source:='student_finance'; extra:='tuition';
  WHEN p_number=18 THEN domain:='student_finance'; source:='student_finance'; extra:='student_grants';
  WHEN p_number IN (9,23) THEN domain:='accounting'; source:='accounting';
  WHEN p_number IN (25,26,28,29) THEN domain:='procurement'; source:='expenses'; extra:='procurement';
  WHEN p_number IN (32,34,35,37) THEN domain:='budget'; source:='budget';
  WHEN p_number BETWEEN 38 AND 43 THEN domain:='payroll'; source:='payroll';
  WHEN p_number BETWEEN 44 AND 49 THEN domain:='assets'; source:='assets';
  ELSE RETURN false;
 END CASE;
 IF auth.uid() IS NULL OR NOT public.has_permission('reports','view')
  OR NOT public.has_permission('reports','view_'||domain) OR NOT public.has_permission(source,'view')
  OR (extra IS NOT NULL AND NOT public.has_permission(extra,'view'))
  OR (p_export AND NOT public.has_permission('reports','export_'||domain)) THEN RETURN false;
 END IF;
 IF domain='payroll' THEN
  RETURN p_unit IS NOT NULL AND private.payroll_permitted(p_unit,'view')
    AND (NOT p_export OR private.payroll_permitted(p_unit,'export'));
 END IF;
 RETURN true;
END $$;
REVOKE ALL ON FUNCTION private.operational_report_capability(integer,uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.operational_report_rows(p_number integer,p_from date,p_to date,p_year integer,p_unit uuid)
RETURNS TABLE(sort_key text, data jsonb)
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=''
AS $$
BEGIN
 IF p_number=9 THEN
  RETURN QUERY
    WITH q AS (
      SELECT a.account_code,a.account_name,a.account_name_ku,a.account_name_ar,a.account_type,a.normal_balance,
       COALESCE(sum(l.debit-l.credit) FILTER(WHERE e.entry_date<p_from),0) AS opening,
       COALESCE(sum(l.debit) FILTER(WHERE e.entry_date>=p_from),0) AS debit,
       COALESCE(sum(l.credit) FILTER(WHERE e.entry_date>=p_from),0) AS credit
      FROM public.journal_entries e JOIN public.journal_entry_lines l ON l.journal_entry_id=e.id
      JOIN public.chart_of_accounts a ON a.id=l.account_id
      WHERE e.status='posted' AND e.entry_date<=p_to
      GROUP BY a.id,a.account_code,a.account_name,a.account_name_ku,a.account_name_ar,a.account_type,a.normal_balance
    )
    SELECT q.account_code::text,jsonb_build_object('account_code',q.account_code,'account_name',q.account_name,
     'account_name_ar',q.account_name_ar,'account_name_ku',q.account_name_ku,'account_type',q.account_type,
     'opening_balance',CASE WHEN q.normal_balance='credit' THEN (-q.opening)::text ELSE q.opening::text END,
     'debit',q.debit::text,'credit',q.credit::text,
     'closing_balance',CASE WHEN q.normal_balance='credit' THEN (-q.opening-q.debit+q.credit)::text ELSE (q.opening+q.debit-q.credit)::text END)
    FROM q;
 ELSIF p_number IN (15,20,21,22) THEN
  RETURN QUERY
   WITH q AS (
     SELECT CASE p_number WHEN 20 THEN f.faculty_name::text WHEN 21 THEN f.department_name::text
       WHEN 22 THEN a.academic_year::text ELSE to_char(j.event_date,'YYYY-MM') END AS dimension,
       j.kind,j.currency,j.amount
     FROM private.tuition_journal_events j
     JOIN public.tuition_payments p ON p.id=COALESCE(j.receipt_id,j.event_id)
     JOIN public.tuition_installments i ON i.id=p.installment_id
     JOIN public.student_tuition_accounts a ON a.id=i.account_id
     JOIN public.tuition_fee_schedules f ON f.id=a.fee_schedule_id
     WHERE j.event_date BETWEEN p_from AND p_to AND j.kind IN ('tuition_receipt','tuition_refund','tuition_reversal')
   )
   SELECT concat(q.dimension,':',q.currency),jsonb_build_object('dimension',q.dimension,'currency',q.currency,
    'collected_amount',COALESCE(sum(q.amount) FILTER(WHERE q.kind='tuition_receipt'),0)::text,
    'corrected_amount',COALESCE(sum(q.amount) FILTER(WHERE q.kind<>'tuition_receipt'),0)::text,
    'net_collected',sum(CASE WHEN q.kind='tuition_receipt' THEN q.amount ELSE -q.amount END)::text)
   FROM q GROUP BY q.dimension,q.currency;
 ELSIF p_number=18 THEN
  RETURN QUERY SELECT concat(d.payment_date,d.id),jsonb_build_object('date',d.payment_date,'program_code',g.program_code,
    'program_name',g.name,'payer_type',d.payer_type,'payment_reference',d.payment_reference,
    'currency',d.currency,'amount',d.amount::text)
    FROM public.student_grant_disbursements d
    JOIN public.student_grant_awards w ON w.id=d.award_id JOIN public.student_grant_programs g ON g.id=w.program_id
    WHERE d.payment_date BETWEEN p_from AND p_to AND d.payer_type='university';
 ELSIF p_number=25 THEN
  RETURN QUERY
   SELECT concat(e.expense_date,e.id),jsonb_build_object('date',e.expense_date,'reference',e.reference_number,
     'organization',u.unit_name,'category',e.category,'currency',e.currency_code,'amount',e.amount::text)
   FROM public.expense_records e JOIN private.budget_allocations b ON b.id=e.budget_allocation_id AND b.unit_id IS NOT NULL
   LEFT JOIN LATERAL (SELECT x.unit_name FROM public.organizational_unit_versions x WHERE x.organizational_unit_id=b.unit_id ORDER BY x.recorded_at DESC,x.id DESC LIMIT 1) u ON true
   WHERE e.status='approved' AND e.expense_date BETWEEN p_from AND p_to;
 ELSIF p_number=23 THEN
  IF EXISTS (SELECT FROM generate_series(0,p_to-p_from) d(n) WHERE private.other_income_policy(p_from+d.n) IS NULL) THEN
   RAISE EXCEPTION 'report_other_income_policy_required' USING ERRCODE='23514';
  END IF;
  RETURN QUERY SELECT a.account_code::text,jsonb_build_object(
    'account_code',a.account_code,'account_name',a.account_name,'account_name_ku',a.account_name_ku,'account_name_ar',a.account_name_ar,
    'credit',sum(l.credit)::text,'debit',sum(l.debit)::text,'net_movement',sum(l.credit-l.debit)::text)
    FROM public.journal_entries e JOIN public.journal_entry_lines l ON l.journal_entry_id=e.id
    JOIN public.chart_of_accounts a ON a.id=l.account_id
    WHERE e.status='posted' AND e.entry_date BETWEEN p_from AND p_to AND a.account_type='revenue'
      AND (private.other_income_policy(e.entry_date)->'account_ids') ? l.account_id::text
    GROUP BY a.id,a.account_code,a.account_name,a.account_name_ku,a.account_name_ar;
 ELSIF p_number IN (26,28) THEN
  RETURN QUERY
   WITH activity AS (
    SELECT (d.decided_at AT TIME ZONE 'UTC')::date AS date,p.id,e.supplier_invoice_number AS invoice,
     e.purchase_order_id,s.supplier_name,p.payment_reference AS reference,'settlement'::text AS event,p.amount AS amount,p.currency_code
    FROM public.expense_payment_decisions d JOIN public.expense_payments p ON p.id=d.payment_id
    JOIN public.expense_records e ON e.id=p.expense_record_id JOIN public.suppliers s ON s.id=e.supplier_id
    WHERE d.decision='confirmed' AND e.expense_type='supplier_invoice'
     AND d.decided_at>=(p_from::timestamp AT TIME ZONE 'UTC') AND d.decided_at<((p_to+1)::timestamp AT TIME ZONE 'UTC')
     AND (p_number=26 OR e.purchase_order_id IS NOT NULL)
    UNION ALL
    SELECT st.effective_on,c.id,e.supplier_invoice_number,e.purchase_order_id,s.supplier_name,st.reference,
     'confirmed_return'::text,-c.amount,p.currency_code
    FROM private.expense_payment_corrections c JOIN private.expense_correction_steps st ON st.correction_id=c.id
    JOIN public.expense_payments p ON p.id=c.payment_id JOIN public.expense_records e ON e.id=c.expense_id
    JOIN public.suppliers s ON s.id=e.supplier_id
    WHERE st.stage='settlement' AND st.action='confirm' AND e.expense_type='supplier_invoice'
     AND st.effective_on BETWEEN p_from AND p_to AND (p_number=26 OR e.purchase_order_id IS NOT NULL)
   )
   SELECT concat(x.date,x.id),jsonb_build_object('date',x.date,'invoice',x.invoice,'po_number',po.po_number,
    'supplier_name',x.supplier_name,'reference',x.reference,'event',x.event,'currency',x.currency_code,'amount',x.amount::text)
   FROM activity x LEFT JOIN public.purchase_orders po ON po.id=x.purchase_order_id;
 ELSIF p_number=29 THEN
  RETURN QUERY
   WITH invoices AS (
     SELECT e.id,e.supplier_invoice_number,e.due_date,e.currency_code,e.amount,s.supplier_name,po.po_number,
        COALESCE(p.gross,0) AS settled,COALESCE(r.reopened,0) AS reopened
     FROM public.expense_records e JOIN public.suppliers s ON s.id=e.supplier_id
     LEFT JOIN public.purchase_orders po ON po.id=e.purchase_order_id
     LEFT JOIN LATERAL (
       SELECT sum(x.amount) AS gross FROM public.expense_payments x
       JOIN public.expense_payment_decisions d ON d.payment_id=x.id AND d.decision='confirmed'
       WHERE x.expense_record_id=e.id AND d.decided_at < ((p_to+1)::timestamp AT TIME ZONE 'UTC')
     ) p ON true
     LEFT JOIN LATERAL (
       SELECT sum(c.amount) AS reopened FROM private.expense_payment_corrections c
       JOIN private.expense_correction_steps t ON t.correction_id=c.id AND t.stage='settlement' AND t.action='confirm'
       WHERE c.expense_id=e.id AND c.mode='reissue' AND t.effective_on<=p_to
     ) r ON true
     WHERE e.expense_type='supplier_invoice' AND e.status='approved'
       AND e.approved_at<((p_to+1)::timestamp AT TIME ZONE 'UTC')
   )
   SELECT concat(COALESCE(i.due_date,DATE '9999-12-31'),i.id),jsonb_build_object(
     'invoice',i.supplier_invoice_number,'po_number',i.po_number,'supplier_name',i.supplier_name,
     'due_date',i.due_date,'currency',i.currency_code,'invoice_amount',i.amount::text,
     'settled_amount',i.settled::text,'reopened_amount',i.reopened::text,
     'outstanding_amount',(i.amount-i.settled+i.reopened)::text)
   FROM invoices i WHERE i.amount-i.settled+i.reopened<>0;
 ELSIF p_number IN (32,34,35,37) THEN
  RETURN QUERY
   SELECT concat(c.account_code,':',b.currency,':',b.id),jsonb_build_object('financial_year',b.fiscal_year,
    'account_code',c.account_code,'account_name',c.account_name,'account_name_ku',c.account_name_ku,'account_name_ar',c.account_name_ar,
    'organization',u.unit_name,'currency',b.currency,'allocated',b.allocated::text,'reserved',b.reserved::text,
    'committed',b.committed::text,'spent',b.spent::text,
    'available',(b.allocated-b.reserved-b.committed-b.spent)::text,'closed',b.closed)
   FROM private.budget_allocations b JOIN public.chart_of_accounts c ON c.id=b.account_id
   LEFT JOIN LATERAL (SELECT x.unit_name FROM public.organizational_unit_versions x WHERE x.organizational_unit_id=b.unit_id ORDER BY x.recorded_at DESC,x.id DESC LIMIT 1) u ON true
   WHERE b.fiscal_year=p_year AND b.revision>0 AND (p_number<>37 OR b.unit_id IS NOT NULL);
 ELSIF p_number BETWEEN 38 AND 43 THEN
  IF p_number IN (40,41,42) THEN
   RETURN QUERY
    SELECT concat(per.ends_on,':',r.currency_code,':',l.component_code,':',r.id),jsonb_build_object(
      'period_name',per.name,'date',(r.settled_at AT TIME ZONE 'UTC')::date,'currency',r.currency_code,'component',l.component_code,
      'amount',sum(l.amount)::text)
    FROM public.payroll_result_lines l JOIN public.payroll_run_results rr ON rr.id=l.result_id JOIN public.payroll_runs r ON r.id=rr.run_id
    JOIN public.payroll_periods per ON (per.org_unit_id,per.id)=(r.org_unit_id,r.period_id)
    JOIN public.payroll_policy_versions cfg ON cfg.id=l.policy_id
    WHERE r.org_unit_id=p_unit AND r.status IN ('settled','reconciled') AND (r.settled_at AT TIME ZONE 'UTC')::date BETWEEN p_from AND p_to
     AND ((p_number=41 AND l.component_kind='deduction') OR (p_number IN (40,42) AND l.component_kind='earning'
       AND EXISTS (SELECT FROM jsonb_array_elements(cfg.configuration->'components') x
        WHERE x->>'code'=l.component_code AND x->>'report_category'=CASE p_number WHEN 40 THEN 'benefits_allowances' ELSE 'overtime' END)))
    GROUP BY per.name,per.ends_on,(r.settled_at AT TIME ZONE 'UTC')::date,r.currency_code,l.component_code,r.id;
  ELSE
   RETURN QUERY
   SELECT concat(per.ends_on,':',r.currency_code,':',r.id),jsonb_build_object(
     'period_name',per.name,'date',(r.settled_at AT TIME ZONE 'UTC')::date,'organization',u.unit_name,'currency',r.currency_code,
     'employee_count',count(rr.id),'gross_pay',sum(rr.gross_pay)::text,'deductions',sum(rr.deductions)::text,
     'net_pay',sum(rr.net_pay)::text,'employer_contributions',sum(rr.employer_contributions)::text,
     'staff_cost',sum(rr.gross_pay+rr.employer_contributions)::text)
    FROM public.payroll_runs r JOIN public.payroll_run_results rr ON rr.run_id=r.id
    JOIN public.payroll_periods per ON (per.org_unit_id,per.id)=(r.org_unit_id,r.period_id)
    LEFT JOIN LATERAL (SELECT x.unit_name FROM public.organizational_unit_versions x WHERE x.organizational_unit_id=r.org_unit_id ORDER BY x.recorded_at DESC,x.id DESC LIMIT 1) u ON true
    WHERE r.org_unit_id=p_unit AND r.status IN ('settled','reconciled') AND (r.settled_at AT TIME ZONE 'UTC')::date BETWEEN p_from AND p_to
    GROUP BY per.name,per.ends_on,(r.settled_at AT TIME ZONE 'UTC')::date,r.currency_code,r.id,u.unit_name;
  END IF;
 ELSIF p_number IN (44,49) THEN
  RETURN QUERY SELECT a.asset_tag::text,jsonb_build_object('asset_tag',a.asset_tag,'asset_name',a.asset_name,
   'category',a.category,'date',a.acquisition_date,'status',a.status,'location',a.location,'currency',a.currency_code,
   'acquisition_cost',a.acquisition_cost::text)
   FROM public.fixed_assets a WHERE a.acquisition_date BETWEEN p_from AND p_to AND (p_number=44 OR a.status='active');
 ELSIF p_number=45 THEN
  RETURN QUERY SELECT a.asset_tag::text,jsonb_build_object('asset_tag',a.asset_tag,'asset_name',a.asset_name,'category',a.category,
   'date',p_to,'currency',a.currency_code,'acquisition_cost',a.acquisition_cost::text,
   'accumulated_depreciation',COALESCE(d.amount,0)::text,'carrying_amount',(a.acquisition_cost-COALESCE(d.amount,0))::text)
   FROM private.asset_capitalizations c JOIN public.fixed_assets a ON a.id=c.asset_id
   JOIN private.asset_lifecycle_requests r ON r.id=c.request_id AND r.decision='approved' AND r.event_date<=p_to
   LEFT JOIN LATERAL (SELECT sum(x.amount) AS amount FROM private.asset_depreciation_events x WHERE x.asset_id=a.id AND x.event_date<=p_to) d ON true
   WHERE a.acquisition_date<=p_to AND (a.disposal_date IS NULL OR a.disposal_date>p_to) AND NOT EXISTS(SELECT FROM private.asset_disposals x WHERE x.asset_id=a.id AND x.disposed_on<=p_to);
 ELSIF p_number=46 THEN
  RETURN QUERY SELECT concat(d.event_date,d.id),jsonb_build_object('asset_tag',a.asset_tag,'asset_name',a.asset_name,
   'date',d.event_date,'month',d.month,'currency',a.currency_code,'amount',d.amount::text,
   'accumulated_depreciation',d.accumulated::text)
   FROM private.asset_depreciation_events d JOIN public.fixed_assets a ON a.id=d.asset_id WHERE d.event_date BETWEEN p_from AND p_to;
 ELSIF p_number=47 THEN
  RETURN QUERY SELECT concat(a.acquisition_date,a.id),jsonb_build_object('asset_tag',a.asset_tag,'asset_name',a.asset_name,
   'category',a.category,'date',a.acquisition_date,'currency',a.currency_code,'acquisition_cost',a.acquisition_cost::text)
   FROM private.asset_capitalizations c JOIN public.fixed_assets a ON a.id=c.asset_id
   JOIN private.asset_lifecycle_requests r ON r.id=c.request_id AND r.decision='approved'
   WHERE a.acquisition_date BETWEEN p_from AND p_to;
 ELSIF p_number=48 THEN
  RETURN QUERY SELECT concat(d.disposed_on,a.id),jsonb_build_object('asset_tag',a.asset_tag,'asset_name',a.asset_name,
   'date',d.disposed_on,'currency',a.currency_code,'disposal_proceeds',d.proceeds::text)
   FROM private.asset_disposals d JOIN public.fixed_assets a ON a.id=d.asset_id WHERE d.disposed_on BETWEEN p_from AND p_to;
 END IF;
END $$;
REVOKE ALL ON FUNCTION private.operational_report_rows(integer,date,date,integer,uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.get_operational_report_page(p_number integer,p_filters jsonb,p_limit integer,p_offset integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE begin_date date; end_date date; budget_year integer; org uuid; payload jsonb;
BEGIN
 IF p_number IS NULL OR p_filters IS NULL OR jsonb_typeof(p_filters)<>'object'
  OR octet_length(p_filters::text)>4096 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100
  OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 1000000 THEN
   RAISE EXCEPTION 'Invalid operational report query' USING ERRCODE='22023';
 END IF;
 org:=NULLIF(p_filters->>'org_unit_id','')::uuid;
 IF NOT private.operational_report_capability(p_number,org,false) THEN
   RAISE EXCEPTION 'Operational report access denied' USING ERRCODE='42501';
 END IF;
 IF p_number IN (32,34,35,37) THEN
  budget_year:=NULLIF(p_filters->>'financial_year','')::integer;
  IF budget_year IS NULL OR budget_year NOT BETWEEN 1 AND 9998 THEN RAISE EXCEPTION 'Choose a valid financial year' USING ERRCODE='22023'; END IF;
 ELSE
  begin_date:=NULLIF(p_filters->>'start_date','')::date;
  end_date:=NULLIF(p_filters->>'end_date','')::date;
  IF begin_date IS NULL OR end_date IS NULL OR end_date-begin_date NOT BETWEEN 0 AND 365 THEN
    RAISE EXCEPTION 'Choose one to 366 days' USING ERRCODE='22023';
  END IF;
 END IF;
 WITH rows AS MATERIALIZED (SELECT * FROM private.operational_report_rows(p_number,begin_date,end_date,budget_year,org)),
 page AS (SELECT * FROM rows ORDER BY sort_key DESC LIMIT p_limit OFFSET p_offset)
 SELECT jsonb_build_object('count',(SELECT count(*) FROM rows),
   'rows',COALESCE((SELECT jsonb_agg(data ORDER BY sort_key DESC) FROM page),'[]'::jsonb),'totals','{}'::jsonb)
 INTO payload;
 RETURN payload;
END $$;
REVOKE ALL ON FUNCTION public.get_operational_report_page(integer,jsonb,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_operational_report_page(integer,jsonb,integer,integer) TO authenticated;

CREATE OR REPLACE FUNCTION public.record_financial_report_request(
  p_report_id text,
  p_output_format text,
  p_filters jsonb
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_id uuid;
  v_module text;
  v_num integer;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required.' USING ERRCODE = '42501'; END IF;
  IF NOT public.has_permission('reports', 'view') THEN RAISE EXCEPTION 'Report access denied.' USING ERRCODE = '42501'; END IF;
  IF p_report_id IS NULL OR p_output_format IS NULL OR p_report_id !~ '^financial-[0-9]{2}-[a-z0-9-]{2,100}$' OR p_output_format NOT IN ('view', 'pdf', 'xlsx', 'csv') THEN
    RAISE EXCEPTION 'Invalid report request.' USING ERRCODE = '22023';
  END IF;
  IF p_filters IS NULL OR pg_catalog.jsonb_typeof(p_filters) <> 'object' OR pg_catalog.octet_length(p_filters::text) > 4096 THEN
    RAISE EXCEPTION 'Invalid report filters.' USING ERRCODE = '22023';
  END IF;
  v_num := pg_catalog.substr(p_report_id, 11, 2)::integer;
  IF v_num NOT BETWEEN 1 AND 63 THEN RAISE EXCEPTION 'Unknown report.' USING ERRCODE = '22023'; END IF;
  IF v_num IN (9,15,18,20,21,22,23,25,26,28,29,32,34,35,37,38,39,40,41,42,43,44,45,46,47,48,49)
      AND p_report_id <> ('financial-'||lpad(v_num::text,2,'0')||'-tuition') THEN
    IF NOT private.operational_report_capability(v_num,NULLIF(p_filters->>'org_unit_id','')::uuid,p_output_format<>'view') THEN
      RAISE EXCEPTION 'Operational report audit permission denied.' USING ERRCODE='42501';
    END IF;
    INSERT INTO public.financial_report_run_requests(user_id, report_id, output_format, filters)
      VALUES (auth.uid(), p_report_id, p_output_format, p_filters) RETURNING id INTO v_id;
    RETURN v_id;
  END IF;
  v_module := CASE WHEN v_num BETWEEN 38 AND 43 THEN 'payroll'
                   WHEN v_num BETWEEN 44 AND 49 THEN 'assets'
                   WHEN v_num BETWEEN 50 AND 55 THEN 'audit'
                   WHEN v_num BETWEEN 32 AND 37 THEN 'budget'
                   WHEN v_num BETWEEN 15 AND 23 THEN 'student_finance'
                   WHEN v_num = 27 THEN 'procurement'
                   ELSE 'accounting' END;
  IF NOT public.has_permission('reports', 'view_' || v_module) THEN
    RAISE EXCEPTION 'Report permission denied.' USING ERRCODE = '42501';
  END IF;
  IF NOT public.has_permission(v_module, 'view') THEN
    RAISE EXCEPTION 'Source permission denied.' USING ERRCODE = '42501';
  END IF;
  IF (v_num IN (33,36,52) AND NOT public.has_permission('accounting','view'))
     OR (v_num BETWEEN 15 AND 23 AND NOT public.has_permission('tuition','view')) THEN
    RAISE EXCEPTION 'Additional source permission denied.' USING ERRCODE = '42501';
  END IF;
  IF p_output_format <> 'view' AND v_num <> 13 AND NOT public.has_permission('reports', 'export_' || v_module) THEN
    RAISE EXCEPTION 'Report export permission denied.' USING ERRCODE = '42501';
  END IF;
  IF p_output_format <> 'view' AND v_num IN (13,52) AND NOT public.has_permission('reports', 'export_operational') THEN
    RAISE EXCEPTION 'Operational report export permission denied.' USING ERRCODE = '42501';
  END IF;
  INSERT INTO public.financial_report_run_requests(user_id, report_id, output_format, filters)
    VALUES (auth.uid(), p_report_id, p_output_format, p_filters)
    RETURNING id INTO v_id;
  RETURN v_id;
END;
$function$;

ALTER FUNCTION public.record_financial_report_request(text, text, jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_financial_report_request(text, text, jsonb) FROM PUBLIC, anon, postgres, service_role;
GRANT EXECUTE ON FUNCTION public.record_financial_report_request(text, text, jsonb) TO authenticated;

-- Keep audit report labels aligned to their recorded evidence.
-- This RPC is deliberately invoker-rights: source table RLS remains in force.
-- Amounts are converted to text inside PostgreSQL before JSON serialization.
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
             lower(action) ~ '(^|_)(approve|approved|reject|rejected|authorize|authorized|authorization|role|permission)(_|$)')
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

ALTER FUNCTION public.get_financial_report_page(integer, jsonb, integer, integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_financial_report_page(integer, jsonb, integer, integer) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_financial_report_page(integer, jsonb, integer, integer) TO authenticated;

-- Optional, effective-dated report classification for earning components.
-- No category is defaulted or inferred from the component label.
CREATE FUNCTION private.validate_payroll_reporting_categories()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$
BEGIN
 IF jsonb_typeof(NEW.configuration->'components')='array' AND EXISTS (
   SELECT FROM jsonb_array_elements(NEW.configuration->'components') x
   WHERE x ? 'report_category' AND (x->>'report_category' IS NULL
      OR x->>'report_category' NOT IN ('benefits_allowances','overtime')
      OR x->>'kind' IS DISTINCT FROM 'earning')
 ) THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.validate_payroll_reporting_categories() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER payroll_reporting_categories_validate BEFORE INSERT OR UPDATE OF configuration ON public.payroll_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.validate_payroll_reporting_categories();
