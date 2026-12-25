-- Correlate immutable line audit snapshots without returning their contents.
CREATE INDEX audit_journal_line_old_parent_idx ON public.audit_logs ((old_values->>'journal_entry_id'),created_at DESC,id DESC)
 WHERE module='accounting' AND table_name='journal_entry_lines';
CREATE INDEX audit_journal_line_new_parent_idx ON public.audit_logs ((new_values->>'journal_entry_id'),created_at DESC,id DESC)
 WHERE module='accounting' AND table_name='journal_entry_lines';

CREATE FUNCTION public.accounting_record_audit_page(p_kind text,p_record_id uuid,p_before_at timestamptz DEFAULT NULL,p_before_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('accounting','view') OR NOT public.has_permission('audit','view') THEN
  RAISE EXCEPTION 'Audit history denied.' USING ERRCODE='42501';
 END IF;
 IF p_kind IS NULL OR p_kind NOT IN ('journal','period') OR p_record_id IS NULL
    OR (p_before_at IS NULL) <> (p_before_id IS NULL) OR (p_before_at IS NOT NULL AND NOT isfinite(p_before_at)) THEN
  RAISE EXCEPTION 'Invalid audit history page.' USING ERRCODE='22023';
 END IF;
 IF (p_kind='journal' AND NOT EXISTS(SELECT 1 FROM public.journal_entries WHERE id=p_record_id))
 OR (p_kind='period' AND NOT EXISTS(SELECT 1 FROM public.accounting_periods WHERE id=p_record_id)) THEN
  RAISE EXCEPTION 'Accounting record not found.' USING ERRCODE='P0002';
 END IF;
 WITH matched AS (
 SELECT a.id,a.action,a.table_name,a.record_id,a.description,a.created_at
 FROM public.audit_logs a
 WHERE a.module='accounting'
 AND ( (p_kind='period' AND a.table_name='accounting_periods' AND a.record_id=p_record_id)
 OR (p_kind='journal' AND ((a.table_name='journal_entries' AND a.record_id=p_record_id)
 OR (a.table_name='journal_entry_lines' AND (
 a.old_values->>'journal_entry_id'=p_record_id::text OR a.new_values->>'journal_entry_id'=p_record_id::text
 OR EXISTS(SELECT 1 FROM public.journal_entry_lines l WHERE l.id=a.record_id AND l.journal_entry_id=p_record_id)
 )))))
 AND (p_before_at IS NULL OR (a.created_at,a.id)<(p_before_at,p_before_id))
 ORDER BY a.created_at DESC,a.id DESC LIMIT 51
 ), visible AS (SELECT * FROM matched ORDER BY created_at DESC,id DESC LIMIT 50)
 SELECT jsonb_build_object(
 'records',coalesce((SELECT jsonb_agg(to_jsonb(v)-'id' ORDER BY v.created_at DESC,v.id DESC) FROM visible v),'[]'::jsonb),
 'next_cursor',CASE WHEN (SELECT count(*) FROM matched)>50 THEN
 (SELECT jsonb_build_object('at',created_at,'id',id) FROM visible ORDER BY created_at,id LIMIT 1) END)
 INTO result;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.accounting_record_audit_page(text,uuid,timestamptz,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.accounting_record_audit_page(text,uuid,timestamptz,uuid) TO authenticated;
