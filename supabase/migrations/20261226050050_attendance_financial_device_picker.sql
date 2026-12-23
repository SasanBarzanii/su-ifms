CREATE FUNCTION public.attendance_financial_device_picker(p_kind text,p_search text,p_offset integer,p_limit integer,p_selected uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE result jsonb; term text:=btrim(COALESCE(p_search,''));
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view')
 OR (p_kind='device' AND NOT(public.has_permission('attendance','manage_device_mappings') OR public.has_permission('attendance','import_device_events'))) THEN
 RAISE EXCEPTION 'Attendance selection permissions are required.' USING ERRCODE='42501'; END IF;
 IF p_kind NOT IN('classification','device') OR length(term)>200 OR p_offset NOT BETWEEN 0 AND 1000000 OR p_limit NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Invalid picker bounds.' USING ERRCODE='22023'; END IF;
 WITH eligible AS (
 SELECT v.id,v.classification_type||' · '||v.classification_code AS schedule_code,v.label AS name,v.label_ku AS name_ku,v.label_ar AS name_ar,NULL::text AS adapter_key
 FROM public.attendance_financial_classification_values v JOIN public.attendance_financial_classification_value_decisions d ON d.classification_value_id=v.id AND d.decision='approved' WHERE p_kind='classification'
 UNION ALL
 SELECT v.id,v.device_code,v.display_name,NULL::text,NULL::text,v.adapter_key
 FROM public.attendance_biometric_devices v JOIN public.attendance_biometric_device_decisions d ON d.device_id=v.id AND d.decision='approved' WHERE p_kind='device'
 ), page AS (SELECT * FROM eligible e WHERE term='' OR strpos(lower(concat_ws(' ',e.schedule_code,e.name,e.name_ku,e.name_ar,e.id::text)),lower(term))>0 ORDER BY schedule_code,id OFFSET p_offset LIMIT p_limit+1),
 shown AS (SELECT * FROM page ORDER BY schedule_code,id LIMIT p_limit)
 SELECT jsonb_build_object('rows',COALESCE((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.schedule_code,x.id) FROM shown x),'[]'::jsonb),'has_more',(SELECT count(*)>p_limit FROM page),'selected',(SELECT to_jsonb(x) FROM eligible x WHERE x.id=p_selected)) INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.attendance_financial_device_picker(text,text,integer,integer,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_financial_device_picker(text,text,integer,integer,uuid) TO authenticated;

CREATE FUNCTION public.attendance_device_latest_sync(p_device_ids uuid[])
RETURNS TABLE(id uuid,device_id uuid,status text,started_at timestamptz,finished_at timestamptz)
LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT DISTINCT ON(r.device_id) r.id,r.device_id,r.status,r.started_at,r.finished_at
 FROM public.attendance_biometric_sync_runs r
 WHERE r.device_id=ANY(p_device_ids) AND cardinality(p_device_ids)<=50
 ORDER BY r.device_id,r.created_at DESC,r.id DESC
$$;
REVOKE ALL ON FUNCTION public.attendance_device_latest_sync(uuid[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_device_latest_sync(uuid[]) TO authenticated;
