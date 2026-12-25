BEGIN;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('b2000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'authenticated','authenticated',
 'synthetic-payroll-'||i||'@example.invalid','','{}','{}',now(),now()
FROM generate_series(1,4) i;

INSERT INTO public.permissions(module,action,description) VALUES
 ('accounting','view','Synthetic'),('accounting','create','Synthetic'),('accounting','approve','Synthetic'),
 ('hr','view','Synthetic'),('hr','view_separations','Synthetic'),('hr','manage_separations','Synthetic'),('hr','approve_separations','Synthetic')
 ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES ('synthetic-payroll-workflow','Synthetic payroll roles');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p WHERE r.name='synthetic-payroll-workflow' AND (p.module='payroll' OR (p.module='accounting' AND p.action IN ('view','create','approve')) OR
   (p.module='hr' AND p.action IN ('view','view_separations','manage_separations','approve_separations')) OR
   (p.module='attendance' AND p.action IN ('view','correct','approve_corrections','export_financial_impacts')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT ('b2000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,r.id FROM generate_series(1,4) i
JOIN public.roles r ON r.name='synthetic-payroll-workflow';

INSERT INTO public.organizational_unit_types(id,type_code,display_name)
 VALUES ('b2000000-0000-4000-8000-000000000010','synthetic-payroll','Synthetic Payroll Org');
INSERT INTO public.organizational_units(id)
 VALUES ('b2000000-0000-4000-8000-000000000011'),('b2000000-0000-4000-8000-000000000012');
INSERT INTO public.organizational_unit_versions(organizational_unit_id,organizational_unit_type_id,unit_code,unit_name)
 VALUES ('b2000000-0000-4000-8000-000000000011','b2000000-0000-4000-8000-000000000010','SYN-PAYROLL-A','Synthetic payroll scope A'),
        ('b2000000-0000-4000-8000-000000000012','b2000000-0000-4000-8000-000000000010','SYN-PAYROLL-B','Synthetic payroll scope B');

-- Finance configuration is a rollback-only fixture, not a university policy default.
INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active) VALUES
 ('b2000000-0000-4000-8000-000000000050','SYN-PW-SAL','Salary','expense','debit',true,true),
 ('b2000000-0000-4000-8000-000000000051','SYN-PW-PAY','Payroll payable','liability','credit',true,true),
 ('b2000000-0000-4000-8000-000000000052','SYN-PW-TAX','Tax payable','liability','credit',true,true),
 ('b2000000-0000-4000-8000-000000000053','SYN-PW-CON','Employer contribution payable','liability','credit',true,true),
 ('b2000000-0000-4000-8000-000000000054','SYN-PW-CASH','Settlement cash','asset','debit',true,true),
 ('b2000000-0000-4000-8000-000000000055','SYN-PW-REC','Advance receivable','asset','debit',true,true);
INSERT INTO public.accounting_periods(id,period_name,financial_year,period_type,start_date,end_date,status)
VALUES('b2000000-0000-4000-8000-000000000056','Synthetic Payroll RPC Finance',extract(year FROM CURRENT_DATE)::text,
 'annual',CURRENT_DATE,CURRENT_DATE,'open');

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
VALUES ('payroll.accounting_mappings','Payroll','Synthetic payroll RPC policy',
 '{"ledger_currency":"IQD","posting_date_rule":"source_date","mappings":[{
   "organizational_unit_id":"b2000000-0000-4000-8000-000000000011","currency":"IQD","budget_control":"disabled",
   "cash_account_id":"b2000000-0000-4000-8000-000000000054","net_payable_account_id":"b2000000-0000-4000-8000-000000000051",
   "components":{"BASE":{"kind":"earning","expense_account_id":"b2000000-0000-4000-8000-000000000050"},
   "EXTRA":{"kind":"earning","expense_account_id":"b2000000-0000-4000-8000-000000000050"},
   "DEDUCT":{"kind":"deduction","liability_account_id":"b2000000-0000-4000-8000-000000000052"},
   "UNPAID":{"kind":"deduction","liability_account_id":"b2000000-0000-4000-8000-000000000052"},
   "RECOVERY":{"kind":"deduction","liability_account_id":"b2000000-0000-4000-8000-000000000055"},
   "EMPLOYER":{"kind":"employer_contribution","expense_account_id":"b2000000-0000-4000-8000-000000000050",
               "liability_account_id":"b2000000-0000-4000-8000-000000000053"}}}]}',
 'json',CURRENT_DATE,1,'active','b2000000-0000-4000-8000-000000000001',
 'b2000000-0000-4000-8000-000000000002',now(),'SYN-PW-MAPPING');

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
VALUES ('hr.options','HR','Synthetic historical employment policy',
 '{"employment_types":[{"value":"synthetic-type"}],"employment_statuses":[{"value":"synthetic-eligible"},{"value":"synthetic-separated"}],
   "separation_types":[{"value":"synthetic-type"}],"separation_reasons":[{"value":"synthetic-reason"}],
   "job_titles":[],"contract_types":[],"contract_statuses":[]}',
 'json','2024-01-01',1,'active','b2000000-0000-4000-8000-000000000001',
 'b2000000-0000-4000-8000-000000000002',now(),'SYN-PW-HR'),
 ('attendance.options','Attendance','Synthetic attendance correction options',
 '{"schedule_types":[],"shift_types":[],"holiday_types":[],"weekdays":[],"event_sources":[],"rounding_methods":[],"break_policies":[],"time_zones":[],"manual_attendance_allowed":true,"attendance_approval_required":false,"attendance_statuses":[
    {"value":"synthetic-absence","session_requirement":"forbidden"},{"value":"synthetic-corrected","session_requirement":"optional"}]}',
 'json','2024-01-01',1,'active','b2000000-0000-4000-8000-000000000001',
 'b2000000-0000-4000-8000-000000000002',now(),'SYN-PW-ATTENDANCE');

-- Source fixtures are deliberately synthetic; HR policy enforcement has its own tests.
-- Disable source-insert triggers only during import of approved fixture facts, not during Payroll execution.
SET LOCAL session_replication_role=replica;
INSERT INTO public.hr_organisational_units(id,unit_code,unit_type,name,effective_from,created_by,updated_by) VALUES
 ('b2000000-0000-4000-8000-000000000021','SYN-PAY-A','synthetic','Synthetic payroll HR unit',DATE '2025-01-01',
  'b2000000-0000-4000-8000-000000000001','b2000000-0000-4000-8000-000000000001');
INSERT INTO public.hr_employees(id,employee_number,full_name,employment_type,employment_status,appointment_date,created_by,updated_by)
 VALUES('b2000000-0000-4000-8000-000000000031','SYN-PAY-001','Synthetic employee','synthetic-type','synthetic-eligible',DATE '2025-01-01',
 'b2000000-0000-4000-8000-000000000001','b2000000-0000-4000-8000-000000000001');
INSERT INTO public.hr_employee_assignments(employee_id,organisational_unit_id,assignment_type,effective_from,created_by)
 VALUES('b2000000-0000-4000-8000-000000000031','b2000000-0000-4000-8000-000000000021','synthetic',DATE '2025-01-01',
 'b2000000-0000-4000-8000-000000000001');
INSERT INTO public.hr_employees(id,employee_number,full_name,employment_type,employment_status,appointment_date,created_by,updated_by)
 VALUES('b2000000-0000-4000-8000-000000000032','SYN-PAY-002','Synthetic zero-impact employee','synthetic-type','synthetic-eligible',DATE '2025-01-01',
 'b2000000-0000-4000-8000-000000000001','b2000000-0000-4000-8000-000000000001');
INSERT INTO public.hr_employee_assignments(employee_id,organisational_unit_id,assignment_type,effective_from,created_by)
 VALUES('b2000000-0000-4000-8000-000000000032','b2000000-0000-4000-8000-000000000021','synthetic',DATE '2025-01-01',
 'b2000000-0000-4000-8000-000000000001');
INSERT INTO public.attendance_financial_impact_periods(id,employee_id,period_start,period_end,version,period_status,created_by)
VALUES ('b2000000-0000-4000-8000-000000000045','b2000000-0000-4000-8000-000000000032','2025-01-01','2025-01-10',
 1,'no_impact','b2000000-0000-4000-8000-000000000001');
INSERT INTO public.attendance_financial_impact_period_decisions(id,period_id,decision,decided_by)
VALUES ('b2000000-0000-4000-8000-000000000046','b2000000-0000-4000-8000-000000000045','approved',
 'b2000000-0000-4000-8000-000000000002');

-- Fixture reproduces an approved, manual Attendance export. Upstream generation is tested separately.
INSERT INTO public.attendance_financial_impact_periods(id,employee_id,period_start,period_end,version,period_status,total_amount,currency_code,created_by)
VALUES ('b2000000-0000-4000-8000-000000000041','b2000000-0000-4000-8000-000000000031','2025-01-01','2025-01-10',
 1,'calculated',0.030,'IQD','b2000000-0000-4000-8000-000000000001');
INSERT INTO public.attendance_financial_impact_period_decisions(id,period_id,decision,decided_by)
VALUES ('b2000000-0000-4000-8000-000000000042','b2000000-0000-4000-8000-000000000041','approved',
 'b2000000-0000-4000-8000-000000000002');
INSERT INTO public.attendance_payroll_handoff_batches(id,batch_reference,idempotency_key,period_ids,requested_impact_ids,
 period_count,item_count,payload_hash,created_by)
VALUES ('b2000000-0000-4000-8000-000000000043','SYN-ATTENDANCE-HANDOFF',gen_random_uuid(),
 ARRAY['b2000000-0000-4000-8000-000000000041'::uuid],ARRAY[gen_random_uuid(),gen_random_uuid()],
 1,2,repeat('0',32),'b2000000-0000-4000-8000-000000000001');
INSERT INTO public.attendance_payroll_handoff_periods(id,batch_id,period_id,period_version,period_start,period_end,
 period_status,total_amount,currency_code,impact_count,period_decision_id,period_approved_by,period_approved_at)
VALUES ('b2000000-0000-4000-8000-000000000044','b2000000-0000-4000-8000-000000000043','b2000000-0000-4000-8000-000000000041',
 1,'2025-01-01','2025-01-10','calculated',0.030,'IQD',2,'b2000000-0000-4000-8000-000000000042',
 'b2000000-0000-4000-8000-000000000002',now());
INSERT INTO public.attendance_payroll_handoff_items(batch_id,period_id,period_version,period_start,period_end,period_decision_id,
 period_approved_by,period_approved_at,impact_id,calculation_run_id,employee_id,employee_number,attendance_date,event_type,
 proposed_amount,currency_code,policy_version_id,policy_decision_id,policy_approved_by,policy_approved_at,
 impact_decision_id,impact_approved_by,impact_approved_at,source_mode,source_snapshot)
SELECT 'b2000000-0000-4000-8000-000000000043','b2000000-0000-4000-8000-000000000041',1,'2025-01-01','2025-01-10',
 'b2000000-0000-4000-8000-000000000042','b2000000-0000-4000-8000-000000000002',now(),gen_random_uuid(),gen_random_uuid(),
 'b2000000-0000-4000-8000-000000000031','SYN-PAY-001',DATE '2025-01-01'+i,'synthetic-unpaid',i*0.01,'IQD',
 gen_random_uuid(),gen_random_uuid(),'b2000000-0000-4000-8000-000000000002',now(),gen_random_uuid(),
 'b2000000-0000-4000-8000-000000000002',now(),'manual','{}'
FROM generate_series(1,2) i;
INSERT INTO public.attendance_daily_records(id,employee_id,attendance_date,version,attendance_status,
  policy_setting_id,approval_required,created_by)
 SELECT 'b2000000-0000-4000-8000-000000000047','b2000000-0000-4000-8000-000000000031',DATE '2025-01-02',
  1,'synthetic-absence',id,false,'b2000000-0000-4000-8000-000000000001'
 FROM public.institutional_policy_settings WHERE setting_key='attendance.options';
SET LOCAL session_replication_role=origin;

DO $$
BEGIN
 IF has_table_privilege('authenticated','public.payroll_run_results','SELECT')
    OR has_table_privilege('authenticated','public.payroll_runs','UPDATE')
    OR has_function_privilege('anon','public.payroll_workspace(uuid,uuid)','EXECUTE')
    OR has_function_privilege('authenticated','private.payroll_execute(uuid,text,jsonb)','EXECUTE') THEN
   RAISE EXCEPTION 'Payroll granted direct table access or unauthorized RPC access';
 END IF;
END $$;

SET LOCAL ROLE authenticated;
DO $$
DECLARE
 a uuid:='b2000000-0000-4000-8000-000000000001'; b uuid:='b2000000-0000-4000-8000-000000000002';
 c uuid:='b2000000-0000-4000-8000-000000000003'; d uuid:='b2000000-0000-4000-8000-000000000004';
 u uuid:='b2000000-0000-4000-8000-000000000011'; v uuid:='b2000000-0000-4000-8000-000000000012';
 h uuid:='b2000000-0000-4000-8000-000000000021'; e uuid:='b2000000-0000-4000-8000-000000000031';
 e2 uuid:='b2000000-0000-4000-8000-000000000032'; p uuid; p2 uuid; z uuid; r uuid; probe_run uuid; probe_input uuid; probe_kind text; attendance_correction uuid; separation uuid; adjustment uuid; entry uuid; efx jsonb; inp uuid; dud uuid; g uuid; m uuid; loan uuid; installment uuid; cfg jsonb; token uuid; id_ uuid; result jsonb; batch uuid:='b2000000-0000-4000-8000-000000000043';
BEGIN
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 PERFORM public.payroll_workspace(NULL,NULL);
 -- Approve the future separation before calculating the older run via ordinary database permissions.
 INSERT INTO public.hr_employee_separations(employee_id,separation_type,separation_reason,proposed_separation_date,resulting_employment_status)
  VALUES(e,'synthetic-type','synthetic-reason',DATE '2025-01-10','synthetic-separated') RETURNING id INTO separation;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 INSERT INTO public.hr_employee_separation_decisions(separation_id,decision) VALUES(separation,'approved');
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 INSERT INTO public.hr_employee_separations(employee_id,separation_type,separation_reason,proposed_separation_date,resulting_employment_status)
  VALUES(e2,'synthetic-type','synthetic-reason',DATE '2085-01-01','synthetic-separated') RETURNING id INTO separation;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 INSERT INTO public.hr_employee_separation_decisions(separation_id,decision) VALUES(separation,'approved');
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 BEGIN
  PERFORM public.payroll_workflow(u,'open_period',jsonb_build_object('request_id',gen_random_uuid()));
  RAISE EXCEPTION 'Unscoped payroll workflow succeeded';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM public.payroll_workflow(u,'request_scope_grant',jsonb_build_object('request_id',gen_random_uuid(),'user_id',a));
  RAISE EXCEPTION 'Self payroll scope grant succeeded';
 EXCEPTION WHEN check_violation THEN NULL; END;

 FOR id_ IN SELECT unnest(ARRAY[a,b,c]) LOOP
  -- The subject may never participate in either stage of approval.
  PERFORM set_config('request.jwt.claim.sub',CASE WHEN id_=a THEN b::text ELSE a::text END,true);
  g:=(public.payroll_workflow(u,'request_scope_grant',jsonb_build_object('request_id',gen_random_uuid(),'user_id',id_))->>'id')::uuid;
  PERFORM set_config('request.jwt.claim.sub',CASE WHEN id_=c THEN b::text ELSE d::text END,true);
  PERFORM public.payroll_workflow(u,'approve_scope_grant',jsonb_build_object('request_id',gen_random_uuid(),'grant_id',g));
 END LOOP;

 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 m:=(public.payroll_workflow(u,'request_unit_mapping',jsonb_build_object('request_id',gen_random_uuid(),'hr_unit_id',h))->>'id')::uuid;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 PERFORM public.payroll_workflow(u,'approve_unit_mapping',jsonb_build_object('request_id',gen_random_uuid(),'mapping_id',m));
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 token:=gen_random_uuid();
 cfg:=jsonb_build_object('request_id',token,'name','Synthetic Payroll Cycle','starts_on','2025-01-01','ends_on','2025-01-10');
 p:=(public.payroll_workflow(u,'open_period',cfg)->>'id')::uuid;
 IF (public.payroll_workflow(u,'open_period',cfg)->>'id')::uuid<>p THEN RAISE EXCEPTION 'Idempotent open failed'; END IF;
 BEGIN
  PERFORM public.payroll_workflow(u,'open_period',cfg||'{"name":"Different request"}'::jsonb);
  RAISE EXCEPTION 'Idempotency key accepted a different request';
 EXCEPTION WHEN unique_violation THEN NULL; END;
 BEGIN
  PERFORM public.payroll_workspace(v,p);
  RAISE EXCEPTION 'Cross-unit access exposed payroll';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 r:=(public.payroll_workflow(u,'create_run',jsonb_build_object('request_id',gen_random_uuid(),'period_id',p,'currency_code','IQD','kind','regular'))->>'id')::uuid;
 BEGIN
  PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
  RAISE EXCEPTION 'Calculated unconfigured payroll';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_policy_missing' THEN RAISE; END IF; END;

 cfg:='{"rounding_scale":2,"rounding_method":"half_up","proration":"calendar_days","attendance":"required","attendance_required_run_kinds":["regular","supplementary","final"],"allow_recovery":true,
 "employment_types":["synthetic-type"],"employment_statuses":["synthetic-eligible"],"contract_required":false,"contract_statuses":[],
 "base_component_code":"BASE","components":[
 {"code":"BASE","label":"Synthetic base","kind":"earning","method":"fixed"},
 {"code":"DEDUCT","label":"Synthetic deduction","kind":"deduction","method":"rate_base","rate":"0.10"},
 {"code":"EXTRA","label":"Synthetic bonus","kind":"earning","method":"entered"},
 {"code":"UNPAID","label":"Synthetic absence","kind":"deduction","method":"attendance","event_type":"synthetic-unpaid"},
 {"code":"RECOVERY","label":"Synthetic recovery","kind":"deduction","method":"recovery"},
 {"code":"EMPLOYER","label":"Synthetic contribution","kind":"employer_contribution","method":"progressive",
   "brackets":[{"up_to":"20","rate":"0.02"},{"up_to":null,"rate":"0.03"}]}
 ]}'::jsonb;
 BEGIN
  z:=(public.payroll_workflow(u,'draft_policy',jsonb_build_object('request_id',gen_random_uuid(),'effective_from','2025-01-01',
       'currency_code','IQD','configuration',cfg-'attendance_required_run_kinds'))->>'id')::uuid;
  PERFORM set_config('request.jwt.claim.sub',b::text,true);
  PERFORM public.payroll_workflow(u,'approve_policy',jsonb_build_object('request_id',gen_random_uuid(),'policy_id',z));
  RAISE EXCEPTION 'Attendance-required policy without a lineage scope could be approved';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_attendance_scope_required' THEN RAISE; END IF; END;
 z:=(public.payroll_workflow(u,'draft_policy',jsonb_build_object('request_id',gen_random_uuid(),'effective_from','2025-01-01',
       'currency_code','IQD','configuration',jsonb_set(cfg,'{rounding_scale}','3')))->>'id')::uuid;
 BEGIN
   PERFORM public.payroll_workflow(u,'approve_policy',jsonb_build_object('request_id',gen_random_uuid(),'policy_id',z));
   RAISE EXCEPTION 'Self approval of payroll policy succeeded';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_independent_actor_required' THEN RAISE; END IF; END;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 PERFORM public.payroll_workflow(u,'approve_policy',jsonb_build_object('request_id',gen_random_uuid(),'policy_id',z));

 FOR result IN SELECT value FROM jsonb_array_elements('[{"effective_from":"2025-01-01","amount":"33.33"},{"effective_from":"2025-01-06","amount":"66.66"}]'::jsonb) LOOP
   PERFORM set_config('request.jwt.claim.sub',a::text,true);
   z:=(public.payroll_workflow(u,'draft_compensation',jsonb_build_object('request_id',gen_random_uuid(),'employee_id',e,
        'currency_code','IQD','effective_from',result->>'effective_from','grade','synthetic-grade',
        'components',jsonb_build_array(jsonb_build_object('code','BASE','amount',result->>'amount'))))->>'id')::uuid;
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   PERFORM public.payroll_workflow(u,'approve_compensation',jsonb_build_object('request_id',gen_random_uuid(),'compensation_id',z));
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 z:=(public.payroll_workflow(u,'draft_compensation',jsonb_build_object('request_id',gen_random_uuid(),'employee_id',e2,
    'currency_code','IQD','effective_from','2025-01-01','grade','synthetic-grade',
    'components','[{"code":"BASE","amount":"10.00"}]'::jsonb))->>'id')::uuid;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 PERFORM public.payroll_workflow(u,'approve_compensation',jsonb_build_object('request_id',gen_random_uuid(),'compensation_id',z));
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 inp:=(public.payroll_workflow(u,'add_input',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'employee_id',e,
   'component_code','EXTRA','effective_on','2025-01-02','amount','0.11','reference','SYN-PAYROLL-INPUT-A'))->>'id')::uuid;
 BEGIN
   PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
   RAISE EXCEPTION 'Payroll used unapproved manual input';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_inputs_unapproved' THEN RAISE; END IF; END;
 dud:=(public.payroll_workflow(u,'add_input',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'employee_id',e,
   'component_code','EXTRA','effective_on','2025-01-02','amount','900.00','reference','SYN-PAYROLL-ERRONEOUS-INPUT'))->>'id')::uuid;
 loan:=(public.payroll_workflow(u,'draft_recovery_plan',jsonb_build_object('request_id',gen_random_uuid(),'employee_id',e,'currency_code','IQD',
  'kind','advance','originated_on','2025-01-01','origination_reference','SYN-PAYROLL-ADVANCE','principal','1.20','component_code','RECOVERY',
  'installments','[{"due_on":"2025-01-08","amount":"0.20"},{"due_on":"2025-01-15","amount":"1.00"}]'::jsonb))->>'id')::uuid;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 PERFORM public.payroll_workflow(u,'approve_recovery_plan',jsonb_build_object('request_id',gen_random_uuid(),'recovery_plan_id',loan));
 PERFORM public.payroll_workflow(u,'void_input',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'input_id',dud,'reason','Incorrect synthetic entry'));
 PERFORM public.payroll_workflow(u,'approve_input',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'input_id',inp));
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 BEGIN
   PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
   RAISE EXCEPTION 'Required Attendance coverage did not block calculation';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_attendance_unready' THEN RAISE; END IF; END;
 FOREACH probe_kind IN ARRAY ARRAY['supplementary','final'] LOOP
  BEGIN
   probe_run:=(public.payroll_workflow(u,'create_run',jsonb_build_object('request_id',gen_random_uuid(),'period_id',p,'currency_code','IQD','kind',probe_kind))->>'id')::uuid;
   probe_input:=(public.payroll_workflow(u,'add_input',jsonb_build_object('request_id',gen_random_uuid(),'run_id',probe_run,'employee_id',e,
    'component_code','EXTRA','effective_on','2025-01-02','amount','9.01','reference','SYN-PAYROLL-SCOPE'))->>'id')::uuid;
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   PERFORM public.payroll_workflow(u,'approve_input',jsonb_build_object('request_id',gen_random_uuid(),'run_id',probe_run,'input_id',probe_input));
   PERFORM set_config('request.jwt.claim.sub',a::text,true);
   BEGIN
    PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',probe_run));
    RAISE EXCEPTION 'Explicitly scoped required attendance did not block % Payroll',probe_kind;
   EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_attendance_unready' THEN RAISE; END IF; END;
   PERFORM public.payroll_workflow(u,'attach_attendance',jsonb_build_object('request_id',gen_random_uuid(),'run_id',probe_run,'batch_id',batch));
   PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',probe_run));
   RAISE EXCEPTION SQLSTATE 'P9998';
  EXCEPTION WHEN SQLSTATE 'P9998' THEN NULL; END;
 END LOOP;
 PERFORM public.payroll_workflow(u,'attach_attendance',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'batch_id',batch));
 installment:=(public.payroll_workspace(u,p)->'recovery_plans'->0->'installments'->0->>'id')::uuid;
 PERFORM public.payroll_workflow(u,'attach_recovery_installment',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'installment_id',installment));
 PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
 BEGIN
  PERFORM public.payroll_workflow(u,'submit_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
  RAISE EXCEPTION 'A calculation with an unbookable fractional amount entered the approval queue';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_finance_currency_precision' THEN RAISE; END IF; END;
 z:=(public.payroll_workflow(u,'draft_policy',jsonb_build_object('request_id',gen_random_uuid(),'effective_from','2025-01-01',
       'currency_code','IQD','configuration',cfg))->>'id')::uuid;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 PERFORM public.payroll_workflow(u,'approve_policy',jsonb_build_object('request_id',gen_random_uuid(),'policy_id',z));
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
 result:=public.payroll_workspace(u,p)->'results'->0;
 IF result IS NULL OR (result->>'gross_pay')::numeric<>50.11 OR (result->>'deductions')::numeric<>5.23
  OR (result->>'net_pay')::numeric<>44.88 OR (result->>'employer_contributions')::numeric<>1.13
  OR jsonb_typeof(result->'net_pay')<>'string' OR jsonb_array_length(result->'lines')<>10 THEN
  RAISE EXCEPTION 'Payroll result failed exact arithmetic or effective-date provenance: %',result;
 END IF;
 result:=public.payroll_workspace(u,p);
 IF jsonb_array_length(result->'results')<>2 OR jsonb_array_length(result->'attendance_no_impact')<>1
  OR result->'attendance_no_impact'->0->>'employee_id' IS DISTINCT FROM e2::text
  OR EXISTS (SELECT 1 FROM jsonb_array_elements(result->'results'->1->'lines') ln WHERE ln->>'component_code'='UNPAID') THEN
   RAISE EXCEPTION 'Payroll did not preserve approved no-impact Attendance without creating a deduction';
 END IF;
 PERFORM public.payroll_workflow(u,'submit_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
 BEGIN
   PERFORM public.payroll_workflow(u,'approve_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
   RAISE EXCEPTION 'Self approval of payroll run succeeded';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_independent_actor_required' THEN RAISE; END IF; END;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 PERFORM public.payroll_workflow(u,'approve_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
 BEGIN
  PERFORM public.payroll_workflow(u,'return_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'reason','Synthetic remediation'));
  RAISE EXCEPTION 'Prior approver alone returned their own approved run';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_independent_actor_required' THEN RAISE; END IF; END;
 PERFORM set_config('request.jwt.claim.sub',c::text,true);
 IF public.payroll_workflow(u,'return_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'reason','Synthetic remediation'))->>'status'<>'draft' THEN
  RAISE EXCEPTION 'An independent approver could not return the approved run for recalculation';
 END IF;
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
 PERFORM public.payroll_workflow(u,'submit_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 PERFORM public.payroll_workflow(u,'approve_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
   PERFORM public.payroll_workflow(u,'finalize_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
   result:=public.payroll_export_document(u,p,r,'csv',NULL);
   IF jsonb_array_length(result->'results')<1 OR result->'runs'->0->>'id'<>r::text THEN RAISE EXCEPTION 'Incorrect scoped CSV snapshot'; END IF;
   result:=public.payroll_export_document(u,p,r,'print',e);
   IF jsonb_array_length(result->'results')<>1 OR result->'results'->0->>'employee_id'<>e::text
      OR jsonb_array_length(result->'results'->0->'lines')<1 THEN RAISE EXCEPTION 'Incorrect individual payslip snapshot'; END IF;
   PERFORM set_config('request.jwt.claim.sub',d::text,true);
   BEGIN
    PERFORM public.payroll_export_document(u,p,r,'csv',NULL);
    RAISE EXCEPTION 'Unscoped payroll export succeeded';
   EXCEPTION WHEN insufficient_privilege THEN NULL; END;
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   BEGIN
    PERFORM public.payroll_export_document(u,p,r,'print',gen_random_uuid());
    RAISE EXCEPTION 'Missing employee export succeeded';
   EXCEPTION WHEN no_data_found THEN NULL; END;
   result:=public.payroll_history_page(u,p,0,100);
   IF (SELECT count(*) FROM jsonb_array_elements(result->'rows') x WHERE x->>'action' IN ('export_print','export_csv') AND x->>'reference'=r::text)<>2 THEN
    RAISE EXCEPTION 'Payroll history omitted audited exports';
   END IF;
   IF jsonb_array_length(public.payroll_history_page(u,p,0,1)->'rows')<>1 OR
      public.payroll_history_page(u,p,0,1)->>'has_more'<>'true' OR
      public.payroll_history_page(u,p,0,1)->'rows'->0->>'id'=public.payroll_history_page(u,p,1,1)->'rows'->0->>'id' THEN
    RAISE EXCEPTION 'Payroll history page bounds failed';
   END IF;
   RESET ROLE;
   IF (SELECT count(*) FROM public.audit_logs WHERE module='payroll' AND action='export' AND record_id=r AND user_id=b)<>2
    OR EXISTS(SELECT 1 FROM public.audit_logs WHERE module='payroll' AND action='export' AND record_id=r AND (
      new_values - ARRAY['organizational_unit_id','period_id','format','employee_id']::text[] <> '{}'::jsonb
      OR new_values->>'period_id'<>p::text OR new_values->>'organizational_unit_id'<>u::text)) THEN
      RAISE EXCEPTION 'Payroll export audit was absent, excessive or incorrect';
   END IF;
   SET LOCAL ROLE authenticated;
   IF public.payroll_workspace(u,p)->'attendance_batches'->0->>'status' IS DISTINCT FROM 'accepted' THEN
     RAISE EXCEPTION 'Complete Attendance batch was not acknowledged';
   END IF;
   PERFORM set_config('request.jwt.claim.sub',a::text,true);
   SELECT value INTO efx FROM jsonb_array_elements(public.payroll_finance_workspace(r)->'events')
    WHERE value->>'kind'='payroll_accrual';
   entry:=public.generate_payroll_source_journal((efx->>'id')::uuid,NULL);
   IF (SELECT sum(debit) FROM public.journal_entry_lines WHERE journal_entry_id=entry)
      IS DISTINCT FROM (SELECT sum(credit) FROM public.journal_entry_lines WHERE journal_entry_id=entry) THEN
     RAISE EXCEPTION 'Accrual journal is unbalanced';
   END IF;
   UPDATE public.journal_entries SET status='submitted' WHERE id=entry;
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   UPDATE public.journal_entries SET status='posted' WHERE id=entry;
   PERFORM set_config('request.jwt.claim.sub',a::text,true);
   BEGIN
    z:=(public.payroll_workflow(u,'create_run',jsonb_build_object('request_id',gen_random_uuid(),'period_id',p,'currency_code','IQD','kind','supplementary'))->>'id')::uuid;
    PERFORM public.payroll_workflow(u,'attach_attendance',jsonb_build_object('request_id',gen_random_uuid(),'run_id',z,'batch_id',batch));
    RAISE EXCEPTION 'Duplicate Attendance handoff consumption was allowed';
   EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_attendance_unready' THEN RAISE; END IF; END;
   -- A correction approved after finalization invalidates the original handoff even if
   -- the register sessions have not changed (the corrected status is evidence).
   BEGIN
    PERFORM set_config('request.jwt.claim.sub',a::text,true);
    INSERT INTO public.attendance_daily_record_correction_requests(record_id,proposed_status,proposed_sessions,reason)
     VALUES('b2000000-0000-4000-8000-000000000047','synthetic-corrected','[]','Authorized synthetic correction')
     RETURNING id INTO attendance_correction;
    PERFORM set_config('request.jwt.claim.sub',b::text,true);
    INSERT INTO public.attendance_daily_record_correction_decisions(correction_request_id,decision)
     VALUES(attendance_correction,'approved');
    IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(public.payroll_workspace(u,p)->'exceptions') exc
      WHERE exc->>'run_id'=r::text AND exc->>'code'='payroll_attendance_replacement_required') THEN
     RAISE EXCEPTION 'Payroll did not report the stale consumed Attendance evidence';
    END IF;
    BEGIN
     PERFORM public.attendance_prepare_payroll_handoff(ARRAY['b2000000-0000-4000-8000-000000000041'::uuid],gen_random_uuid());
     RAISE EXCEPTION 'Outdated approved Attendance handoff was still exportable';
    EXCEPTION WHEN raise_exception THEN
     IF SQLERRM NOT LIKE 'Attendance period evidence changed.%' THEN RAISE; END IF;
    END;
    PERFORM set_config('request.jwt.claim.sub',c::text,true);
    BEGIN
     PERFORM public.payroll_workflow(u,'prepare_payment',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'reference','SYN-STALE'));
     RAISE EXCEPTION 'Payroll prepared a payment using stale Attendance evidence';
    EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_attendance_unready' THEN RAISE; END IF; END;
    -- Roll back the illustrative correction, then exercise the valid payment workflow.
    RAISE EXCEPTION SQLSTATE 'P9999';
   EXCEPTION WHEN SQLSTATE 'P9999' THEN NULL; END;
   PERFORM set_config('request.jwt.claim.sub',c::text,true);
   PERFORM public.payroll_workflow(u,'prepare_payment',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'reference','SYN-PAYROLL-PREPARED'));
   BEGIN
     PERFORM public.payroll_workflow(u,'authorize_payment',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
     RAISE EXCEPTION 'Self authorization of payment succeeded';
   EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_independent_actor_required' THEN RAISE; END IF; END;
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   PERFORM public.payroll_workflow(u,'authorize_payment',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
   PERFORM set_config('request.jwt.claim.sub',a::text,true);
   PERFORM public.payroll_workflow(u,'confirm_settlement',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'reference','SYN-PAYROLL-SETTLED'));
   IF public.payroll_workspace(u,p)->'recovery_plans'->0->'installments'->0->>'status' IS DISTINCT FROM 'recovered'
     THEN RAISE EXCEPTION 'Settled advance installment did not reconcile as recovered'; END IF;
   SELECT value INTO efx FROM jsonb_array_elements(public.payroll_finance_workspace(r)->'events')
    WHERE value->>'kind'='payroll_settlement';
   entry:=public.generate_payroll_source_journal((efx->>'id')::uuid,NULL);
   UPDATE public.journal_entries SET status='submitted' WHERE id=entry;
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   BEGIN
    PERFORM public.payroll_workflow(u,'reconcile_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'reference','SYN-PENDING-POSTING'));
    RAISE EXCEPTION 'Payroll reconciled an unposted source journal';
   EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_finance_posted_required' THEN RAISE; END IF; END;
   UPDATE public.journal_entries SET status='posted' WHERE id=entry;
   PERFORM public.payroll_workflow(u,'reconcile_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'reference','SYN-PAYROLL-RECONCILED'));
   PERFORM set_config('request.jwt.claim.sub',a::text,true);
   p2:=(public.payroll_workflow(u,'open_period',jsonb_build_object('request_id',gen_random_uuid(),'name','Synthetic later period',
       'starts_on','2025-01-11','ends_on','2025-01-20'))->>'id')::uuid;
   z:=(public.payroll_workflow(u,'create_run',jsonb_build_object('request_id',gen_random_uuid(),'period_id',p2,
       'currency_code','IQD','kind','supplementary'))->>'id')::uuid;
   PERFORM public.payroll_workflow(u,'add_input',jsonb_build_object('request_id',gen_random_uuid(),'run_id',z,'employee_id',e,
       'component_code','EXTRA','effective_on','2025-01-12','amount','0.22','reference','SYN-PAYROLL-RETRO',
       'historical_period_id',p));
   IF public.payroll_workspace(u,p2)->'inputs'->0->>'historical_period_id' IS DISTINCT FROM p::text THEN
     RAISE EXCEPTION 'Retroactive adjustment lost original pay-period evidence'; END IF;
   PERFORM set_config('request.jwt.claim.sub',c::text,true);
   PERFORM public.payroll_workflow(u,'request_reversal',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'reason','Synthetic correction'));
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   PERFORM public.payroll_workflow(u,'reverse_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'reference','SYN-PAYROLL-RETURN'));
   FOR efx IN SELECT value FROM jsonb_array_elements(public.payroll_finance_workspace(r)->'events')
       WHERE value->>'kind' IN ('payroll_accrual_reversal','payroll_settlement_reversal') LOOP
    PERFORM set_config('request.jwt.claim.sub',a::text,true);
    entry:=public.generate_payroll_source_journal((efx->>'id')::uuid,NULL);
    UPDATE public.journal_entries SET status='submitted' WHERE id=entry;
    PERFORM set_config('request.jwt.claim.sub',b::text,true);
    UPDATE public.journal_entries SET status='posted' WHERE id=entry;
   END LOOP;
   PERFORM set_config('request.jwt.claim.sub',a::text,true);
   adjustment:=(public.payroll_workflow(u,'create_run',jsonb_build_object('request_id',gen_random_uuid(),'period_id',p,
      'currency_code','IQD','kind','correction','replaces_run_id',r))->>'id')::uuid;
   PERFORM public.payroll_workflow(u,'attach_attendance',jsonb_build_object('request_id',gen_random_uuid(),'run_id',adjustment,'batch_id',batch));
   PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',adjustment));
   PERFORM public.payroll_workflow(u,'submit_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',adjustment));
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   PERFORM public.payroll_workflow(u,'approve_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',adjustment));
   PERFORM public.payroll_workflow(u,'finalize_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',adjustment));
   PERFORM set_config('request.jwt.claim.sub',c::text,true);
   PERFORM public.payroll_workflow(u,'request_cancel_payment',jsonb_build_object('request_id',gen_random_uuid(),'run_id',adjustment,'reason','Synthetic run superseded'));
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   PERFORM public.payroll_workflow(u,'cancel_payment',jsonb_build_object('request_id',gen_random_uuid(),'run_id',adjustment,'reference','SYN-PAYROLL-CANCEL'));

   PERFORM public.payroll_workflow(u,'close_period',jsonb_build_object('request_id',gen_random_uuid(),'period_id',p,'reason','Synthetic closing review'));
   BEGIN
     PERFORM public.payroll_workflow(u,'create_run',jsonb_build_object('request_id',gen_random_uuid(),'period_id',p,'currency_code','IQD','kind','supplementary'));
     RAISE EXCEPTION 'Payroll accepted a run in a closed period';
   EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_transition_invalid' THEN RAISE; END IF; END;

END $$;
RESET ROLE;
ROLLBACK;
