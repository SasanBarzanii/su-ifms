-- Expose the authoritative effective state alongside stored approval/version status.
CREATE OR REPLACE FUNCTION private.policy_settings_list()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $policy$
DECLARE result jsonb;
BEGIN
 IF NOT public.has_permission('policy_settings','view')
    AND NOT public.has_permission('policy_settings','manage')
    AND NOT public.has_permission('policy_settings','approve') THEN
  RAISE EXCEPTION 'You do not have permission to view institutional settings.';
 END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
   'id',s.id,'setting_key',s.setting_key,'category',s.category,'label',s.label,'description',s.description,
   'value_text',s.value_text,'value_type',s.value_type,'effective_from',s.effective_from,'effective_to',s.effective_to,
   'version',s.version,'status',s.status,'created_by',s.created_by,'created_at',s.created_at,
   'approved_by',s.approved_by,'approved_at',s.approved_at,'approval_reference',s.approval_reference,
   'effective_status',CASE
      WHEN s.status='draft' THEN 'draft'
      WHEN s.status='withdrawn' THEN 'withdrawn'
      WHEN effective.id=s.id THEN 'current'
      WHEN s.approved_by IS NULL OR s.approved_by=s.created_by OR s.approved_at IS NULL OR s.effective_from IS NULL THEN 'not_effective'
      WHEN n.starts<=s.effective_from THEN 'replaced'
      WHEN s.effective_from>CURRENT_DATE THEN 'scheduled'
      WHEN s.effective_to<CURRENT_DATE AND (n.starts IS NULL OR n.starts>s.effective_to) THEN 'expired'
      WHEN n.starts<=CURRENT_DATE THEN 'replaced'
      ELSE 'not_effective' END,
   'effective_as_of',CURRENT_DATE,
   'operational_effective_to',CASE WHEN s.status IN ('active','superseded') THEN LEAST(s.effective_to,n.starts-1) END,
   'has_operational_interval',CASE WHEN s.status IN ('active','superseded') AND s.effective_from IS NOT NULL
                                 THEN n.starts IS NULL OR n.starts>s.effective_from ELSE false END
 ) ORDER BY s.setting_key,s.version DESC),'[]'::jsonb)
 INTO result
 FROM public.institutional_policy_settings s
 LEFT JOIN LATERAL (
   SELECT min(newer.effective_from) AS starts FROM public.institutional_policy_settings newer
   WHERE s.status IN ('active','superseded') AND newer.setting_key=s.setting_key
    AND newer.status IN ('active','superseded') AND newer.approved_at IS NOT NULL
    AND newer.approved_by IS NOT NULL AND newer.approved_by<>newer.created_by
    AND (newer.approved_at,newer.version)>(s.approved_at,s.version)
 ) n ON true
 LEFT JOIN LATERAL private.effective_institutional_policy(s.setting_key,CURRENT_DATE) effective ON true;
 RETURN result;
END
$policy$;
