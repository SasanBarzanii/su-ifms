\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES ('bbbbbbbb-2801-4000-8000-000000000001','authenticated','authenticated','budget-unit-test@example.invalid','','{}','{}',now(),now()),
 ('bbbbbbbb-2801-4000-8000-000000000002','authenticated','authenticated','budget-unit-denied@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description) VALUES ('budget-complete-units-test','Synthetic budget view permission');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p WHERE r.name='budget-complete-units-test' AND p.module='budget' AND p.action='view';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-2801-4000-8000-000000000001',id FROM public.roles WHERE name='budget-complete-units-test';

INSERT INTO public.organizational_unit_types(type_code,display_name)
VALUES ('SYNTHETIC-BUDGET-UNIT-PAGE','Synthetic budget unit type');
WITH units AS (
 INSERT INTO public.organizational_units(id)
 SELECT gen_random_uuid() FROM generate_series(1,1005) RETURNING id
)
INSERT INTO public.organizational_unit_versions(organizational_unit_id,organizational_unit_type_id,unit_name)
SELECT units.id,t.id,'SYNTHETIC-PAGED-UNIT-'||units.id::text
FROM units CROSS JOIN public.organizational_unit_types t WHERE t.type_code='SYNTHETIC-BUDGET-UNIT-PAGE';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-2801-4000-8000-000000000001',true);
DO $assert_complete$
DECLARE actual integer;
BEGIN
 SELECT count(*) INTO actual FROM jsonb_array_elements(public.read_budget_workflow(2099)->'units') u
 WHERE u->>'name' LIKE 'SYNTHETIC-PAGED-UNIT-%';
 IF actual <> 1005 THEN RAISE EXCEPTION 'Incomplete budget unit labels: %',actual; END IF;
END;
$assert_complete$;

SELECT set_config('request.jwt.claim.sub','bbbbbbbb-2801-4000-8000-000000000002',true);
DO $assert_denial$
BEGIN
 BEGIN
  PERFORM public.read_budget_workflow(2099);
  RAISE EXCEPTION 'Unauthorized budget reader was allowed';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
END;
$assert_denial$;
RESET ROLE;
ROLLBACK;
