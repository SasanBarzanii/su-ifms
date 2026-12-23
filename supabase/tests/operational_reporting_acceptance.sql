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

INSERT INTO auth.users(id,aud,role,email) VALUES ('b4000000-0000-4000-8000-000000000002','authenticated','authenticated','synthetic-operational-review@example.invalid');
INSERT INTO public.permissions(module,action,description) VALUES
 ('expenses','create','Synthetic test'),('expenses','submit','Synthetic test'),('expenses','approve','Synthetic test')
 ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES ('synthetic-operational-approver','Synthetic test only');
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
 WHERE p.module='expenses' AND ((r.name='synthetic-operational-report' AND p.action IN ('create','submit'))
   OR (r.name='synthetic-operational-approver' AND p.action IN ('approve','view')));
INSERT INTO public.user_roles(user_id,role_id)
 SELECT 'b4000000-0000-4000-8000-000000000002',id FROM public.roles WHERE name='synthetic-operational-approver';
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
 SELECT t.key,t.layer,t.key,t.body,'json',CURRENT_DATE,1,'active',
 'b4000000-0000-4000-8000-000000000001','b4000000-0000-4000-8000-000000000002',now(),'SYN-EXPENSE-REPORT'
 FROM (VALUES
  ('expenses.options','Expenses','{"categories":[{"value":"synthetic_category"}],"currencies":[{"value":"IQD"}],"payment_methods":[{"value":"cash"}]}'),
  ('expenses.workflow','Expenses','{"currencies":{"IQD":{"tax_percent":0,"fixed_fee":0,"high_approval_from":null,"reimbursement_max":null}},"recognition":"cash","rounding":"round_2","invoice_match":"received","allow_partial_payments":true,"allow_prior_payment_date":true,"require_supporting_document":true,"require_reimbursement_evidence":true}'),
  ('budget.options','Budget','{"fiscal_start_month":1,"allocation_scope":"account_unit","currencies":{"IQD":{"high_approval_from":null}},"procurement_control":"disabled","expense_control":"required","enforce_spending_limit":true,"allow_transfers":false,"allow_cross_unit_transfers":false,"allow_carry_forward":false}')
 ) t(key,layer,body);
INSERT INTO public.organizational_unit_types(id,type_code,display_name)
 VALUES ('b4000000-0000-4000-8000-000000000003','synthetic-report-unit','Synthetic unit type');
INSERT INTO public.organizational_units(id) VALUES ('b4000000-0000-4000-8000-000000000004');
INSERT INTO public.organizational_unit_versions(organizational_unit_id,organizational_unit_type_id,unit_code,unit_name)
 VALUES ('b4000000-0000-4000-8000-000000000004','b4000000-0000-4000-8000-000000000003','SYN-EXP-RPT','Synthetic reporting department');
INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active)
 VALUES('b4000000-0000-4000-8000-000000000005','SYN-RPT-EXP','Synthetic expense','expense','debit',true,true);
INSERT INTO private.budget_allocations(id,fiscal_year,account_id,unit_id,currency,allocated,revision)
 VALUES('b4000000-0000-4000-8000-000000000006',extract(year FROM CURRENT_DATE),'b4000000-0000-4000-8000-000000000005',
 'b4000000-0000-4000-8000-000000000004','IQD',100,1);

SET LOCAL ROLE authenticated;
DO $populated_unit_report$
DECLARE
 maker constant text:='b4000000-0000-4000-8000-000000000001';
 reviewer constant text:='b4000000-0000-4000-8000-000000000002';
 allocation constant uuid:='b4000000-0000-4000-8000-000000000006';
 approved_id uuid; report jsonb;
BEGIN
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 approved_id:=public.create_configured_expense_record('SYN-RPT-APPROVED','direct','synthetic_category','Report test',CURRENT_DATE,NULL,
  50.75,'IQD',NULL,NULL,NULL,'SYN-EVIDENCE',allocation);
 PERFORM public.create_configured_expense_record('SYN-RPT-DRAFT','direct','synthetic_category','Unapproved report test',CURRENT_DATE,NULL,
  10.25,'IQD',NULL,NULL,NULL,'SYN-EVIDENCE',allocation);
 PERFORM public.transition_expense_record(approved_id,'submit',NULL);
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 PERFORM public.transition_expense_record(approved_id,'approve',NULL);
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 report:=public.get_operational_report_page(25,jsonb_build_object('start_date',CURRENT_DATE,'end_date',CURRENT_DATE),100,0);
 IF (report->>'count')::integer IS DISTINCT FROM 1 OR report->'rows'->0->>'reference' IS DISTINCT FROM 'SYN-RPT-APPROVED'
   OR report->'rows'->0->>'organization' IS DISTINCT FROM 'Synthetic reporting department'
   OR report->'rows'->0->>'currency' IS DISTINCT FROM 'IQD' OR (report->'rows'->0->>'amount')::numeric IS DISTINCT FROM 50.75
 THEN RAISE EXCEPTION 'Report 25 failed to reconcile the approved departmental expense and exclude the draft: %',report; END IF;
END $populated_unit_report$;
RESET ROLE;
ROLLBACK;
