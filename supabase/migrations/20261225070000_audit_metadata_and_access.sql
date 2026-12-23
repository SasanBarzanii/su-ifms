-- Unrestricted audit permission reads event metadata, not confidential stored snapshots or IPs.
-- Retain full immutable rows and restricted per-record history for asset/account auditors.
INSERT INTO public.permissions(module,action,description)
VALUES ('audit','view','Read audit event metadata.')
ON CONFLICT (module,action) DO NOTHING;
REVOKE SELECT ON public.audit_logs FROM PUBLIC,anon,authenticated;
GRANT SELECT (id,user_id,action,module,table_name,record_id,description,created_at) ON public.audit_logs TO authenticated;

CREATE INDEX audit_logs_register_date_idx ON public.audit_logs(created_at DESC,id DESC);
CREATE INDEX audit_logs_register_module_idx ON public.audit_logs(module,created_at DESC,id DESC);
CREATE INDEX audit_logs_register_record_idx ON public.audit_logs(record_id,created_at DESC,id DESC);
CREATE INDEX audit_logs_register_actor_idx ON public.audit_logs(user_id,created_at DESC,id DESC);

CREATE FUNCTION public.audit_register_page(
 p_scope text,p_offset integer,p_limit integer,p_search text,p_module text,p_action text,p_table text,
 p_record_id uuid,p_actor_id uuid,p_from date,p_to date
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=''
AS $$
DECLARE result jsonb; needle text:=lower(btrim(coalesce(p_search,'')));
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('audit','view') THEN
  RAISE EXCEPTION 'Audit read denied.' USING ERRCODE='42501';
 END IF;
 IF p_scope IS NULL OR p_scope NOT IN ('all','administration')
  OR p_offset IS NULL OR p_offset<0 OR p_limit IS NULL OR p_limit NOT IN (25,50)
  OR char_length(needle)>150 OR char_length(p_module)>50 OR char_length(p_action)>50 OR char_length(p_table)>100
  OR p_to=DATE '9999-12-31' OR (p_from IS NOT NULL AND p_to IS NOT NULL AND p_from>p_to)
  OR (p_scope='administration' AND p_module NOT IN ('settings_users','policy_settings')) THEN
   RAISE EXCEPTION 'Invalid audit register filter.' USING ERRCODE='22023';
 END IF;
 WITH matched AS NOT MATERIALIZED (
  SELECT a.id,a.user_id,a.action,a.module,a.table_name,a.record_id,a.description,a.created_at
  FROM public.audit_logs a
  WHERE (p_scope='all' OR a.module IN ('settings_users','policy_settings'))
    AND (p_module IS NULL OR a.module=p_module) AND (p_action IS NULL OR a.action=p_action)
    AND (p_table IS NULL OR a.table_name=p_table) AND (p_record_id IS NULL OR a.record_id=p_record_id)
    AND (p_actor_id IS NULL OR a.user_id=p_actor_id)
    AND (p_from IS NULL OR a.created_at>=p_from::timestamp AT TIME ZONE 'UTC')
    AND (p_to IS NULL OR a.created_at<(p_to+1)::timestamp AT TIME ZONE 'UTC')
    AND (needle='' OR strpos(lower(a.action),needle)>0 OR strpos(lower(a.module),needle)>0
      OR strpos(lower(a.table_name),needle)>0 OR strpos(lower(a.description),needle)>0
      OR strpos(a.id::text,needle)>0 OR strpos(a.record_id::text,needle)>0 OR strpos(a.user_id::text,needle)>0)
 ), page AS (
  SELECT * FROM matched ORDER BY created_at DESC,id DESC OFFSET p_offset LIMIT p_limit
 ), modules AS (
  SELECT DISTINCT a.module FROM public.audit_logs a WHERE p_scope='all' OR a.module IN ('settings_users','policy_settings')
 )
 SELECT jsonb_build_object(
  'records',coalesce((SELECT jsonb_agg(to_jsonb(p) ORDER BY p.created_at DESC,p.id DESC) FROM page p),'[]'::jsonb),
  'total',(SELECT count(m.id) FROM matched m),
  'modules',coalesce((SELECT jsonb_agg(m.module ORDER BY m.module) FROM modules m),'[]'::jsonb)
 ) INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.audit_register_page(text,integer,integer,text,text,text,text,uuid,uuid,date,date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.audit_register_page(text,integer,integer,text,text,text,text,uuid,uuid,date,date) TO authenticated;

CREATE FUNCTION public.audit_record_snapshots(p_kind text,p_record_id uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE mod text; relation_name text; row_limit integer; result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('audit','view') THEN
  RAISE EXCEPTION 'Audit snapshots denied.' USING ERRCODE='42501';
 END IF;
 CASE p_kind
 WHEN 'account' THEN
  IF NOT public.has_permission('accounting','view') THEN RAISE EXCEPTION 'Account audit snapshots denied.' USING ERRCODE='42501'; END IF;
  mod:='accounting';relation_name:='chart_of_accounts';row_limit:=50;
 WHEN 'asset' THEN
  IF NOT (public.has_permission('assets','view') AND public.has_permission('assets','view_audit')) THEN
   RAISE EXCEPTION 'Fixed asset audit snapshots denied.' USING ERRCODE='42501'; END IF;
  mod:='assets';relation_name:='fixed_assets';row_limit:=100;
 ELSE RAISE EXCEPTION 'Audit snapshots not available for this record kind.' USING ERRCODE='42501';
 END CASE;
 IF p_record_id IS NULL THEN RAISE EXCEPTION 'Audit record is required.' USING ERRCODE='22023'; END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(p) ORDER BY p.created_at DESC,p.id DESC),'[]'::jsonb) INTO result
 FROM (
  SELECT a.id,a.user_id,a.action,a.description,a.created_at,a.old_values,a.new_values
  FROM public.audit_logs a
  WHERE a.module=mod AND a.table_name=relation_name AND a.record_id=p_record_id
  ORDER BY a.created_at DESC,a.id DESC LIMIT row_limit
 ) p;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.audit_record_snapshots(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.audit_record_snapshots(text,uuid) TO authenticated;
