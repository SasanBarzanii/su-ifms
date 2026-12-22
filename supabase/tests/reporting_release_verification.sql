BEGIN;

INSERT INTO auth.users(id,aud,role,email,raw_user_meta_data)
VALUES ('b3000000-0000-4000-8000-000000000001','authenticated','authenticated','report-maker@example.invalid','{"full_name":"Synthetic report operator","preferred_language":" KU "}'),
       ('b3000000-0000-4000-8000-000000000002','authenticated','authenticated','report-checker@example.invalid','{"preferred_language":"unsupported"}'),
       ('b3000000-0000-4000-8000-000000000003','authenticated','authenticated','report-outsider@example.invalid','{}');

DO $$
BEGIN
 IF has_function_privilege('anon','public.handle_new_user()','EXECUTE')
 OR has_function_privilege('authenticated','public.handle_new_user()','EXECUTE')
 OR has_function_privilege('service_role','public.handle_new_user()','EXECUTE')
 OR has_function_privilege('anon','public.get_dashboard_accounting_summary(date,date)','EXECUTE') THEN
  RAISE EXCEPTION 'Provisioning and dashboard RPC privileges are unsafe';
 END IF;
 IF (SELECT preferred_language FROM public.profiles WHERE user_id='b3000000-0000-4000-8000-000000000001') IS DISTINCT FROM 'ku'
 OR (SELECT preferred_language FROM public.profiles WHERE user_id='b3000000-0000-4000-8000-000000000002') IS DISTINCT FROM 'en' THEN
  RAISE EXCEPTION 'The auth trigger must provision profiles and normalize locale metadata';
 END IF;
END $$;

INSERT INTO public.permissions(module,action,description) VALUES
 ('dashboard','view','Read dashboard'),('accounting','view','Synthetic ledger read'),
 ('accounting','create','Synthetic journal creation'),('accounting','edit','Synthetic journal editing'),
 ('accounting','approve','Synthetic journal approvals') ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES ('synthetic-report-maker','Reporting test only'),('synthetic-report-checker','Reporting test only'),('synthetic-report-outsider','Reporting test only');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE (r.name='synthetic-report-maker' AND (p.module,p.action) IN (('dashboard','view'),('reports','view'),('reports','view_accounting'),('accounting','view'),('accounting','create'),('accounting','edit')))
   OR (r.name='synthetic-report-checker' AND (p.module,p.action) IN (('dashboard','view'),('reports','view'),('reports','view_accounting'),('reports','export_accounting'),('accounting','view'),('accounting','approve')))
   OR (r.name='synthetic-report-outsider' AND (p.module,p.action) IN (('dashboard','view'),('reports','view')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT CASE r.name WHEN 'synthetic-report-maker' THEN 'b3000000-0000-4000-8000-000000000001'::uuid
       WHEN 'synthetic-report-checker' THEN 'b3000000-0000-4000-8000-000000000002'::uuid
       ELSE 'b3000000-0000-4000-8000-000000000003'::uuid END,r.id
FROM public.roles r WHERE r.name IN ('synthetic-report-maker','synthetic-report-checker','synthetic-report-outsider');

INSERT INTO public.accounting_periods(id,period_name,financial_year,period_type,start_date,end_date,status)
 VALUES ('b3000000-0000-4000-8000-000000000011','Synthetic Reporting Period','SYN-REPORT','monthly','2025-02-01','2025-02-28','open');
INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active)
 VALUES ('b3000000-0000-4000-8000-000000000021','SYN-REPORT-A','Synthetic cash','asset','debit',true,true),
        ('b3000000-0000-4000-8000-000000000022','SYN-REPORT-R','Synthetic revenue','revenue','credit',true,true),
        ('b3000000-0000-4000-8000-000000000023','SYN-REPORT-E','Synthetic expense','expense','debit',true,true);

DO $$
BEGIN
 BEGIN
  INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
  VALUES('reports.other_income','Accounting','Test bad mapping','{"account_ids":[]}','json','2025-02-01',1,'active',
    'b3000000-0000-4000-8000-000000000001','b3000000-0000-4000-8000-000000000002',now(),'TEST-BLANK-POLICY');
  RAISE EXCEPTION 'Blank other-income mapping became active';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'report_other_income_policy_required' THEN RAISE; END IF; END;
 INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
 VALUES('reports.other_income','Accounting','Synthetic approved mapping','{"account_ids":["b3000000-0000-4000-8000-000000000022"]}','json','2025-02-01',1,'active',
  'b3000000-0000-4000-8000-000000000001','b3000000-0000-4000-8000-000000000002',now(),'TEST-APPROVED-MAPPING');
END $$;

SET LOCAL ROLE authenticated;
DO $$
DECLARE
 maker uuid:='b3000000-0000-4000-8000-000000000001'; checker uuid:='b3000000-0000-4000-8000-000000000002';
 outsider uuid:='b3000000-0000-4000-8000-000000000003'; pp uuid:='b3000000-0000-4000-8000-000000000011';
 cash uuid:='b3000000-0000-4000-8000-000000000021'; rev uuid:='b3000000-0000-4000-8000-000000000022';
 expense uuid:='b3000000-0000-4000-8000-000000000023'; j1 uuid;j2 uuid;j3 uuid;s jsonb;r jsonb;request_id uuid;
BEGIN
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 j1:=(public.create_journal_entry('2025-02-10','Synthetic receipt','R1',pp,
   jsonb_build_array(jsonb_build_object('account_id',cash,'debit','1000.15'),jsonb_build_object('account_id',rev,'credit','1000.15')),gen_random_uuid())->>'journal_entry_id')::uuid;
 j2:=(public.create_journal_entry('2025-02-11','Synthetic expenditure','R2',pp,
   jsonb_build_array(jsonb_build_object('account_id',expense,'debit','0.07'),jsonb_build_object('account_id',cash,'credit','0.07')),gen_random_uuid())->>'journal_entry_id')::uuid;
 j3:=(public.create_journal_entry('2025-02-12','Synthetic pending receipt','R3',pp,
   jsonb_build_array(jsonb_build_object('account_id',cash,'debit','500.00'),jsonb_build_object('account_id',rev,'credit','500.00')),gen_random_uuid())->>'journal_entry_id')::uuid;
 UPDATE public.journal_entries SET status='submitted' WHERE id IN(j1,j2,j3);
 BEGIN
  PERFORM public.record_financial_report_request('financial-04-trial-movement','csv','{}');
  RAISE EXCEPTION 'A viewing-only report operator exported a register';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub', checker::text,true);
 UPDATE public.journal_entries SET status='posted' WHERE id IN(j1,j2);
 s:=public.get_dashboard_accounting_summary('2025-02-01','2025-02-28');
 IF (s->>'revenue')::numeric IS DISTINCT FROM 1000.15 OR (s->>'expenses')::numeric IS DISTINCT FROM 0.07
 OR (s->>'debit')::numeric IS DISTINCT FROM 1000.22 OR s->>'debit' IS DISTINCT FROM s->>'credit'
 OR (s->>'posted_journals')::integer IS DISTINCT FROM 2 OR (s->>'submitted_journals')::integer IS DISTINCT FROM 1
 OR jsonb_array_length(s->'months')<>1 THEN RAISE EXCEPTION 'Dashboard totals do not reconcile to posted journals and submitted queue: %',s; END IF;
 r:=public.get_financial_report_page(4,'{"start_date":"2025-02-01","end_date":"2025-02-28"}',100,0);
 IF (r->>'count')::integer IS DISTINCT FROM 3 OR r->'totals'->>'debit' IS DISTINCT FROM s->>'debit'
  THEN RAISE EXCEPTION 'Report register must reconcile to the dashboard on the same dates'; END IF;
 r:=public.get_operational_report_page(9,'{"start_date":"2025-02-11","end_date":"2025-02-28"}',100,0);
 IF NOT EXISTS(SELECT FROM jsonb_array_elements(r->'rows') e
    WHERE e->>'account_code'='SYN-REPORT-A' AND (e->>'opening_balance')::numeric=1000.15 AND (e->>'closing_balance')::numeric=1000.08)
  THEN RAISE EXCEPTION 'New balance report failed to preserve recorded opening and closing movement'; END IF;
 BEGIN
  PERFORM public.get_operational_report_page(23,'{"start_date":"2025-01-31","end_date":"2025-02-28"}',100,0);
  RAISE EXCEPTION 'Other income claimed completeness across an unmapped date';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'report_other_income_policy_required' THEN RAISE; END IF; END;
 r:=public.get_operational_report_page(23,'{"start_date":"2025-02-01","end_date":"2025-02-28"}',100,0);
 IF (r->>'count')::int<>1 OR (r->'rows'->0->>'net_movement')::numeric<>1000.15 THEN
   RAISE EXCEPTION 'Other-income mapping did not reconcile to posted activity'; END IF;
 request_id:=public.record_financial_report_request('financial-04-trial-movement','csv','{"start_date":"2025-02-01","end_date":"2025-02-28"}');
 IF NOT EXISTS(SELECT FROM public.financial_report_run_requests WHERE id=request_id AND user_id=checker AND output_format='csv')
   THEN RAISE EXCEPTION 'Report export format was not recorded'; END IF;
 PERFORM set_config('request.jwt.claim.sub',outsider::text,true);
 BEGIN
  PERFORM public.get_dashboard_accounting_summary('2025-02-01','2025-02-28');
  RAISE EXCEPTION 'Dashboard-only role was allowed to see financial figures';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 BEGIN
  PERFORM public.get_financial_report_page(4,'{}',100,0);
  RAISE EXCEPTION 'Report catalogue role was allowed to see accounting report data';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $$;
RESET ROLE;
ROLLBACK;
