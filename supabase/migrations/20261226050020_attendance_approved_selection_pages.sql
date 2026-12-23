-- Actionable selections must be scoped directly to approved rows (not to a
-- capped management list and an unrelated decision page).
CREATE FUNCTION public.attendance_approved_schedule_picker(
 p_search text,p_offset integer,p_limit integer,p_on date,p_end date,p_selected uuid
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE result jsonb; term text:=btrim(COALESCE(p_search,''));
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF length(term)>200 OR p_offset IS NULL OR p_offset<0 OR p_offset>1000000 OR
   p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR (p_on IS NOT NULL AND p_end IS NOT NULL AND p_on>p_end) THEN
  RAISE EXCEPTION 'Invalid picker bounds.' USING ERRCODE='22023';
 END IF;
 WITH eligible AS (
  SELECT w.id,w.schedule_code,w.version,w.name,w.name_ku,w.name_ar,w.effective_from,w.effective_to
  FROM public.attendance_work_schedules w
  JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=w.id AND d.decision='approved'
  WHERE (p_on IS NULL OR w.effective_from<=p_on)
   AND (COALESCE(p_end,p_on) IS NULL OR w.effective_to IS NULL OR w.effective_to>=COALESCE(p_end,p_on))
 ), page AS (
  SELECT * FROM eligible e
  WHERE term='' OR strpos(lower(concat_ws(' ',e.schedule_code,e.name,e.name_ku,e.name_ar,e.id::text)),lower(term))>0
  ORDER BY e.schedule_code,e.version DESC,e.id OFFSET p_offset LIMIT p_limit+1
 ), rendered AS (SELECT * FROM page ORDER BY schedule_code,version DESC,id LIMIT p_limit)
 SELECT jsonb_build_object('rows',COALESCE((SELECT jsonb_agg(to_jsonb(r) ORDER BY r.schedule_code,r.version DESC,r.id) FROM rendered r),'[]'::jsonb),
   'has_more',(SELECT count(*)>p_limit FROM page),'selected',(SELECT to_jsonb(x) FROM eligible x WHERE x.id=p_selected))
 INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.attendance_approved_schedule_picker(text,integer,integer,date,date,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_approved_schedule_picker(text,integer,integer,date,date,uuid) TO authenticated;

CREATE FUNCTION public.attendance_approved_calculation_picker(
 p_search text,p_offset integer,p_limit integer,p_on date,p_selected uuid
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE result jsonb; term text:=btrim(COALESCE(p_search,''));
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view')
  OR NOT (public.has_permission('attendance','calculate_financial_impacts') OR public.has_permission('attendance','manage_financial_events')) THEN
  RAISE EXCEPTION 'Attendance financial calculation or event management and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF length(term)>200 OR p_offset IS NULL OR p_offset<0 OR p_offset>1000000 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 THEN
  RAISE EXCEPTION 'Invalid picker bounds.' USING ERRCODE='22023';
 END IF;
 WITH eligible AS (
  SELECT r.id,r.employee_id,r.attendance_date,r.classification,e.employee_number,e.full_name,e.full_name_ku,e.full_name_ar
  FROM public.attendance_calculation_runs r
  JOIN public.attendance_calculation_decisions d ON d.calculation_run_id=r.id AND d.decision='approved'
  JOIN public.hr_employees e ON e.id=r.employee_id
  WHERE (p_on IS NULL OR r.attendance_date=p_on)
 ), page AS (
  SELECT * FROM eligible e
  WHERE term='' OR strpos(lower(concat_ws(' ',e.employee_number,e.full_name,e.full_name_ku,e.full_name_ar,e.id::text)),lower(term))>0
  ORDER BY e.attendance_date DESC,e.id OFFSET p_offset LIMIT p_limit+1
 ), rendered AS (SELECT * FROM page ORDER BY attendance_date DESC,id LIMIT p_limit)
 SELECT jsonb_build_object('rows',COALESCE((SELECT jsonb_agg(to_jsonb(r) ORDER BY r.attendance_date DESC,r.id) FROM rendered r),'[]'::jsonb),
   'has_more',(SELECT count(*)>p_limit FROM page),'selected',(SELECT to_jsonb(x) FROM eligible x WHERE x.id=p_selected))
 INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.attendance_approved_calculation_picker(text,integer,integer,date,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_approved_calculation_picker(text,integer,integer,date,uuid) TO authenticated;
