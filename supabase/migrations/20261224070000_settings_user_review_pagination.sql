-- Keep the existing legacy list RPC compatible. The access-review UI uses
-- an independently authorized, bounded page with a deterministic order.
CREATE FUNCTION private.admin_page_users(p_search text, p_offset integer, p_limit integer)
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_search text := lower(btrim(coalesce(p_search, '')));
 v_result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT (public.has_permission('users','view') OR public.has_permission('users','manage')) THEN
  RAISE EXCEPTION 'You do not have permission to view registered users.' USING ERRCODE='42501';
 END IF;
 IF p_offset IS NULL OR p_offset < 0 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR length(v_search)>200 THEN
  RAISE EXCEPTION 'Invalid user-review page or search.' USING ERRCODE='22023';
 END IF;
 WITH matching AS MATERIALIZED (
  SELECT u.id, u.email, u.created_at, u.last_sign_in_at, p.full_name, p.preferred_language
  FROM auth.users u
  LEFT JOIN public.profiles p ON p.user_id=u.id
  WHERE v_search=''
     OR pg_catalog.strpos(lower(coalesce(u.email,'')),v_search)>0
     OR pg_catalog.strpos(lower(coalesce(p.full_name,'')),v_search)>0
     OR u.id::text=v_search
 ), paged AS (
  SELECT m.* FROM matching m
  ORDER BY m.created_at DESC NULLS LAST, m.id DESC OFFSET p_offset LIMIT p_limit
 )
 SELECT jsonb_build_object(
  'total', (SELECT count(*) FROM matching),
  'rows', coalesce(jsonb_agg(jsonb_build_object(
    'user_id', u.id, 'email', u.email, 'created_at', u.created_at,
    'last_sign_in_at', u.last_sign_in_at, 'full_name', u.full_name,
    'preferred_language', u.preferred_language,
    'roles', coalesce((SELECT jsonb_agg(jsonb_build_object('id',r.id,'name',r.name) ORDER BY r.name,r.id)
       FROM public.user_roles ur JOIN public.roles r ON r.id=ur.role_id WHERE ur.user_id=u.id),'[]'::jsonb)
  ) ORDER BY u.created_at DESC NULLS LAST,u.id DESC),'[]'::jsonb)
 ) INTO v_result
 FROM paged u;
 RETURN v_result;
END $$;
ALTER FUNCTION private.admin_page_users(text,integer,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.admin_page_users(text,integer,integer) FROM PUBLIC,anon,authenticated,service_role;

-- This wrapper needs EXECUTE on the private implementation as its owner,
-- not a grant on that implementation to client roles.
CREATE FUNCTION public.admin_page_users(p_search text, p_offset integer, p_limit integer)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT private.admin_page_users(p_search,p_offset,p_limit) $$;
ALTER FUNCTION public.admin_page_users(text,integer,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.admin_page_users(text,integer,integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.admin_page_users(text,integer,integer) TO authenticated;
