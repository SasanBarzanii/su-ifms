-- The actionable journal register previously stopped at the newest 100 records.
-- One invoker-rights snapshot provides a bounded page and exact totals for the
-- whole matching register, not merely its visible page. No posting rules change.
CREATE INDEX IF NOT EXISTS journal_register_page_idx
 ON public.journal_entries(entry_date DESC,created_at DESC,id DESC);
CREATE INDEX IF NOT EXISTS journal_register_status_page_idx
 ON public.journal_entries(status,entry_date DESC,created_at DESC,id DESC);

CREATE FUNCTION public.get_journal_register_page(
 p_search text,p_status text,p_limit integer,p_offset integer
) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=''
AS $$
DECLARE needle text:=lower(btrim(coalesce(p_search,'')));
        result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('accounting','view') THEN
  RAISE EXCEPTION 'Journal register access denied.' USING ERRCODE='42501';
 END IF;
 IF char_length(needle)>200
    OR (p_status IS NOT NULL AND p_status NOT IN('draft','submitted','posted','reversed'))
    OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100
    OR p_offset IS NULL OR p_offset<0 THEN
  RAISE EXCEPTION 'Invalid journal register filter or pagination.' USING ERRCODE='22023';
 END IF;
 WITH matched AS MATERIALIZED (
  SELECT j.id,j.entry_number,j.entry_date,j.description,j.reference_number,j.status,
       j.created_at,j.posted_at,j.accounting_period_id
  FROM public.journal_entries j
  WHERE (p_status IS NULL OR j.status=p_status)
   AND (needle='' OR strpos(lower(j.entry_number),needle)>0
     OR strpos(lower(j.description),needle)>0
     OR strpos(lower(coalesce(j.reference_number,'')),needle)>0
     OR strpos(j.id::text,needle)>0)
 ), totals AS (
  SELECT coalesce(sum(l.debit),0)::numeric(40,2)::text AS debit,
         coalesce(sum(l.credit),0)::numeric(40,2)::text AS credit
  FROM matched m JOIN public.journal_entry_lines l ON l.journal_entry_id=m.id
 ), page AS (
  SELECT * FROM matched ORDER BY entry_date DESC,created_at DESC,id DESC OFFSET p_offset LIMIT p_limit
 ), records AS (
  SELECT p.entry_date,p.created_at,p.id,to_jsonb(p)||
    jsonb_build_object('journal_entry_lines',coalesce((
     SELECT jsonb_agg(jsonb_build_object('id',l.id,'line_number',l.line_number,'description',l.description,
        'debit',l.debit::text,'credit',l.credit::text,'chart_of_accounts',
        CASE WHEN c.id IS NULL THEN NULL ELSE jsonb_build_object('account_code',c.account_code,
          'account_name',c.account_name,'account_name_ku',c.account_name_ku,'account_name_ar',c.account_name_ar) END)
        ORDER BY l.line_number,l.id)
     FROM public.journal_entry_lines l LEFT JOIN public.chart_of_accounts c ON c.id=l.account_id
     WHERE l.journal_entry_id=p.id),'[]'::jsonb)) AS entry
  FROM page p
 )
 SELECT jsonb_build_object('total',(SELECT count(*) FROM matched),
    'debit_total',t.debit,'credit_total',t.credit,
    'entries',coalesce((SELECT jsonb_agg(r.entry ORDER BY r.entry_date DESC,r.created_at DESC,r.id DESC)
        FROM records r),'[]'::jsonb))
 INTO result FROM totals t;
 RETURN result;
END $$;
ALTER FUNCTION public.get_journal_register_page(text,text,integer,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_journal_register_page(text,text,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_journal_register_page(text,text,integer,integer) TO authenticated;
