BEGIN;
INSERT INTO auth.users(id,aud,role,email) VALUES ('b4000000-0000-4000-8000-000000000001','authenticated','authenticated','synthetic-operational-report@example.invalid');
INSERT INTO public.permissions(module,action,description)
 SELECT name,'view','Synthetic test permission' FROM unnest(ARRAY['accounting','assets','expenses','procurement','budget','student_grants','student_finance','tuition','payroll']) name
 ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES ('synthetic-operational-report','Synthetic test only');
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p WHERE r.name='synthetic-operational-report'
 AND ((p.module='reports' AND (p.action='view' OR p.action LIKE 'view_%'))
  OR (p.module IN ('accounting','assets','expenses','procurement','budget','student_grants','student_finance','tuition','payroll') AND p.action='view'));
INSERT INTO public.user_roles(user_id,role_id)
 SELECT 'b4000000-0000-4000-8000-000000000001',id FROM public.roles WHERE name='synthetic-operational-report';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','b4000000-0000-4000-8000-000000000001',true);
DO $$
DECLARE n int; result jsonb;
BEGIN
 IF has_function_privilege('anon','public.get_operational_report_page(integer,jsonb,integer,integer)','EXECUTE')
 OR has_function_privilege('authenticated','private.operational_report_rows(integer,date,date,integer,uuid)','EXECUTE')
 OR has_function_privilege('authenticated','private.operational_report_capability(integer,uuid,boolean)','EXECUTE') THEN
  RAISE EXCEPTION 'Wrong access grants for the operational reporting interface';
 END IF;
 FOREACH n IN ARRAY ARRAY[9,15,18,20,21,22,25,26,28,29,32,34,35,37,44,45,46,47,48,49] LOOP
  result:=public.get_operational_report_page(n,'{"start_date":"2025-01-01","end_date":"2025-12-31","financial_year":"2025"}',100,0);
  IF (result->>'count')::int<>0 OR jsonb_array_length(result->'rows')<>0 THEN
   RAISE EXCEPTION 'Report returned financial rows without recorded activity: %',n;
  END IF;
 END LOOP;
 BEGIN
  PERFORM public.get_operational_report_page(38,'{"start_date":"2025-01-01","end_date":"2025-12-31"}',100,0);
  RAISE EXCEPTION 'Could open payroll reporting without a defined organizational scope';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM public.get_operational_report_page(9,'{"start_date":"2025-01-01","end_date":"2026-12-31"}',100,0);
  RAISE EXCEPTION 'Could open an unbounded operational report';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
END $$;
RESET ROLE;
ROLLBACK;
