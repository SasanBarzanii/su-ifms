-- Only the main employee register uses this paginated read. Keep existing picker contracts intact.
CREATE INDEX hr_employee_register_order_idx ON public.hr_employees(created_at DESC,id DESC);

CREATE FUNCTION public.hr_page_employees(p_search text,p_offset integer,p_limit integer) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=''
AS $$
DECLARE result jsonb; needle text:=lower(btrim(coalesce(p_search,'')));
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'You do not have permission to view HR records.' USING ERRCODE='42501';
 END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_offset IS NULL OR p_offset<0 OR char_length(needle)>200 THEN
  RAISE EXCEPTION 'Invalid employee register pagination.' USING ERRCODE='22023';
 END IF;
 WITH visible AS MATERIALIZED (
  SELECT e.id,e.employee_number,e.full_name,e.full_name_ku,e.full_name_ar,e.work_email,e.work_phone,
   e.job_title,e.employment_type,e.employment_status,e.appointment_date,e.separation_date,e.archived_at,e.created_at,e.updated_at
  FROM public.hr_employees e
 ), matched AS MATERIALIZED (
  SELECT e.* FROM visible e
  WHERE needle='' OR strpos(lower(e.employee_number),needle)>0 OR strpos(lower(e.full_name),needle)>0
   OR strpos(lower(e.full_name_ku),needle)>0 OR strpos(lower(e.full_name_ar),needle)>0 OR strpos(lower(e.job_title),needle)>0
 ), page AS (
  SELECT e.* FROM matched e ORDER BY e.created_at DESC,e.id DESC OFFSET p_offset LIMIT p_limit
 )
 SELECT jsonb_build_object(
  'employees',coalesce((SELECT jsonb_agg(to_jsonb(p) ORDER BY p.created_at DESC,p.id DESC) FROM page p),'[]'::jsonb),
  'total',(SELECT count(e.id) FROM matched e),
  'stats',(SELECT jsonb_build_object('total',count(e.id),'active',count(e.id) FILTER(WHERE e.archived_at IS NULL),
    'archived',count(e.id) FILTER(WHERE e.archived_at IS NOT NULL)) FROM visible e)
 ) INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.hr_page_employees(text,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_page_employees(text,integer,integer) TO authenticated;
