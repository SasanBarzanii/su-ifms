CREATE OR REPLACE FUNCTION public.attendance_calendar_group_picker(p_kind text,p_search text,p_offset integer,p_limit integer,p_on date,p_end date,p_selected uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE result jsonb; term text:=btrim(COALESCE(p_search,''));
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') OR (p_kind IN('group','department') AND NOT public.has_permission('hr','view')) THEN
  RAISE EXCEPTION 'Attendance selection permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_kind NOT IN('calendar','group','department') OR length(term)>200 OR p_offset IS NULL OR p_offset<0 OR p_offset>1000000
  OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR (p_on IS NOT NULL AND p_end IS NOT NULL AND p_on>p_end) THEN
  RAISE EXCEPTION 'Invalid picker bounds.' USING ERRCODE='22023';
 END IF;
 WITH eligible AS (
  SELECT c.id,c.calendar_code AS schedule_code,c.version,c.name,c.name_ku,c.name_ar,c.effective_from,c.effective_to
  FROM public.attendance_holiday_calendars c JOIN public.attendance_holiday_calendar_decisions d ON d.calendar_id=c.id AND d.decision='approved'
  WHERE p_kind='calendar' AND (p_on IS NULL OR c.effective_from<=p_on)
   AND (COALESCE(p_end,p_on) IS NULL OR c.effective_to IS NULL OR c.effective_to>=COALESCE(p_end,p_on))
  UNION ALL
  SELECT g.id,g.group_code,NULL::integer,g.name,g.name_ku,g.name_ar,NULL::date,NULL::date
  FROM public.attendance_schedule_groups g WHERE p_kind='group' AND g.is_active
  UNION ALL
  SELECT u.id,u.unit_code,NULL::integer,u.name,u.name_ku,u.name_ar,u.effective_from,u.effective_to
  FROM public.hr_organisational_units u WHERE p_kind='department' AND u.is_active
   AND (p_on IS NULL OR u.effective_from<=p_on)
   AND (COALESCE(p_end,p_on) IS NULL OR u.effective_to IS NULL OR u.effective_to>=COALESCE(p_end,p_on))
 ), page AS (
  SELECT * FROM eligible e WHERE term='' OR strpos(lower(concat_ws(' ',e.schedule_code,e.name,e.name_ku,e.name_ar,e.id::text)),lower(term))>0
   ORDER BY e.schedule_code,e.version DESC,e.id OFFSET p_offset LIMIT p_limit+1
 ), rendered AS(SELECT * FROM page ORDER BY schedule_code,version DESC,id LIMIT p_limit)
 SELECT jsonb_build_object('rows',COALESCE((SELECT jsonb_agg(to_jsonb(r) ORDER BY r.schedule_code,r.version DESC,r.id) FROM rendered r),'[]'::jsonb),
    'has_more',(SELECT count(*)>p_limit FROM page),'selected',(SELECT to_jsonb(x) FROM eligible x WHERE x.id=p_selected)) INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.attendance_calendar_group_picker(text,text,integer,integer,date,date,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calendar_group_picker(text,text,integer,integer,date,date,uuid) TO authenticated;
