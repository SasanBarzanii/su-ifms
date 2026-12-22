BEGIN;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
SELECT ('b2000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'authenticated','authenticated',
 'synthetic-payroll-'||i||'@example.invalid','','{}','{}',now(),now()
FROM generate_series(1,4) i;

INSERT INTO public.roles(name,description) VALUES ('synthetic-payroll-workflow','Synthetic payroll roles');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p WHERE r.name='synthetic-payroll-workflow' AND p.module='payroll';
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
 'b2000000-0000-4000-8000-000000000031','SYN-PAY-001',DATE '2025-01-01'+i,'synthetic-unpaid',0.015,'IQD',
 gen_random_uuid(),gen_random_uuid(),'b2000000-0000-4000-8000-000000000002',now(),gen_random_uuid(),
 'b2000000-0000-4000-8000-000000000002',now(),'manual','{}'
FROM generate_series(1,2) i;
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
 p uuid; z uuid; r uuid; inp uuid; g uuid; m uuid; cfg jsonb; token uuid; id_ uuid; result jsonb; batch uuid:='b2000000-0000-4000-8000-000000000043';
BEGIN
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 PERFORM public.payroll_workspace(NULL,NULL);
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

 cfg:='{"rounding_scale":2,"rounding_method":"half_up","proration":"calendar_days","attendance":"required",
 "employment_types":["synthetic-type"],"employment_statuses":["synthetic-eligible"],"contract_required":false,"contract_statuses":[],
 "base_component_code":"BASE","components":[
 {"code":"BASE","label":"Synthetic base","kind":"earning","method":"fixed"},
 {"code":"DEDUCT","label":"Synthetic deduction","kind":"deduction","method":"rate_base","rate":"0.10"},
 {"code":"EXTRA","label":"Synthetic bonus","kind":"earning","method":"entered"},
 {"code":"UNPAID","label":"Synthetic absence","kind":"deduction","method":"attendance","event_type":"synthetic-unpaid"},
 {"code":"EMPLOYER","label":"Synthetic contribution","kind":"employer_contribution","method":"progressive",
   "brackets":[{"up_to":"20","rate":"0.02"},{"up_to":null,"rate":"0.03"}]}
 ]}'::jsonb;
 z:=(public.payroll_workflow(u,'draft_policy',jsonb_build_object('request_id',gen_random_uuid(),'effective_from','2025-01-01',
       'currency_code','IQD','configuration',cfg))->>'id')::uuid;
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
 inp:=(public.payroll_workflow(u,'add_input',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'employee_id',e,
   'component_code','EXTRA','effective_on','2025-01-02','amount','0.11','reference','SYN-PAYROLL-INPUT-A'))->>'id')::uuid;
 BEGIN
   PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
   RAISE EXCEPTION 'Payroll used unapproved manual input';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_inputs_unapproved' THEN RAISE; END IF; END;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 PERFORM public.payroll_workflow(u,'approve_input',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'input_id',inp));
 PERFORM set_config('request.jwt.claim.sub',a::text,true);
 BEGIN
   PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
   RAISE EXCEPTION 'Required Attendance coverage did not block calculation';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_attendance_unready' THEN RAISE; END IF; END;
 PERFORM public.payroll_workflow(u,'attach_attendance',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'batch_id',batch));
 PERFORM public.payroll_workflow(u,'calculate_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
 result:=public.payroll_workspace(u,p)->'results'->0;
 IF result IS NULL OR (result->>'gross_pay')::numeric<>50.11 OR (result->>'deductions')::numeric<>5.03
  OR (result->>'net_pay')::numeric<>45.08 OR (result->>'employer_contributions')::numeric<>1.13
  OR jsonb_typeof(result->'net_pay')<>'string' OR jsonb_array_length(result->'lines')<>9 THEN
  RAISE EXCEPTION 'Payroll result failed exact arithmetic or effective-date provenance: %',result;
 END IF;
 PERFORM public.payroll_workflow(u,'submit_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
 BEGIN
   PERFORM public.payroll_workflow(u,'approve_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
   RAISE EXCEPTION 'Self approval of payroll run succeeded';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_independent_actor_required' THEN RAISE; END IF; END;
 PERFORM set_config('request.jwt.claim.sub',b::text,true);
 PERFORM public.payroll_workflow(u,'approve_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
 -- In the full application, the independent finance regression covers finalization with finance mappings.
 IF NOT EXISTS(SELECT 1 FROM pg_trigger tg WHERE tg.tgrelid='public.payroll_runs'::regclass AND NOT tg.tgisinternal) THEN
   PERFORM public.payroll_workflow(u,'finalize_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r));
   IF public.payroll_workspace(u,p)->'attendance_batches'->0->>'status' IS DISTINCT FROM 'accepted' THEN
     RAISE EXCEPTION 'Complete Attendance batch was not acknowledged';
   END IF;
   PERFORM set_config('request.jwt.claim.sub',a::text,true);
   BEGIN
    z:=(public.payroll_workflow(u,'create_run',jsonb_build_object('request_id',gen_random_uuid(),'period_id',p,'currency_code','IQD','kind','supplementary'))->>'id')::uuid;
    PERFORM public.payroll_workflow(u,'attach_attendance',jsonb_build_object('request_id',gen_random_uuid(),'run_id',z,'batch_id',batch));
    RAISE EXCEPTION 'Duplicate Attendance handoff consumption was allowed';
   EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_attendance_unready' THEN RAISE; END IF; END;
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
   PERFORM set_config('request.jwt.claim.sub',b::text,true);
   PERFORM public.payroll_workflow(u,'reconcile_run',jsonb_build_object('request_id',gen_random_uuid(),'run_id',r,'reference','SYN-PAYROLL-RECONCILED'));
   PERFORM public.payroll_workflow(u,'close_period',jsonb_build_object('request_id',gen_random_uuid(),'period_id',p,'reason','Synthetic closing review'));
   BEGIN
     PERFORM public.payroll_workflow(u,'create_run',jsonb_build_object('request_id',gen_random_uuid(),'period_id',p,'currency_code','IQD','kind','supplementary'));
     RAISE EXCEPTION 'Payroll accepted a run in a closed period';
   EXCEPTION WHEN check_violation THEN IF SQLERRM<>'payroll_transition_invalid' THEN RAISE; END IF; END;
 END IF;
END $$;
RESET ROLE;
ROLLBACK;
