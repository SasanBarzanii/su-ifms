-- Statements may select operational or accounting dates explicitly; confirmation never silently
-- substitutes for the payment/return date. Amounts remain signed, exact and currency-separated.
CREATE FUNCTION private.supplier_settlement_report_rows(p_number integer,p_from date,p_to date,p_basis text)
RETURNS TABLE(sort_key text,data jsonb)
LANGUAGE sql STABLE SET search_path='' AS $$
 WITH activity AS (
   SELECT p.id,'expense_payment'::text AS source_kind,'settlement'::text AS event,
     p.payment_date AS transaction_date,(d.decided_at AT TIME ZONE 'UTC')::date AS confirmation_date,
     e.supplier_invoice_number AS invoice,e.purchase_order_id,s.supplier_name,p.payment_reference AS reference,
     p.currency_code::text AS currency,p.amount AS amount
   FROM public.expense_payment_decisions d JOIN public.expense_payments p ON p.id=d.payment_id
   JOIN public.expense_records e ON e.id=p.expense_record_id JOIN public.suppliers s ON s.id=e.supplier_id
   WHERE d.decision='confirmed' AND e.expense_type='supplier_invoice' AND (p_number=26 OR e.purchase_order_id IS NOT NULL)
   UNION ALL
   SELECT c.id,'expense_payment_return','confirmed_return',st.effective_on,(st.recorded_at AT TIME ZONE 'UTC')::date,
     e.supplier_invoice_number,e.purchase_order_id,s.supplier_name,st.reference,p.currency_code::text,-c.amount
   FROM private.expense_payment_corrections c JOIN private.expense_correction_steps st ON st.correction_id=c.id
   JOIN public.expense_payments p ON p.id=c.payment_id JOIN public.expense_records e ON e.id=c.expense_id
   JOIN public.suppliers s ON s.id=e.supplier_id
   WHERE st.stage='settlement' AND st.action='confirm' AND e.expense_type='supplier_invoice'
     AND (p_number=26 OR e.purchase_order_id IS NOT NULL)
 ), evidence AS (
   SELECT a.*,po.po_number, j.entry_date AS journal_date,j.status AS journal_status,
     link.journal_currency,CASE WHEN a.amount<0 THEN -link.journal_amount ELSE link.journal_amount END AS journal_amount,
     CASE p_basis WHEN 'confirmation' THEN a.confirmation_date WHEN 'transaction' THEN a.transaction_date
       ELSE COALESCE(j.entry_date,a.transaction_date) END AS basis_date
   FROM activity a LEFT JOIN public.purchase_orders po ON po.id=a.purchase_order_id
   LEFT JOIN private.financial_journal_links link ON link.kind=a.source_kind AND link.event_id=a.id
   LEFT JOIN public.journal_entries j ON j.id=link.journal_id
 )
 SELECT concat(x.basis_date,x.source_kind,x.id),jsonb_build_object(
   'date',x.basis_date,'date_basis',p_basis,'transaction_date',x.transaction_date,'confirmation_date',x.confirmation_date,
   'journal_date',x.journal_date,'journal_status',COALESCE(x.journal_status,'not_generated'),
   'invoice',x.invoice,'po_number',x.po_number,'supplier_name',x.supplier_name,'reference',x.reference,'event',x.event,
   'currency',x.currency,'amount',x.amount::text,'journal_currency',x.journal_currency,'journal_amount',x.journal_amount::text)
 FROM evidence x WHERE x.basis_date BETWEEN p_from AND p_to
$$;
REVOKE ALL ON FUNCTION private.supplier_settlement_report_rows(integer,date,date,text)
 FROM PUBLIC,anon,authenticated,service_role;

DO $replace$
DECLARE signature regprocedure:='private.operational_report_rows(integer,date,date,integer,uuid)'::regprocedure;
 d text:=pg_get_functiondef(signature);
 a int:=strpos(d,' ELSIF p_number IN (26,28) THEN');
 b int:=strpos(d,' ELSIF p_number=29 THEN');
BEGIN
 IF a=0 OR b<=a THEN RAISE EXCEPTION 'Expected prior supplier activity dispatch was not found'; END IF;
 EXECUTE substr(d,1,a-1)||$fragment$ ELSIF p_number IN (26,28) THEN
  RETURN QUERY SELECT * FROM private.supplier_settlement_report_rows(p_number,p_from,p_to,'accounting');
$fragment$||substr(d,b);
END;
$replace$;

CREATE OR REPLACE FUNCTION public.get_operational_report_page(p_number integer,p_filters jsonb,p_limit integer,p_offset integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE begin_date date; end_date date; budget_year integer; org uuid; payload jsonb; basis text;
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
 IF p_number IN (26,28) THEN
  basis:=COALESCE(p_filters->>'date_basis','accounting');
  IF basis NOT IN ('accounting','transaction','confirmation') THEN
    RAISE EXCEPTION 'Choose a supported settlement date basis' USING ERRCODE='22023';
  END IF;
  WITH rows AS MATERIALIZED (SELECT * FROM private.supplier_settlement_report_rows(p_number,begin_date,end_date,basis)),
  page AS (SELECT * FROM rows ORDER BY sort_key DESC LIMIT p_limit OFFSET p_offset),
  source_totals AS (SELECT data->>'currency' AS currency,sum((data->>'amount')::numeric)::text AS total FROM rows GROUP BY 1),
  posted_totals AS (
   SELECT data->>'journal_currency' AS currency,sum((data->>'journal_amount')::numeric)::text AS total FROM rows
   WHERE data->>'journal_status'='posted' GROUP BY 1
  )
  SELECT jsonb_build_object('count',(SELECT count(*) FROM rows),'rows',COALESCE((SELECT jsonb_agg(data ORDER BY sort_key DESC) FROM page),'[]'::jsonb),
    'totals',jsonb_build_object('source_by_currency',COALESCE((SELECT jsonb_object_agg(currency,total) FROM source_totals),'{}'::jsonb),
      'posted_by_currency',COALESCE((SELECT jsonb_object_agg(currency,total) FROM posted_totals),'{}'::jsonb)))
  INTO payload;
  RETURN payload;
 ELSIF p_filters ? 'date_basis' THEN
  RAISE EXCEPTION 'Settlement date basis is not applicable for this report' USING ERRCODE='22023';
 END IF;
 WITH rows AS MATERIALIZED (SELECT * FROM private.operational_report_rows(p_number,begin_date,end_date,budget_year,org)),
 page AS (SELECT * FROM rows ORDER BY sort_key DESC LIMIT p_limit OFFSET p_offset)
 SELECT jsonb_build_object('count',(SELECT count(*) FROM rows),
   'rows',COALESCE((SELECT jsonb_agg(data ORDER BY sort_key DESC) FROM page),'[]'::jsonb),'totals','{}'::jsonb)
 INTO payload;
 RETURN payload;
END $$;
