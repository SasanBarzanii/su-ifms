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
 ('accounting','approve','Synthetic journal approvals'),('accounting','reverse','Synthetic reversal'),('budget','view','Synthetic planned budget read'),
 ('audit','view','Synthetic audit read') ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES ('synthetic-report-maker','Reporting test only'),('synthetic-report-checker','Reporting test only'),('synthetic-report-outsider','Reporting test only');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE (r.name='synthetic-report-maker' AND (p.module,p.action) IN (('dashboard','view'),('reports','view'),('reports','view_accounting'),('accounting','view'),('accounting','create'),('accounting','edit'),('accounting','reverse')))
   OR (r.name='synthetic-report-checker' AND (p.module,p.action) IN (('dashboard','view'),('reports','view'),('reports','view_accounting'),('reports','export_accounting'),('reports','view_budget'),('reports','view_audit'),('accounting','view'),
      ('accounting','approve'),('budget','view'),('audit','view')))
   OR (r.name='synthetic-report-outsider' AND (p.module,p.action) IN (('dashboard','view'),('reports','view')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT CASE r.name WHEN 'synthetic-report-maker' THEN 'b3000000-0000-4000-8000-000000000001'::uuid
       WHEN 'synthetic-report-checker' THEN 'b3000000-0000-4000-8000-000000000002'::uuid
       ELSE 'b3000000-0000-4000-8000-000000000003'::uuid END,r.id
FROM public.roles r WHERE r.name IN ('synthetic-report-maker','synthetic-report-checker','synthetic-report-outsider');

INSERT INTO public.accounting_periods(id,period_name,financial_year,period_type,start_date,end_date,status)
 VALUES ('b3000000-0000-4000-8000-000000000011','Synthetic Reporting Period','2025','monthly','2025-02-01','2025-02-28','open');
INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active)
 VALUES ('b3000000-0000-4000-8000-000000000021','SYN-REPORT-A','Synthetic cash','asset','debit',true,true),
        ('b3000000-0000-4000-8000-000000000022','SYN-REPORT-R','Synthetic revenue','revenue','credit',true,true),
        ('b3000000-0000-4000-8000-000000000023','SYN-REPORT-E','Synthetic expense','expense','debit',true,true);

INSERT INTO public.budget_lines(financial_year,account_id,planned_amount,created_by)
 VALUES(2025,'b3000000-0000-4000-8000-000000000023',100.15,'b3000000-0000-4000-8000-000000000001'),
       (2024,'b3000000-0000-4000-8000-000000000023',234.56,'b3000000-0000-4000-8000-000000000001');

-- Synthetic historical data isolates report classification and UTC date boundaries.
INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,created_at)
SELECT 'b3000000-0000-4000-8000-000000000001',action,module,table_name,record_id::uuid,'Synthetic classification event',stamp::timestamptz
FROM (VALUES
 ('create','settings_users','roles','b3000000-0000-4000-8000-000000000031','2025-02-01T00:00:00Z'),
 ('update','settings_users','roles','b3000000-0000-4000-8000-000000000032','2025-02-11T00:00:00Z'),
 ('update_permissions','settings_users','role_permissions','b3000000-0000-4000-8000-000000000033','2025-02-15T07:00:00Z'),
 ('assign_role','settings_users','user_roles','b3000000-0000-4000-8000-000000000034','2025-02-28T23:59:59Z'),
 ('update','settings_users','profiles','b3000000-0000-4000-8000-000000000035','2025-02-18T00:00:00Z'),
 ('lock','accounting','accounting_periods','b3000000-0000-4000-8000-000000000036','2025-02-18T00:00:00Z'),
 ('update','tuition','tuition_payments','b3000000-0000-4000-8000-000000000037','2025-02-18T00:00:00Z'),
 ('assign_role','settings_users','user_roles','b3000000-0000-4000-8000-000000000038','2025-03-01T00:00:00Z')
) x(action,module,table_name,record_id,stamp);

DO $$
BEGIN
 BEGIN
  INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
  VALUES('reports.other_income','Accounting','Test bad mapping','{"account_ids":[]}','json','2025-02-01',1,'active',
    'b3000000-0000-4000-8000-000000000001','b3000000-0000-4000-8000-000000000002',now(),'TEST-BLANK-POLICY');
  RAISE EXCEPTION 'Blank other-income mapping became active';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'report_other_income_policy_required' THEN RAISE; END IF; END;
 INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
 VALUES('reports.other_income','Accounting','Synthetic approved mapping','{"account_ids":["B3000000-0000-4000-8000-000000000022"]}','json','2025-02-01',1,'active',
  'b3000000-0000-4000-8000-000000000001','b3000000-0000-4000-8000-000000000002',now(),'TEST-APPROVED-MAPPING');
END $$;

SET LOCAL ROLE authenticated;
DO $$
DECLARE
 maker uuid:='b3000000-0000-4000-8000-000000000001'; checker uuid:='b3000000-0000-4000-8000-000000000002';
 outsider uuid:='b3000000-0000-4000-8000-000000000003'; pp uuid:='b3000000-0000-4000-8000-000000000011';
 cash uuid:='b3000000-0000-4000-8000-000000000021'; rev uuid:='b3000000-0000-4000-8000-000000000022';
 expense uuid:='b3000000-0000-4000-8000-000000000023'; j1 uuid;j2 uuid;j3 uuid;s jsonb;r jsonb;request_id uuid;
 n integer; correction uuid; period jsonb:='{"start_date":"2025-02-01","end_date":"2025-02-28"}';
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
 -- Populated account, period and audit variants must reconcile, not just open.
 FOREACH n IN ARRAY ARRAY[1,4,10,11,12,24,30,31,56,57,58,59,61] LOOP
  r:=public.get_financial_report_page(n,period,100,0);
  IF NOT EXISTS (SELECT FROM jsonb_array_elements(r->'rows') x WHERE x->>'account_code'='SYN-REPORT-E' AND (x->>'net_movement')::numeric=0.07)
   THEN RAISE EXCEPTION 'Expense amount wrong for report %: %',n,r; END IF;
  IF n IN (24,30,31) THEN
   IF (r->>'count')::integer IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'Expense scope wrong for report %',n; END IF;
  ELSIF NOT EXISTS (SELECT FROM jsonb_array_elements(r->'rows') x WHERE x->>'account_code'='SYN-REPORT-R' AND (x->>'net_movement')::numeric=1000.15)
   THEN RAISE EXCEPTION 'Revenue amount wrong for report %: %',n,r;
  END IF;
  IF n IN (10,30,56,61) AND r->'rows'->0->>'period' IS DISTINCT FROM '2025-02' THEN RAISE EXCEPTION 'Monthly grouping wrong for %',n; END IF;
  IF n IN (11,31,58) AND r->'rows'->0->>'period' IS DISTINCT FROM '2025' THEN RAISE EXCEPTION 'Annual grouping wrong for %',n; END IF;
  IF n=57 AND r->'rows'->0->>'period' IS DISTINCT FROM '2025-Q1' THEN RAISE EXCEPTION 'Quarterly grouping wrong'; END IF;
 END LOOP;
 FOREACH n IN ARRAY ARRAY[5,6,8] LOOP
  r:=public.get_financial_report_page(n,period,100,0);
  IF (r->>'count')::integer IS DISTINCT FROM 4 OR (r->'totals'->>'debit')::numeric IS DISTINCT FROM 1000.22 OR
      (r->'totals'->>'credit')::numeric IS DISTINCT FROM 1000.22
   THEN RAISE EXCEPTION 'Ledger lines and totals wrong for report %: %',n,r; END IF;
 END LOOP;
 r:=public.get_financial_report_page(7,period,100,0);
 IF (r->>'count')::integer IS DISTINCT FROM 3 THEN RAISE EXCEPTION 'Journal register count wrong: %',r; END IF;
 r:=public.get_financial_report_page(13,period,100,0);
 IF (r->>'count')::integer IS DISTINCT FROM 1 OR r->'rows'->0->>'status' IS DISTINCT FROM 'submitted'
  THEN RAISE EXCEPTION 'Unposted journal report count/status wrong: %',r; END IF;
 r:=public.get_financial_report_page(14,period,100,0);
 IF (r->'rows'->0->>'posted_journals')::int IS DISTINCT FROM 2 OR (r->'rows'->0->>'pending_journals')::int IS DISTINCT FROM 1
  THEN RAISE EXCEPTION 'Accounting period report counts wrong: %',r; END IF;
 FOREACH n IN ARRAY ARRAY[33,36] LOOP
  r:=public.get_financial_report_page(n,'{"financial_year":"2025"}',1,0);
  IF (r->>'count')::integer IS DISTINCT FROM 1 OR (r->'rows'->0->>'posted_expense')::numeric IS DISTINCT FROM 0.07 OR
     (r->'totals'->>'planned')::numeric IS DISTINCT FROM 100.15 OR
     (r->'totals'->>'provisional_difference')::numeric IS DISTINCT FROM 100.08
   THEN RAISE EXCEPTION 'Provisional budget comparison does not reconcile: % %',n,r; END IF;
 END LOOP;
 FOREACH n IN ARRAY ARRAY[50,51,53,54,55] LOOP
  r:=public.get_financial_report_page(n,period,100,0);
  IF (r->>'count')::integer IS DISTINCT FROM
      (CASE n WHEN 51 THEN 2 WHEN 53 THEN 1 WHEN 54 THEN 4 ELSE 7 END)
   THEN RAISE EXCEPTION 'Audit categories or dates wrong for report %: %',n,r; END IF;
  IF n=54 AND NOT EXISTS (SELECT FROM jsonb_array_elements(r->'rows') a
    WHERE a->>'action'='update_permissions' AND a->>'table_name'='role_permissions')
   THEN RAISE EXCEPTION 'Recorded role permission update missing from report 54'; END IF;
 END LOOP;
 request_id:=public.record_financial_report_request('financial-04-trial-movement','csv','{"start_date":"2025-02-01","end_date":"2025-02-28"}');
 IF NOT EXISTS(SELECT FROM public.financial_report_run_requests WHERE id=request_id AND user_id=checker AND output_format='csv')
   THEN RAISE EXCEPTION 'Report export format was not recorded'; END IF;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 correction:=(public.create_journal_reversal(j1,'2025-02-19',pp,'Synthetic posted reversal report',gen_random_uuid())->>'journal_entry_id')::uuid;
 UPDATE public.journal_entries SET status='submitted' WHERE id=correction;
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 UPDATE public.journal_entries SET status='posted' WHERE id=correction;
 r:=public.get_financial_report_page(52,period,100,0);
 IF (r->>'count')::integer IS DISTINCT FROM 2 OR (r->'totals'->>'debit')::numeric IS DISTINCT FROM 1000.15
  OR (r->'totals'->>'credit')::numeric IS DISTINCT FROM 1000.15 OR NOT EXISTS(
   SELECT FROM jsonb_array_elements(r->'rows') a WHERE a->>'account_code'='SYN-REPORT-R'
   AND (a->>'debit')::numeric=1000.15 AND a->>'journal_status'='posted')
  THEN RAISE EXCEPTION 'The posted reversal report did not match the reversing journal: %',r; END IF;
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
