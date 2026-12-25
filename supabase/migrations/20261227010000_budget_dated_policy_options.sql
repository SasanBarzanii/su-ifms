-- Return only the options actually governing the selected transaction date.
-- Independent authorization and policy validation remain in submit_budget_request.
CREATE FUNCTION public.budget_transaction_policy_options(p_date date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE policy public.institutional_policy_settings%ROWTYPE; options jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('budget','view') OR NOT public.has_permission('budget','edit') THEN
  RAISE EXCEPTION 'budget_forbidden' USING ERRCODE='42501';
 END IF;
 IF p_date IS NULL OR NOT isfinite(p_date) OR p_date > CURRENT_DATE THEN
  RAISE EXCEPTION 'budget_invalid' USING ERRCODE='22023';
 END IF;
 policy := private.budget_policy(p_date);
 options := policy.value_text::jsonb;
 IF policy.id IS NULL OR jsonb_typeof(options->'currencies') IS DISTINCT FROM 'object'
   OR COALESCE(options->>'allocation_scope','') NOT IN ('account','account_unit') THEN
  RAISE EXCEPTION 'budget_policy_required' USING ERRCODE='23514';
 END IF;
 RETURN jsonb_build_object('effective_date',p_date,'currency_options',
  COALESCE((SELECT jsonb_agg(c ORDER BY c) FROM jsonb_object_keys(options->'currencies') AS c),'[]'::jsonb),
  'allocation_scope',options->>'allocation_scope','policy_version',policy.version);
END;
$$;
REVOKE ALL ON FUNCTION public.budget_transaction_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.budget_transaction_policy_options(date) TO authenticated;
