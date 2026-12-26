-- Return the complete set of organizational-unit labels in the existing JSON register.
-- The allocation/request/event sets remain bounded by their existing per-page limits.
CREATE OR REPLACE FUNCTION private.read_budget_workflow(p_year int,p_offset int)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('budget','view') THEN
   RAISE EXCEPTION 'budget_forbidden' USING ERRCODE='42501';
 END IF;
 IF p_year IS NULL OR p_year NOT BETWEEN 1 AND 9998 OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 100000 THEN
   RAISE EXCEPTION 'budget_invalid' USING ERRCODE='22023';
 END IF;
 RETURN jsonb_build_object(
   'actor',auth.uid(),
   'currency_options',COALESCE((SELECT jsonb_agg(c) FROM jsonb_object_keys(
     CASE WHEN jsonb_typeof((private.budget_policy(CURRENT_DATE)).value_text::jsonb->'currencies')='object'
       THEN (private.budget_policy(CURRENT_DATE)).value_text::jsonb->'currencies' ELSE '{}'::jsonb END) c),'[]'::jsonb),
   'units',COALESCE((SELECT jsonb_agg(to_jsonb(u)) FROM (
     SELECT DISTINCT ON (organizational_unit_id) organizational_unit_id AS id,unit_name AS name
     FROM public.organizational_unit_versions ORDER BY organizational_unit_id,recorded_at DESC,id
   ) u),'[]'::jsonb),
   'allocations',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
     SELECT b.id,b.fiscal_year,b.account_id,a.account_code,a.account_name,a.account_name_ku,a.account_name_ar,
       b.unit_id,b.currency,b.allocated::text,b.reserved::text,b.committed::text,b.spent::text,
       (b.allocated-b.reserved-b.committed-b.spent)::text AS available,b.closed
     FROM private.budget_allocations b JOIN public.chart_of_accounts a ON a.id=b.account_id
     WHERE b.fiscal_year=p_year AND b.revision>0 ORDER BY a.account_code,b.currency,b.id LIMIT 51 OFFSET p_offset
   ) x),'[]'::jsonb),
   'requests',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
     SELECT r.id,r.action,r.amount::text,r.reference,r.effective_date,r.approval_action,r.decision,r.decision_reference,
       r.created_by,r.decided_by,r.decided_at,s.version AS policy_version,a.account_code,b.currency
     FROM private.budget_requests r JOIN private.budget_allocations b ON b.id=r.allocation_id
     JOIN public.chart_of_accounts a ON a.id=b.account_id JOIN public.institutional_policy_settings s ON s.id=r.policy_id
     WHERE b.fiscal_year=p_year ORDER BY r.created_at DESC,r.id LIMIT 51 OFFSET p_offset
   ) x),'[]'::jsonb),
   'events',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
     SELECT e.id,e.action,e.event_date,e.source_type,e.source_id,e.amount::text,b.currency,a.account_code,s.version AS policy_version
     FROM private.budget_source_events e JOIN private.budget_allocations b ON b.id=e.allocation_id
     JOIN public.chart_of_accounts a ON a.id=b.account_id JOIN public.institutional_policy_settings s ON s.id=e.policy_id
     WHERE b.fiscal_year=p_year ORDER BY e.created_at DESC,e.id LIMIT 51 OFFSET p_offset
   ) x),'[]'::jsonb)
 );
END;
$$;

