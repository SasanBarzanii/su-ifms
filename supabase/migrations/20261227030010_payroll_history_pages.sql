-- Bounded, independently authorized history, including metadata-only document exports.
CREATE FUNCTION private.payroll_history_page(p_org_unit_id uuid,p_period_id uuid,p_offset integer,p_limit integer DEFAULT 50)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid:=auth.uid(); page_rows jsonb;
BEGIN
 IF actor IS NULL OR NOT private.payroll_permitted(p_org_unit_id,'view') THEN
  RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501';
 END IF;
 IF p_period_id IS NULL OR p_offset IS NULL OR p_limit IS NULL OR p_offset<0 OR p_offset>1000000 OR p_limit NOT BETWEEN 1 AND 100 THEN
  RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.payroll_periods p WHERE p.id=p_period_id AND p.org_unit_id=p_org_unit_id) THEN
  RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501';
 END IF;
 SELECT COALESCE(jsonb_agg(to_jsonb(r) ORDER BY r.created_at DESC,r.id DESC),'[]'::jsonb) INTO page_rows FROM (
 SELECT h.* FROM (
   SELECT l.id,l.actor,l.action,l.result->>'id' AS reference,CASE WHEN l.action='return_run' THEN l.request->>'reason' END AS reason,l.created_at
   FROM private.payroll_command_log l WHERE l.org_unit_id=p_org_unit_id
    AND (l.request->>'period_id'=p_period_id::text OR l.result->>'id'=p_period_id::text OR EXISTS (
     SELECT 1 FROM public.payroll_runs rr WHERE rr.period_id=p_period_id AND rr.org_unit_id=p_org_unit_id
      AND (rr.id::text=l.request->>'run_id' OR rr.id::text=l.result->>'id')))
   UNION ALL
   SELECT a.id,a.user_id,'export_'||(a.new_values->>'format'),a.record_id::text,NULL::text,a.created_at
   FROM public.audit_logs a WHERE a.module='payroll' AND a.action='export' AND a.table_name='payroll_runs'
    AND a.new_values->>'organizational_unit_id'=p_org_unit_id::text AND a.new_values->>'period_id'=p_period_id::text
 ) h ORDER BY h.created_at DESC,h.id DESC OFFSET p_offset LIMIT p_limit+1
 ) r;
 RETURN jsonb_build_object('rows',CASE WHEN jsonb_array_length(page_rows)>p_limit THEN page_rows-p_limit ELSE page_rows END,
  'has_more',jsonb_array_length(page_rows)>p_limit);
END $$;
ALTER FUNCTION private.payroll_history_page(uuid,uuid,integer,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.payroll_history_page(uuid,uuid,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.payroll_history_page(uuid,uuid,integer,integer) TO authenticated;
CREATE FUNCTION public.payroll_history_page(p_org_unit_id uuid,p_period_id uuid,p_offset integer,p_limit integer DEFAULT 50)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT private.payroll_history_page(p_org_unit_id,p_period_id,p_offset,p_limit)
$$;
REVOKE ALL ON FUNCTION public.payroll_history_page(uuid,uuid,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.payroll_history_page(uuid,uuid,integer,integer) TO authenticated;
