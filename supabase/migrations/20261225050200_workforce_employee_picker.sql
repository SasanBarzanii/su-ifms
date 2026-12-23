-- Narrow, searchable roster for workforce forms. Never fetch unrestricted HR histories or sensitive metadata for a picker.
CREATE FUNCTION public.workforce_employee_picker(p_search text,p_offset integer,p_limit integer,p_on_date date,
 p_exclude_separated boolean,p_include_archived boolean,p_selected uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE out_ jsonb; needle text:=lower(btrim(COALESCE(p_search,'')));
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'HR employee directory access is not authorized.' USING ERRCODE='42501';
 END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 1000000
   OR char_length(needle)>200 THEN RAISE EXCEPTION 'Invalid employee selector pagination.' USING ERRCODE='22023'; END IF;
 WITH page AS MATERIALIZED (
  SELECT e.id,e.employee_number,e.full_name,e.full_name_ku,e.full_name_ar
  FROM public.hr_employees e
  WHERE (COALESCE(p_include_archived,false) OR e.archived_at IS NULL)
   AND (NOT COALESCE(p_exclude_separated,false) OR e.separation_date IS NULL)
   AND (p_on_date IS NULL OR (e.appointment_date<=p_on_date AND (e.separation_date IS NULL OR e.separation_date>=p_on_date)))
   AND (needle='' OR strpos(lower(e.employee_number),needle)>0 OR strpos(lower(e.full_name),needle)>0
     OR strpos(lower(e.full_name_ku),needle)>0 OR strpos(lower(e.full_name_ar),needle)>0)
  ORDER BY e.employee_number,e.id OFFSET p_offset LIMIT p_limit+1
 ), visible_page AS (
  SELECT p.* FROM page p ORDER BY p.employee_number,p.id LIMIT p_limit
 ), selected AS (
  SELECT e.id,e.employee_number,e.full_name,e.full_name_ku,e.full_name_ar
  FROM public.hr_employees e WHERE e.id=p_selected
 )
 SELECT jsonb_build_object('employees',COALESCE((SELECT jsonb_agg(to_jsonb(p) ORDER BY p.employee_number,p.id)
  FROM visible_page p),'[]'::jsonb),'has_more',(SELECT count(*)>p_limit FROM page),
  'selected',(SELECT to_jsonb(s) FROM selected s)) INTO out_;
 RETURN out_;
END $$;
REVOKE ALL ON FUNCTION public.workforce_employee_picker(text,integer,integer,date,boolean,boolean,uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.workforce_employee_picker(text,integer,integer,date,boolean,boolean,uuid) TO authenticated;

CREATE INDEX attendance_register_page_order_idx ON public.attendance_daily_records(attendance_date DESC,created_at DESC,id DESC);
CREATE INDEX attendance_calculation_history_page_idx ON public.attendance_calculation_runs(created_at DESC,id DESC);
CREATE INDEX attendance_biometric_event_page_idx ON public.attendance_biometric_events(occurred_at DESC,id DESC);
CREATE FUNCTION public.attendance_daily_register_page(p_offset integer,p_limit integer,p_employee uuid,p_on date) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') THEN
  RAISE EXCEPTION 'Attendance register access is not authorized.' USING ERRCODE='42501';
 END IF;
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 1000000 THEN
  RAISE EXCEPTION 'Invalid Attendance register page.' USING ERRCODE='22023';
 END IF;
 WITH items AS MATERIALIZED (
  SELECT r.* FROM public.attendance_daily_records r
  WHERE (p_employee IS NULL OR r.employee_id=p_employee) AND (p_on IS NULL OR r.attendance_date=p_on)
  ORDER BY r.attendance_date DESC,r.created_at DESC,r.id DESC OFFSET p_offset LIMIT p_limit+1
 ), page AS (
  SELECT x.* FROM items x ORDER BY x.attendance_date DESC,x.created_at DESC,x.id DESC LIMIT p_limit
 ), rendered AS (
  SELECT r.attendance_date,r.created_at,r.id,to_jsonb(r)||jsonb_build_object(
    'decision',to_jsonb(d),'status',COALESCE(d.decision,CASE WHEN r.approval_required THEN 'pending' ELSE 'approved' END),
    'effective',to_jsonb(e),
    'employee',CASE WHEN person.id IS NOT NULL THEN jsonb_build_object('employee_number',person.employee_number,
      'full_name',person.full_name,'full_name_ku',person.full_name_ku,'full_name_ar',person.full_name_ar) END,
    'corrections',COALESCE(c.history,'[]'::jsonb)) AS item
  FROM page r
  LEFT JOIN public.attendance_daily_record_decisions d ON d.record_id=r.id
  LEFT JOIN public.attendance_effective_daily_records e ON e.id=r.id
  LEFT JOIN public.hr_employees person ON person.id=r.employee_id
  LEFT JOIN LATERAL (
   SELECT jsonb_agg(to_jsonb(q)||jsonb_build_object('decision',to_jsonb(k)) ORDER BY q.created_at DESC,q.id DESC) history
   FROM public.attendance_daily_record_correction_requests q
   LEFT JOIN public.attendance_daily_record_correction_decisions k ON k.correction_request_id=q.id
   WHERE q.record_id=r.id
  ) c ON true
 )
 SELECT jsonb_build_object('records',COALESCE((SELECT jsonb_agg(item ORDER BY attendance_date DESC,created_at DESC,id DESC)
   FROM rendered),'[]'::jsonb),'has_more',(SELECT count(*)>p_limit FROM items)) INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.attendance_daily_register_page(integer,integer,uuid,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_daily_register_page(integer,integer,uuid,date) TO authenticated;
