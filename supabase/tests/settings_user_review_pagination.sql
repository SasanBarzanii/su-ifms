\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('abababab-7000-4000-8000-'|| lpad(i::text,12,'0'))::uuid,
 'authenticated','authenticated','review-'||i||'@example.invalid','','{}','{}',
 CASE WHEN i=1 THEN TIMESTAMPTZ '2001-01-01 00:00Z' ELSE TIMESTAMPTZ '2002-01-01 00:00Z' END, now()
FROM generate_series(1,205) i;
INSERT INTO public.roles(name,description) VALUES ('settings-user-pagination-reviewer','Synthetic access reviewer');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE r.name='settings-user-pagination-reviewer' AND p.module='users' AND p.action='view';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'abababab-7000-4000-8000-000000000205',r.id FROM public.roles r WHERE r.name='settings-user-pagination-reviewer';
UPDATE public.profiles SET full_name='Synthetic oldest pagination fixture'
 WHERE user_id='abababab-7000-4000-8000-000000000001';

DO $acl$
BEGIN
 IF has_function_privilege('anon','public.admin_page_users(text,integer,integer)','execute')
 OR has_function_privilege('authenticated','private.admin_page_users(text,integer,integer)','execute') THEN
  RAISE EXCEPTION 'User-review pagination exposed a privileged function';
 END IF;
END $acl$;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','abababab-7000-4000-8000-000000000204',true);
DO $deny$
BEGIN
 BEGIN
  PERFORM public.admin_page_users('review-',0,100);
  RAISE EXCEPTION 'Unauthorized user-review listing';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $deny$;

SELECT set_config('request.jwt.claim.sub','abababab-7000-4000-8000-000000000205',true);
DO $pages$
DECLARE a jsonb; b jsonb; c jsonb; d jsonb;
BEGIN
 a:=public.admin_page_users('REVIEW-',0,100);
 b:=public.admin_page_users('review-',100,100);
 c:=public.admin_page_users('review-',200,100);
 IF (a->>'total')::integer<>205 OR (c->>'total')::integer<>205
 OR jsonb_array_length(a->'rows')<>100 OR jsonb_array_length(b->'rows')<>100 OR jsonb_array_length(c->'rows')<>5 THEN
  RAISE EXCEPTION 'Access-review pages or totals are incomplete';
 END IF;
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(a->'rows') l JOIN jsonb_array_elements(b->'rows') r
 ON l->>'user_id'=r->>'user_id') OR c->'rows'->4->>'user_id'<>'abababab-7000-4000-8000-000000000001' THEN
  RAISE EXCEPTION 'Access-review ordering/page boundaries are not stable';
 END IF;
 d:=public.admin_page_users(' synthetic oldest pagination fixture ',0,50);
 IF (d->>'total')::integer<>1 OR d->'rows'->0->>'user_id'<>'abababab-7000-4000-8000-000000000001' THEN
  RAISE EXCEPTION 'Name search could not find the older account';
 END IF;
 d:=public.admin_page_users('abababab-7000-4000-8000-000000000205',0,1);
 IF d->'rows'->0->'roles'->0->>'name'<>'settings-user-pagination-reviewer' THEN
  RAISE EXCEPTION 'User-ID search did not include current role access';
 END IF;
 d:=public.admin_page_users('%',0,50);
 IF (d->>'total')::integer<>0 THEN RAISE EXCEPTION 'Search interpreted a literal wildcard'; END IF;
 BEGIN
  PERFORM public.admin_page_users('',0,101);
  RAISE EXCEPTION 'Unbounded user-review request';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
END $pages$;
RESET ROLE;
ROLLBACK;
