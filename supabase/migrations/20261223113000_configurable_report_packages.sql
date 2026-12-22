-- Finance staff certify report inputs; this migration defines capabilities, never institutional values.
CREATE TABLE private.financial_statement_packages (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 report_number integer NOT NULL CHECK(report_number IN (2,3,60,62,63)),
 period_start date NOT NULL, period_end date NOT NULL,
 CHECK (period_end-period_start BETWEEN 0 AND 365),
 version integer NOT NULL CHECK(version>0),
 source_reference text NOT NULL CHECK(char_length(btrim(source_reference)) BETWEEN 1 AND 300),
 payload jsonb NOT NULL,
 preview_rows jsonb NOT NULL,
 created_by uuid NOT NULL REFERENCES auth.users(id),
 created_at timestamptz NOT NULL DEFAULT now(),
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','approved','rejected')),
 decided_by uuid REFERENCES auth.users(id),
 decided_at timestamptz,
 decision_reference text,
 result_rows jsonb,
 CHECK ((status='draft')=(decided_by IS NULL)),
 CHECK ((status='draft')=(decided_at IS NULL)),
 CHECK ((status='draft')=(decision_reference IS NULL)),
 CHECK ((status='approved')=(result_rows IS NOT NULL)),
 CHECK (decided_by IS NULL OR decided_by<>created_by),
 UNIQUE(report_number,period_start,period_end,version)
);
ALTER TABLE private.financial_statement_packages ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.financial_statement_packages FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.financial_statement_packages FROM PUBLIC,anon,authenticated,service_role;
CREATE INDEX financial_statement_packages_approved_idx
 ON private.financial_statement_packages(report_number,period_end,period_start,version DESC) WHERE status='approved';

-- Amounts must be strings: a JSON number might already have been rounded by a browser.
CREATE FUNCTION private.statement_decimal(p_value jsonb) RETURNS numeric
 LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE s text:=p_value#>>'{}';
BEGIN
 IF jsonb_typeof(p_value) IS DISTINCT FROM 'string' OR s !~ '^-?[0-9]{1,22}(\.[0-9]{1,8})?$' THEN
  RAISE EXCEPTION 'statement_invalid_decimal' USING ERRCODE='23514';
 END IF;
 RETURN s::numeric;
END $$;

CREATE FUNCTION private.statement_array(p_value jsonb,p_min integer,p_max integer) RETURNS void
 LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
 IF jsonb_typeof(p_value) IS DISTINCT FROM 'array' OR jsonb_array_length(p_value) NOT BETWEEN p_min AND p_max THEN
  RAISE EXCEPTION 'statement_invalid_rows' USING ERRCODE='23514';
 END IF;
END $$;

CREATE FUNCTION private.statement_date(p_text text) RETURNS date
 LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
 IF p_text IS NULL OR p_text !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN
  RAISE EXCEPTION 'statement_invalid_date' USING ERRCODE='23514';
 END IF;
 RETURN p_text::date;
EXCEPTION WHEN datetime_field_overflow OR invalid_datetime_format THEN
 RAISE EXCEPTION 'statement_invalid_date' USING ERRCODE='23514';
END $$;

CREATE FUNCTION private.statement_currency(p_text text) RETURNS text
 LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
 IF p_text IS NULL OR p_text !~ '^[A-Z]{3}$' THEN
  RAISE EXCEPTION 'statement_invalid_currency' USING ERRCODE='23514';
 END IF;
 RETURN p_text;
END $$;

CREATE FUNCTION private.statement_text(p_text text,p_limit integer) RETURNS text
 LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
 IF p_text IS NULL OR char_length(btrim(p_text)) NOT BETWEEN 1 AND p_limit THEN
  RAISE EXCEPTION 'statement_invalid_text' USING ERRCODE='23514';
 END IF;
 RETURN btrim(p_text);
END $$;

-- Write only through private capability functions and public invoker wrappers.
CREATE FUNCTION private.statement_access(p_action text) RETURNS void
 LANGUAGE plpgsql STABLE SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('accounting','view')
    OR NOT public.has_permission('reports','view') OR NOT public.has_permission('reports','view_accounting')
    OR (p_action='read_setup' AND NOT (public.has_permission('policy_settings','manage') OR public.has_permission('policy_settings','approve') OR public.has_permission('policy_settings','view')))
    OR (p_action IN ('manage','approve') AND NOT public.has_permission('policy_settings',p_action)) THEN
   RAISE EXCEPTION 'statement_forbidden' USING ERRCODE='42501';
 END IF;
END $$;

CREATE FUNCTION private.statement_balance_rows(p jsonb,p_as_of date) RETURNS jsonb
 LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE opening_day date:=private.statement_date(p->>'opening_date');
 currency text:=private.statement_currency(p->>'ledger_currency');
 rs jsonb; opening_total numeric; mapped_total numeric; unmapped bigint; mapped_count bigint; invalid_count bigint;
BEGIN
 IF opening_day>p_as_of THEN RAISE EXCEPTION 'statement_invalid_opening_date' USING ERRCODE='23514'; END IF;
 IF p->>'opening_basis' IS NULL OR p->>'opening_basis'<>'external_closing_snapshot' THEN
  RAISE EXCEPTION 'statement_opening_basis_required' USING ERRCODE='23514';
 END IF;
 PERFORM private.statement_array(p->'mappings',1,5000);
 WITH source AS MATERIALIZED (
   SELECT private.statement_text(j->>'account_code',30) AS code,
     private.statement_text(j->>'section',24) AS section,
     private.statement_text(j->>'line',160) AS name,
     private.statement_decimal(j->'opening_balance') AS opening
   FROM jsonb_array_elements(p->'mappings') j
 ), mapped AS MATERIALIZED (
   SELECT s.*,a.id,a.account_type
   FROM source s LEFT JOIN public.chart_of_accounts a ON a.account_code=s.code AND a.is_postable
 ), movement AS MATERIALIZED (
   SELECT l.account_id,sum(l.debit-l.credit) AS movement
   FROM public.journal_entries e JOIN public.journal_entry_lines l ON l.journal_entry_id=e.id
   WHERE e.status IN ('posted','reversed') AND e.posted_at IS NOT NULL AND e.entry_date>opening_day AND e.entry_date<=p_as_of
   GROUP BY l.account_id
 ), balances AS (
   SELECT m.section,m.name,CASE WHEN m.section='assets' THEN 1 ELSE -1 END * sum(m.opening+COALESCE(x.movement,0)) AS balance
   FROM mapped m LEFT JOIN movement x ON x.account_id=m.id GROUP BY m.section,m.name
 )
 SELECT
   (SELECT sum(opening) FROM mapped),
   (SELECT sum(opening+COALESCE(x.movement,0)) FROM mapped m LEFT JOIN movement x ON x.account_id=m.id),
   (SELECT count(*) FROM movement x WHERE NOT EXISTS(SELECT FROM mapped m WHERE m.id=x.account_id)),
   (SELECT count(DISTINCT code) FROM mapped),
   (SELECT count(*) FROM mapped WHERE id IS NULL OR section IS DISTINCT FROM
     CASE account_type WHEN 'asset' THEN 'assets' WHEN 'liability' THEN 'liabilities' WHEN 'equity' THEN 'net_assets'
      WHEN 'revenue' THEN 'unclosed_result' WHEN 'expense' THEN 'unclosed_result' ELSE NULL END),
   (SELECT jsonb_agg(jsonb_build_object('section',section,'statement_line',name,'currency',currency,'amount',balance::text)
       ORDER BY array_position(ARRAY['assets','liabilities','net_assets','unclosed_result'],section),name)
    FROM (SELECT * FROM balances UNION ALL SELECT section,NULL,sum(balance) FROM balances GROUP BY section) b)
 INTO opening_total,mapped_total,unmapped,mapped_count,invalid_count,rs;
 IF invalid_count<>0 OR mapped_count<>jsonb_array_length(p->'mappings') THEN
   RAISE EXCEPTION 'statement_invalid_account_mapping' USING ERRCODE='23514';
 END IF;
 IF opening_total<>0 THEN RAISE EXCEPTION 'statement_opening_unbalanced' USING ERRCODE='23514'; END IF;
 IF unmapped<>0 THEN RAISE EXCEPTION 'statement_unmapped_posted_accounts' USING ERRCODE='23514'; END IF;
 IF NOT (p->'mappings' @> '[{"section":"assets"}]'::jsonb) THEN RAISE EXCEPTION 'statement_invalid_account_mapping' USING ERRCODE='23514'; END IF;
 IF mapped_total<>0 THEN RAISE EXCEPTION 'statement_ledger_unbalanced' USING ERRCODE='23514'; END IF;
 RETURN rs;
END $$;

CREATE FUNCTION private.statement_validate_period(n integer,p_from date,p_to date) RETURNS void
 LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
 IF n IS NULL OR n NOT IN (2,3,60,62,63) OR p_from IS NULL OR p_to IS NULL OR p_to-p_from NOT BETWEEN 0 AND 365
   OR (n IN (2,62,63) AND p_from<>p_to) THEN
  RAISE EXCEPTION 'statement_invalid_period' USING ERRCODE='22023';
 END IF;
END $$;
CREATE FUNCTION private.statement_cash_rows(p jsonb,p_from date,p_to date) RETURNS jsonb
 LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE currency text:=private.statement_currency(p->>'ledger_currency');
 opening numeric:=private.statement_decimal(p->'opening_cash');
 closing numeric:=private.statement_decimal(p->'closing_cash');
 rs jsonb; cash_net numeric; bad_accounts bigint; bad_classifications bigint;
 method text:=p->>'method'; operating_net numeric; result_net numeric; adjustments_net numeric; invalid_adjustments bigint;
BEGIN
 IF method IS NULL OR method NOT IN ('direct','indirect') THEN
  RAISE EXCEPTION 'statement_cash_method_required' USING ERRCODE='23514';
 END IF;
 PERFORM private.statement_array(p->'cash_accounts',1,5000);
 PERFORM private.statement_array(p->'movements',0,15000);
 IF method='indirect' THEN
  PERFORM private.statement_array(p->'operating_activities',1,500);
  PERFORM private.statement_array(p->'operating_adjustments',0,2000);
 END IF;
 WITH accounts AS MATERIALIZED (
  SELECT private.statement_text(x,30) code FROM jsonb_array_elements_text(p->'cash_accounts') x
 ), cash_accounts AS MATERIALIZED (
  SELECT s.code,a.id FROM accounts s LEFT JOIN public.chart_of_accounts a ON a.account_code=s.code AND a.is_postable AND a.account_type='asset'
 ), moves AS MATERIALIZED (
  SELECT e.entry_number::text,sum(l.debit-l.credit) AS amount,sum(l.debit) AS debit,sum(l.credit) AS credit
  FROM public.journal_entries e JOIN public.journal_entry_lines l ON l.journal_entry_id=e.id
  WHERE e.status IN ('posted','reversed') AND e.posted_at IS NOT NULL AND e.entry_date BETWEEN p_from AND p_to
    AND EXISTS (SELECT FROM cash_accounts a WHERE a.id=l.account_id)
  AND EXISTS (SELECT FROM public.journal_entry_lines x WHERE x.journal_entry_id=e.id
      AND NOT EXISTS(SELECT FROM cash_accounts a WHERE a.id=x.account_id))
  GROUP BY e.entry_number
 ), tagged AS MATERIALIZED (
  SELECT private.statement_text(j->>'journal_number',50) entry_number,
    private.statement_text(j->>'activity',100) activity,
    private.statement_text(j->>'evidence',300) evidence,
    private.statement_decimal(j->'amount') amount
  FROM jsonb_array_elements(p->'movements') j
 ), reconciliation AS (
  SELECT m.entry_number FROM moves m LEFT JOIN tagged t USING(entry_number)
  GROUP BY m.entry_number,m.debit,m.credit HAVING count(t.entry_number)=0
    OR COALESCE(sum(t.amount) FILTER(WHERE t.amount>0),0) IS DISTINCT FROM m.debit
    OR -COALESCE(sum(t.amount) FILTER(WHERE t.amount<0),0) IS DISTINCT FROM m.credit
  UNION ALL
  SELECT t.entry_number FROM tagged t WHERE NOT EXISTS(SELECT FROM moves m WHERE m.entry_number=t.entry_number)
  UNION ALL
  SELECT t.entry_number FROM tagged t GROUP BY t.entry_number,t.evidence HAVING count(*)>1 OR bool_or(t.amount=0)
 ), operating AS MATERIALIZED (
  SELECT private.statement_text(x,100) activity FROM jsonb_array_elements_text(CASE WHEN method='indirect' THEN p->'operating_activities' ELSE '[]'::jsonb END) x
 ), adjustments AS MATERIALIZED (
  SELECT private.statement_text(j->>'line',160) AS label,
    private.statement_text(j->>'evidence',300) AS evidence,
    private.statement_decimal(j->'amount') amount
  FROM jsonb_array_elements(CASE WHEN method='indirect' THEN p->'operating_adjustments' ELSE '[]'::jsonb END) j
 ), result_basis AS MATERIALIZED (
  SELECT COALESCE(sum(l.credit-l.debit),0) amount
  FROM public.journal_entries e JOIN public.journal_entry_lines l ON l.journal_entry_id=e.id
  JOIN public.chart_of_accounts a ON a.id=l.account_id AND a.account_type IN ('revenue','expense')
  WHERE method='indirect' AND e.status IN ('posted','reversed') AND e.posted_at IS NOT NULL AND e.entry_date BETWEEN p_from AND p_to
 ), results AS (
  SELECT 5 sort,t.activity statement_line,sum(t.amount) amount FROM tagged t
   WHERE method='direct' OR NOT EXISTS(SELECT FROM operating op WHERE op.activity=t.activity) GROUP BY t.activity
  UNION ALL SELECT 1,NULL,opening
  UNION ALL SELECT 7,NULL,closing-opening
  UNION ALL SELECT 8,NULL,closing
  UNION ALL SELECT 2,NULL,amount FROM result_basis WHERE method='indirect'
  UNION ALL SELECT 3,label,sum(amount) FROM adjustments GROUP BY label
  UNION ALL SELECT 4,NULL,COALESCE(sum(t.amount),0) FROM tagged t WHERE EXISTS(SELECT FROM operating op WHERE op.activity=t.activity) HAVING method='indirect'
 )
 SELECT
  (SELECT count(*)-count(DISTINCT id) FROM cash_accounts),
  (SELECT count(*) FROM reconciliation),
  (SELECT COALESCE(sum(amount),0) FROM moves),
  (SELECT COALESCE(sum(t.amount),0) FROM tagged t WHERE EXISTS(SELECT FROM operating op WHERE t.activity=op.activity)),
  (SELECT amount FROM result_basis),
  (SELECT COALESCE(sum(amount),0) FROM adjustments),
  (SELECT count(*)-count(DISTINCT evidence) FROM adjustments) + (SELECT count(*)-count(DISTINCT activity) FROM operating),
  (SELECT jsonb_agg(jsonb_build_object('section',CASE sort WHEN 1 THEN 'opening_cash' WHEN 2 THEN 'net_result' WHEN 3 THEN 'operating_adjustment'
     WHEN 4 THEN 'net_operating_cash' WHEN 5 THEN 'cash_activity' WHEN 7 THEN 'cash_change' ELSE 'closing_cash' END,
     'statement_line',statement_line,'currency',currency,'amount',amount::text) ORDER BY sort,statement_line) FROM results)
 INTO bad_accounts,bad_classifications,cash_net,operating_net,result_net,adjustments_net,invalid_adjustments,rs;
 IF bad_accounts<>0 THEN RAISE EXCEPTION 'statement_invalid_account_mapping' USING ERRCODE='23514'; END IF;
 IF bad_classifications<>0 THEN RAISE EXCEPTION 'statement_cash_classification_mismatch' USING ERRCODE='23514'; END IF;
 IF method='indirect' AND (invalid_adjustments<>0 OR result_net+adjustments_net<>operating_net) THEN
  RAISE EXCEPTION 'statement_cash_indirect_not_reconciled' USING ERRCODE='23514';
 END IF;
 IF closing-opening<>cash_net THEN RAISE EXCEPTION 'statement_cash_not_reconciled' USING ERRCODE='23514'; END IF;
 RETURN rs;
END $$;

CREATE FUNCTION private.statement_department_rows(p jsonb,p_from date,p_to date) RETURNS jsonb
 LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE currency text:=private.statement_currency(p->>'ledger_currency'); unit_type text:=private.statement_text(p->>'department_type',80); rs jsonb; bad bigint;
BEGIN
 PERFORM private.statement_array(p->'attribution',0,15000);
 WITH attribution AS MATERIALIZED (
  SELECT private.statement_text(j->>'journal_number',50) entry_number,
     private.statement_text(j->>'line_number',9) line_number,
     (private.statement_text(j->>'unit_version_id',36))::uuid unit_version_id,
     private.statement_decimal(j->'amount') amount
  FROM jsonb_array_elements(p->'attribution') j
 ), units AS MATERIALIZED (
  SELECT u.id,u.organizational_unit_id,u.unit_code,u.unit_name FROM public.organizational_unit_versions u
  JOIN public.organizational_unit_types t ON t.id=u.organizational_unit_type_id AND t.type_code=unit_type
  WHERE EXISTS(SELECT FROM attribution a WHERE a.unit_version_id=u.id)
 ), eligible AS MATERIALIZED (
  SELECT e.entry_number::text,l.line_number::text,a.account_type::text,sum(l.credit-l.debit) amount
  FROM public.journal_entries e JOIN public.journal_entry_lines l ON l.journal_entry_id=e.id
  JOIN public.chart_of_accounts a ON a.id=l.account_id AND a.account_type IN ('revenue','expense')
  WHERE e.status IN ('posted','reversed') AND e.posted_at IS NOT NULL AND e.entry_date BETWEEN p_from AND p_to
  GROUP BY e.entry_number,l.line_number,a.account_type
 ), discrepancies AS (
  SELECT e.entry_number FROM eligible e LEFT JOIN attribution a USING(entry_number,line_number)
    GROUP BY e.entry_number,e.line_number,e.amount
    HAVING count(a.entry_number)=0 OR sum(a.amount) IS DISTINCT FROM e.amount
  UNION ALL
  SELECT a.entry_number FROM attribution a LEFT JOIN eligible e USING(entry_number,line_number)
   WHERE e.entry_number IS NULL OR a.amount=0 OR sign(a.amount)<>sign(e.amount)
     OR NOT EXISTS(SELECT FROM units u WHERE u.id=a.unit_version_id)
  UNION ALL
  SELECT a.entry_number FROM attribution a GROUP BY a.entry_number,a.line_number,a.unit_version_id HAVING count(*)>1
  UNION ALL SELECT u.organizational_unit_id::text FROM units u GROUP BY u.organizational_unit_id HAVING count(*)>1
 ), figures AS (
  SELECT a.unit_version_id,COALESCE(sum(a.amount) FILTER (WHERE e.account_type='revenue'),0) revenue,
    -COALESCE(sum(a.amount) FILTER (WHERE e.account_type='expense'),0) expense
  FROM eligible e JOIN attribution a USING(entry_number,line_number) GROUP BY a.unit_version_id
 )
 SELECT (SELECT count(*) FROM discrepancies), (SELECT COALESCE(jsonb_agg(jsonb_build_object(
   'organization',u.unit_name,'unit_code',u.unit_code,'currency',currency,'revenue',f.revenue::text,
   'expense',f.expense::text,'net_result',(f.revenue-f.expense)::text) ORDER BY u.unit_name,u.id),'[]'::jsonb)
  FROM figures f JOIN units u ON u.id=f.unit_version_id)
 INTO bad,rs;
 IF bad<>0 THEN RAISE EXCEPTION 'statement_department_attribution_mismatch' USING ERRCODE='23514'; END IF;
 RETURN rs;
END $$;

-- Reconciled open-item snapshot, not inferred from an approved budget or an outstanding invoice alone.
CREATE FUNCTION private.statement_obligation_rows(p jsonb) RETURNS jsonb
 LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE rs jsonb; bad bigint;
BEGIN
 PERFORM private.statement_text(p->>'scope_reference',300);
 PERFORM private.statement_array(p->'obligations',0,15000);
 PERFORM private.statement_array(p->'control_totals',1,500);
 WITH items AS MATERIALIZED (
  SELECT upper(private.statement_text(j->>'obligation_id',100)) obligation_id,
    private.statement_text(j->>'category',100) category,
    private.statement_currency(j->>'currency') currency,
    private.statement_text(j->>'evidence',300) evidence,
    private.statement_decimal(j->'gross') gross,
    private.statement_decimal(j->'settled_or_released') settled
  FROM jsonb_array_elements(p->'obligations') j
 ), controls AS MATERIALIZED (
  SELECT private.statement_currency(j->>'currency') currency,private.statement_decimal(j->'outstanding') amount
  FROM jsonb_array_elements(p->'control_totals') j
 ), totals AS (
  SELECT i.currency,sum(i.gross-i.settled) amount FROM items i GROUP BY i.currency
 ), invalid AS (
  SELECT i.obligation_id FROM items i WHERE i.gross<=0 OR i.settled<0 OR i.settled>=i.gross
  UNION ALL
  SELECT i.obligation_id FROM items i GROUP BY i.obligation_id HAVING count(*)>1
  UNION ALL
  SELECT c.currency FROM controls c GROUP BY c.currency HAVING count(*)>1
  UNION ALL
  SELECT COALESCE(c.currency,t.currency) FROM controls c FULL JOIN totals t USING(currency)
   WHERE c.currency IS NULL OR c.amount<>COALESCE(t.amount,0)
 ), grouped AS (
  SELECT i.category,i.currency,count(*) AS records,sum(i.gross) AS gross,
   sum(i.settled) AS settled,sum(i.gross-i.settled) AS outstanding
  FROM items i GROUP BY i.category,i.currency
 )
 SELECT (SELECT count(*) FROM invalid),
   (SELECT COALESCE(jsonb_agg(jsonb_build_object('category',category,'currency',currency,'records',records,
     'gross_amount',gross::text,'settled_amount',settled::text,'outstanding_amount',outstanding::text) ORDER BY currency,category),'[]'::jsonb) FROM grouped)
 INTO bad,rs;
 IF bad<>0 THEN RAISE EXCEPTION 'statement_obligations_not_reconciled' USING ERRCODE='23514'; END IF;
 RETURN rs;
END $$;

CREATE FUNCTION private.statement_risk_rows(p jsonb) RETURNS jsonb
 LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE rs jsonb; bad bigint;
BEGIN
 PERFORM private.statement_text(p->>'assessment_reference',300);
 PERFORM private.statement_array(p->'indicators',1,500);
 WITH indicators AS MATERIALIZED (
  SELECT private.statement_text(j->>'code',60) code,
    private.statement_text(j->>'indicator',160) indicator,
    private.statement_text(j->>'unit',60) unit,
    private.statement_text(j->>'owner_reference',120) owner,
    private.statement_text(j->>'response',240) response,
    private.statement_text(j->>'evidence',300) evidence,
    private.statement_text(j->>'comparison',2) comparison,
    private.statement_decimal(j->'observed') observed,
    private.statement_decimal(j->'threshold') threshold
  FROM jsonb_array_elements(p->'indicators') j
 ), invalid AS (
  SELECT upper(code) FROM indicators GROUP BY upper(code) HAVING count(*)>1
  UNION ALL SELECT code FROM indicators WHERE comparison NOT IN ('gt','ge','lt','le','eq')
 )
 SELECT (SELECT count(*) FROM invalid),
  (SELECT jsonb_agg(jsonb_build_object('indicator',indicator,'indicator_code',code,'indicator_unit',unit,
    'observed',observed::text,'threshold',threshold::text,'comparison',comparison,'owner_reference',owner,'response',response,
    'threshold_breached',(CASE comparison WHEN 'gt' THEN observed>threshold WHEN 'ge' THEN observed>=threshold
      WHEN 'lt' THEN observed<threshold WHEN 'le' THEN observed<=threshold WHEN 'eq' THEN observed=threshold ELSE NULL END)::text)
   ORDER BY code) FROM indicators)
 INTO bad,rs;
 IF bad<>0 THEN RAISE EXCEPTION 'statement_invalid_indicator' USING ERRCODE='23514'; END IF;
 RETURN rs;
END $$;
CREATE FUNCTION private.statement_rows(n integer, p_from date,p_to date,p jsonb) RETURNS jsonb
 LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE rs jsonb;
BEGIN
 IF jsonb_typeof(p) IS DISTINCT FROM 'object' OR octet_length(p::text)>4000000 OR p->'certified_complete' IS DISTINCT FROM 'true'::jsonb THEN
  RAISE EXCEPTION 'statement_completeness_required' USING ERRCODE='23514';
 END IF;
 CASE n
  WHEN 2 THEN rs:=private.statement_balance_rows(p,p_to);
  WHEN 3 THEN rs:=private.statement_cash_rows(p,p_from,p_to);
  WHEN 60 THEN rs:=private.statement_department_rows(p,p_from,p_to);
  WHEN 62 THEN rs:=private.statement_obligation_rows(p);
  WHEN 63 THEN rs:=private.statement_risk_rows(p);
  ELSE RAISE EXCEPTION 'statement_invalid_period' USING ERRCODE='22023';
 END CASE;
 IF jsonb_array_length(rs)>2000 THEN RAISE EXCEPTION 'statement_output_limit' USING ERRCODE='23514'; END IF;
 RETURN rs;
EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN
 RAISE EXCEPTION 'statement_invalid_rows' USING ERRCODE='23514';
END $$;

CREATE FUNCTION private.statement_create(n integer,p_from date,p_to date,p_reference text,p_payload jsonb)
 RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE result uuid; v integer; ref text; preview jsonb;
BEGIN
 PERFORM private.statement_access('manage');
 PERFORM private.statement_validate_period(n,p_from,p_to);
 IF p_to>current_date THEN RAISE EXCEPTION 'statement_future_period' USING ERRCODE='23514'; END IF;
 ref:=private.statement_text(p_reference,300);
 preview:=private.statement_rows(n,p_from,p_to,p_payload);
 PERFORM pg_advisory_xact_lock(hashtextextended(concat('statement:',n,':',p_from,':',p_to),0));
 SELECT COALESCE(max(version),0)+1 INTO v FROM private.financial_statement_packages
  WHERE report_number=n AND period_start=p_from AND period_end=p_to;
 INSERT INTO private.financial_statement_packages(report_number,period_start,period_end,version,source_reference,payload,preview_rows,created_by)
  VALUES(n,p_from,p_to,v,ref,p_payload,preview,auth.uid()) RETURNING id INTO result;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES(auth.uid(),'create_draft','reports','financial_statement_packages',result,'Prepared a draft report input package.',
   jsonb_build_object('report_number',n,'from',p_from,'to',p_to,'version',v));
 RETURN result;
END $$;

CREATE FUNCTION private.statement_decide(p_id uuid,p_approve boolean,p_reference text)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE item private.financial_statement_packages%ROWTYPE; ref text; rs jsonb;
BEGIN
 PERFORM private.statement_access('approve');
 IF p_approve IS NULL THEN RAISE EXCEPTION 'statement_invalid_decision' USING ERRCODE='22023'; END IF;
 ref:=private.statement_text(p_reference,300);
 SELECT * INTO item FROM private.financial_statement_packages WHERE id=p_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'statement_missing_draft' USING ERRCODE='23514'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended(concat('statement:',item.report_number,':',item.period_start,':',item.period_end),0));
 SELECT * INTO item FROM private.financial_statement_packages WHERE id=p_id FOR UPDATE;
 IF item.status<>'draft' THEN RAISE EXCEPTION 'statement_missing_draft' USING ERRCODE='23514'; END IF;
 IF item.created_by=auth.uid() THEN RAISE EXCEPTION 'statement_independent_reviewer_required' USING ERRCODE='42501'; END IF;
 IF p_approve THEN
  IF EXISTS(SELECT FROM private.financial_statement_packages x WHERE x.report_number=item.report_number AND x.period_start=item.period_start
    AND x.period_end=item.period_end AND x.version>item.version AND x.status='approved') THEN
   RAISE EXCEPTION 'statement_stale_version' USING ERRCODE='23514';
  END IF;
  -- Recalculate against the posted records in the approval transaction, then freeze exact output.
  rs:=private.statement_rows(item.report_number,item.period_start,item.period_end,item.payload);
  IF rs IS DISTINCT FROM item.preview_rows THEN RAISE EXCEPTION 'statement_changed_since_draft' USING ERRCODE='23514'; END IF;
 END IF;
 UPDATE private.financial_statement_packages
  SET status=CASE WHEN p_approve THEN 'approved' ELSE 'rejected' END,decided_by=auth.uid(),decided_at=now(),decision_reference=ref,result_rows=rs
  WHERE id=p_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES(auth.uid(),CASE WHEN p_approve THEN 'approve_statement' ELSE 'reject_statement' END,'reports','financial_statement_packages',p_id,
   'Recorded independent review of a report input package.',
   jsonb_build_object('report_number',item.report_number,'from',item.period_start,'to',item.period_end,'version',item.version));
END $$;

CREATE FUNCTION private.statement_list(n integer,p_before timestamptz DEFAULT NULL,p_before_id uuid DEFAULT NULL)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path='' AS $$
BEGIN
 PERFORM private.statement_access('read_setup');
 IF n IS NULL OR n NOT IN (2,3,60,62,63) OR (p_before IS NULL)<>(p_before_id IS NULL) THEN
   RAISE EXCEPTION 'statement_invalid_period' USING ERRCODE='22023';
 END IF;
 RETURN COALESCE((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC,x.id DESC) FROM (
  SELECT s.id,s.period_start,s.period_end,s.version,s.source_reference,s.status,s.created_at,s.decided_at,s.decision_reference,
    s.created_by=auth.uid() AS own
  FROM private.financial_statement_packages s WHERE s.report_number=n
  AND (p_before IS NULL OR (s.created_at,s.id)<(p_before,p_before_id))
  ORDER BY s.created_at DESC,s.id DESC LIMIT 26
 ) x),'[]'::jsonb);
END $$;

CREATE FUNCTION private.statement_detail(p_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path='' AS $$
BEGIN
 PERFORM private.statement_access('read_setup');
 RETURN (SELECT jsonb_build_object('payload',p.payload,'result_rows',COALESCE(p.result_rows,p.preview_rows))
  FROM private.financial_statement_packages p WHERE p.id=p_id);
END $$;

CREATE FUNCTION private.statement_page(n integer,p_filters jsonb,p_limit integer,p_offset integer,p_format text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE start_day date; end_day date; selected_version integer; s private.financial_statement_packages%ROWTYPE; result jsonb;
BEGIN
 PERFORM private.statement_access('read');
 IF p_format IS NULL OR p_format NOT IN ('view','csv','xlsx','pdf') OR p_limit IS NULL OR p_offset IS NULL OR p_offset<0 OR p_offset>1000000
  OR p_limit NOT BETWEEN 1 AND (CASE WHEN p_format='view' THEN 100 ELSE 2000 END) THEN
  RAISE EXCEPTION 'statement_invalid_period' USING ERRCODE='22023';
 END IF;
 IF p_format<>'view' AND NOT public.has_permission('reports','export_accounting') THEN
  RAISE EXCEPTION 'statement_forbidden' USING ERRCODE='42501';
 END IF;
 start_day:=private.statement_date(p_filters->>'start_date'); end_day:=private.statement_date(p_filters->>'end_date');
 PERFORM private.statement_validate_period(n,start_day,end_day);
 IF p_filters ? 'statement_version' THEN
  IF COALESCE(p_filters->>'statement_version','') !~ '^[1-9][0-9]{0,8}$' THEN RAISE EXCEPTION 'statement_invalid_period' USING ERRCODE='22023'; END IF;
  selected_version:=(p_filters->>'statement_version')::integer;
 END IF;
 SELECT * INTO s FROM private.financial_statement_packages
  WHERE report_number=n AND period_start=start_day AND period_end=end_day AND status='approved'
   AND (selected_version IS NULL OR version=selected_version)
  ORDER BY version DESC LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'statement_approved_package_required' USING ERRCODE='23514'; END IF;
 SELECT COALESCE(jsonb_agg(j.value||jsonb_build_object('statement_version',s.version) ORDER BY j.ordinality),'[]'::jsonb) INTO result
  FROM (SELECT * FROM jsonb_array_elements(s.result_rows) WITH ORDINALITY ORDER BY ordinality LIMIT p_limit OFFSET p_offset) j;
 -- Audit direct RPCs and pin the actual version even for a request for the latest one.
 PERFORM public.record_financial_report_request('financial-'||lpad(n::text,2,'0')||'-approved-statement',p_format,
    jsonb_build_object('start_date',start_day,'end_date',end_day,'statement_version',s.version));
 RETURN jsonb_build_object('rows',result,'count',jsonb_array_length(s.result_rows),'totals','{}'::jsonb,'version',s.version);
END $$;

CREATE FUNCTION public.financial_statement_create(n integer,p_from date,p_to date,p_reference text,p_payload jsonb)
 RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT private.statement_create(n,p_from,p_to,p_reference,p_payload) $$;
CREATE FUNCTION public.financial_statement_decide(p_id uuid,p_approve boolean,p_reference text)
 RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT private.statement_decide(p_id,p_approve,p_reference) $$;
CREATE FUNCTION public.financial_statement_list(n integer,p_before timestamptz,p_before_id uuid)
 RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT private.statement_list(n,p_before,p_before_id) $$;
CREATE FUNCTION public.financial_statement_detail(p_id uuid)
 RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT private.statement_detail(p_id) $$;
CREATE FUNCTION public.get_approved_statement_page(n integer,p_filters jsonb,p_limit integer,p_offset integer,p_format text)
 RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT private.statement_page(n,p_filters,p_limit,p_offset,p_format) $$;

REVOKE ALL ON FUNCTION private.statement_decimal(jsonb),private.statement_array(jsonb,integer,integer),private.statement_date(text),
 private.statement_currency(text),private.statement_text(text,integer),private.statement_access(text),private.statement_validate_period(integer,date,date),
 private.statement_balance_rows(jsonb,date),private.statement_cash_rows(jsonb,date,date),private.statement_department_rows(jsonb,date,date),
 private.statement_obligation_rows(jsonb),private.statement_risk_rows(jsonb),private.statement_rows(integer,date,date,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.statement_create(integer,date,date,text,jsonb),private.statement_decide(uuid,boolean,text),
 private.statement_list(integer,timestamptz,uuid),private.statement_detail(uuid),private.statement_page(integer,jsonb,integer,integer,text),
 public.financial_statement_create(integer,date,date,text,jsonb),public.financial_statement_decide(uuid,boolean,text),
 public.financial_statement_list(integer,timestamptz,uuid),public.financial_statement_detail(uuid),public.get_approved_statement_page(integer,jsonb,integer,integer,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.statement_create(integer,date,date,text,jsonb),private.statement_decide(uuid,boolean,text),
 private.statement_list(integer,timestamptz,uuid),private.statement_detail(uuid),private.statement_page(integer,jsonb,integer,integer,text),
 public.financial_statement_create(integer,date,date,text,jsonb),public.financial_statement_decide(uuid,boolean,text),
 public.financial_statement_list(integer,timestamptz,uuid),public.financial_statement_detail(uuid),public.get_approved_statement_page(integer,jsonb,integer,integer,text)
 TO authenticated;

-- Bounded reference search for staff building imports; no balances or unrelated records.
CREATE FUNCTION private.statement_reference_options(p_kind text,p_query text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path='' AS $$
DECLARE result jsonb; q text:=lower(btrim(COALESCE(p_query,'')));
BEGIN
 PERFORM private.statement_access('read_setup');
 IF char_length(q)>100 OR p_kind IS NULL OR p_kind NOT IN ('account','unit') THEN
   RAISE EXCEPTION 'statement_invalid_rows' USING ERRCODE='22023';
 END IF;
 IF p_kind='account' THEN
  SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.code),'[]'::jsonb) INTO result FROM (
   SELECT a.account_code AS code,a.account_name AS name,a.account_type AS type FROM public.chart_of_accounts a WHERE a.is_postable
   AND (strpos(lower(a.account_code),q)>0 OR strpos(lower(a.account_name),q)>0 OR strpos(lower(a.account_name_ku),q)>0 OR strpos(lower(a.account_name_ar),q)>0)
   ORDER BY a.account_code LIMIT 50
  ) x;
 ELSE
  SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.name,x.created DESC,x.version_id),'[]'::jsonb) INTO result FROM (
   SELECT v.id::text AS version_id,v.unit_code AS code,v.unit_name AS name,t.type_code AS type,v.recorded_at AS created
   FROM public.organizational_unit_versions v JOIN public.organizational_unit_types t ON t.id=v.organizational_unit_type_id
   WHERE strpos(lower(v.unit_name),q)>0 OR strpos(lower(v.unit_code),q)>0 OR strpos(lower(t.type_code),q)>0 OR strpos(v.id::text,q)>0
   ORDER BY v.unit_name,v.recorded_at DESC,v.id LIMIT 50
  ) x;
 END IF;
 RETURN result;
END $$;
CREATE FUNCTION public.financial_statement_reference_options(p_kind text,p_query text)
 RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT private.statement_reference_options(p_kind,p_query) $$;
REVOKE ALL ON FUNCTION private.statement_reference_options(text,text),public.financial_statement_reference_options(text,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.statement_reference_options(text,text),public.financial_statement_reference_options(text,text) TO authenticated;
