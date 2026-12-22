-- Match approved UUIDs in any notation accepted by the policy validator.
CREATE OR REPLACE FUNCTION private.other_income_policy(p_date date)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $$
 SELECT jsonb_build_object('account_ids',COALESCE((
   SELECT jsonb_agg((x.value::uuid)::text)
   FROM jsonb_array_elements_text(s.value_text::jsonb->'account_ids') x(value)
 ),'[]'::jsonb))
 FROM public.institutional_policy_settings s
 WHERE s.setting_key='reports.other_income' AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
   AND s.value_type='json' AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;
