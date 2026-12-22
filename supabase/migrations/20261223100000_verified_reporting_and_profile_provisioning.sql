-- Profile provisioning is an auth trigger, not a client RPC.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE requested_language text := lower(btrim(NEW.raw_user_meta_data ->> 'preferred_language'));
BEGIN
  INSERT INTO public.profiles(user_id,full_name,preferred_language,created_at,updated_at)
  VALUES (
    NEW.id,
    left(COALESCE(NULLIF(btrim(NEW.raw_user_meta_data ->> 'full_name'), ''),
         NULLIF(split_part(COALESCE(NEW.email,''),'@',1),''),'New User'), 250),
    CASE WHEN requested_language IN ('en','ku','ar') THEN requested_language ELSE 'en' END,
    now(),now()
  )
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END $$;

REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC,anon,authenticated,service_role;

-- A capability definition is not a university policy or a user/role assignment.
INSERT INTO public.permissions(module,action,description) VALUES ('dashboard','view','Open the Executive Dashboard')
ON CONFLICT(module,action) DO NOTHING;

-- Scoped dashboard values come only from the same posted journal entries as the ledger.
-- Currency is not assumed: historical ledger lines do not record a unit.
CREATE FUNCTION public.get_dashboard_accounting_summary(p_start date,p_end date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=''
AS $$
DECLARE result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('dashboard','view') OR NOT public.has_permission('accounting','view') THEN
   RAISE EXCEPTION 'Dashboard accounting access denied.' USING ERRCODE='42501';
 END IF;
 IF p_start IS NULL OR p_end IS NULL OR p_end-p_start NOT BETWEEN 0 AND 365 THEN
   RAISE EXCEPTION 'The dashboard date range must contain one to 366 days.' USING ERRCODE='22023';
 END IF;
 WITH movements AS (
  SELECT e.id,e.entry_date,a.account_type,l.debit,l.credit
  FROM public.journal_entries e JOIN public.journal_entry_lines l ON l.journal_entry_id=e.id
  JOIN public.chart_of_accounts a ON a.id=l.account_id
  WHERE e.status='posted' AND e.entry_date BETWEEN p_start AND p_end
 ), months AS (
  SELECT date_trunc('month',entry_date)::date AS month,
    COALESCE(sum(credit-debit) FILTER (WHERE account_type='revenue'),0)::text AS revenue,
    COALESCE(sum(debit-credit) FILTER (WHERE account_type='expense'),0)::text AS expenses
  FROM movements GROUP BY 1
 )
 SELECT jsonb_build_object(
  'revenue',COALESCE(sum(credit-debit) FILTER (WHERE account_type='revenue'),0)::text,
  'expenses',COALESCE(sum(debit-credit) FILTER (WHERE account_type='expense'),0)::text,
  'debit',COALESCE(sum(debit),0)::text,'credit',COALESCE(sum(credit),0)::text,
  'posted_journals',count(DISTINCT id),
  'submitted_journals',(SELECT count(*) FROM public.journal_entries e WHERE e.status='submitted' AND e.entry_date BETWEEN p_start AND p_end),
  'months',COALESCE((SELECT jsonb_agg(to_jsonb(m) ORDER BY m.month) FROM months m),'[]'::jsonb)
 )
 INTO result FROM movements;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.get_dashboard_accounting_summary(date,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_dashboard_accounting_summary(date,date) TO authenticated;

-- CSV is a separately permissioned export and must be recorded under its real format.
ALTER TABLE public.financial_report_run_requests DROP CONSTRAINT financial_report_run_requests_output_format_check;
ALTER TABLE public.financial_report_run_requests ADD CONSTRAINT financial_report_run_requests_output_format_check
 CHECK (output_format IN ('view','pdf','xlsx','csv'));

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
