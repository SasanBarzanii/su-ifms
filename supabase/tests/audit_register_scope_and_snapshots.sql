\set ON_ERROR_STOP on
BEGIN;
SET LOCAL TIME ZONE 'Asia/Baghdad';
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('cccccccc-7700-4000-8000-000000000001','authenticated','authenticated','audit-global-only@example.invalid','','{}','{}',now(),now()),
 ('cccccccc-7700-4000-8000-000000000002','authenticated','authenticated','audit-detail@example.invalid','','{}','{}',now(),now());
INSERT INTO public.permissions(module,action,description) VALUES ('accounting','view','Synthetic account audit permission') ON CONFLICT(module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES ('audit-global-fixture','Synthetic'),('audit-details-fixture','Synthetic');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r,public.permissions p
WHERE (r.name IN ('audit-global-fixture','audit-details-fixture') AND p.module='audit' AND p.action='view')
 OR (r.name='audit-details-fixture' AND ((p.module='assets' AND p.action IN('view','view_audit')) OR (p.module='accounting' AND p.action='view')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'cccccccc-7700-4000-8000-000000000001'::uuid,id FROM public.roles WHERE name='audit-global-fixture'
UNION ALL
SELECT 'cccccccc-7700-4000-8000-000000000002'::uuid,id FROM public.roles WHERE name='audit-details-fixture';
INSERT INTO public.audit_logs(id,user_id,action,module,table_name,record_id,description,old_values,new_values,ip_address,created_at)
SELECT ('cccccccc-7799-4000-8000-'||lpad(i::text,12,'0'))::uuid,
 'cccccccc-7700-4000-8000-000000000002','SYN-AUDIT',
 CASE WHEN i<=110 THEN 'policy_settings' WHEN i=111 THEN 'reports' WHEN i=112 THEN 'payroll'
      WHEN i=113 THEN 'budget' WHEN i=114 THEN 'assets' ELSE 'accounting' END,
 CASE WHEN i=112 THEN 'payroll_command_log' WHEN i=113 THEN 'budget_source_events' WHEN i=114 THEN 'fixed_assets'
      WHEN i=115 THEN 'chart_of_accounts' ELSE 'institutional_policy_settings' END,
 'cccccccc-7700-4000-8000-000000000003',CASE WHEN i=1 THEN 'SYN audit oldest test' ELSE 'SYN audit register' END,
 '{"synthetic_snapshot":"preserved"}','{"synthetic_sensitive_amount":"500"}','192.0.2.5',
 CASE WHEN i=1 THEN TIMESTAMPTZ '2000-01-01 00:00:00+00' ELSE TIMESTAMPTZ '2000-01-02 00:00:00+00' END
 FROM generate_series(1,115) i;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','cccccccc-7700-4000-8000-000000000001',true);
DO $metadata$
DECLARE a jsonb; b jsonb; result jsonb;
BEGIN
 a:=public.audit_register_page('administration',0,50,'syn audit',NULL,NULL,NULL,NULL,NULL,NULL,NULL);
 b:=public.audit_register_page('administration',100,50,'SYN audit',NULL,NULL,NULL,NULL,NULL,NULL,NULL);
 IF (a->>'total')::integer<>110 OR jsonb_array_length(b->'records')<>10 OR b->'records'->9->>'description'<>'SYN audit oldest test' THEN
  RAISE EXCEPTION 'Administration paging or stable ordering failed';
 END IF;
 result:=public.audit_register_page('all',0,25,NULL,'policy_settings','SYN-AUDIT',NULL,NULL,NULL,'2000-01-01','2000-01-01');
 IF (result->>'total')::integer<>1 OR result->'records'->0->>'description'<>'SYN audit oldest test' THEN
  RAISE EXCEPTION 'UTC inclusive day filter failed';
 END IF;
 result:=public.audit_register_page('all',0,25,'cccccccc-7700-4000-8000-000000000003',NULL,NULL,NULL,NULL,NULL,NULL,NULL);
 IF (result->>'total')::integer<>115 OR NOT (result->'modules' ? 'reports' AND result->'modules' ? 'payroll') THEN
  RAISE EXCEPTION 'Full identifier search or complete modules failed';
 END IF;
 IF result::text LIKE '%synthetic_sensitive_amount%' OR result::text LIKE '%ip_address%'
 OR has_column_privilege(current_user,'public.audit_logs','new_values','SELECT')
 OR has_column_privilege(current_user,'public.audit_logs','old_values','SELECT')
 OR has_column_privilege(current_user,'public.audit_logs','ip_address','SELECT') THEN
  RAISE EXCEPTION 'Metadata register exposes restricted audit information';
 END IF;
 BEGIN
  PERFORM public.audit_record_snapshots('asset','cccccccc-7700-4000-8000-000000000003');
  RAISE EXCEPTION 'General audit permission incorrectly grants access to asset snapshots';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $metadata$;

SELECT set_config('request.jwt.claim.sub','cccccccc-7700-4000-8000-000000000002',true);
DO $details$
DECLARE detail jsonb;
BEGIN
 detail:=public.audit_record_snapshots('asset','cccccccc-7700-4000-8000-000000000003');
 IF jsonb_array_length(detail)<>1 OR detail->0->'old_values'->>'synthetic_snapshot'<>'preserved' THEN
  RAISE EXCEPTION 'Authorized asset snapshot or record boundaries are incorrect';
 END IF;
 detail:=public.audit_record_snapshots('account','cccccccc-7700-4000-8000-000000000003');
 IF jsonb_array_length(detail)<>1 OR detail->0->'old_values'->>'synthetic_snapshot'<>'preserved' THEN
  RAISE EXCEPTION 'Authorized account snapshot unavailable';
 END IF;
 BEGIN
  PERFORM public.audit_record_snapshots('payroll','cccccccc-7700-4000-8000-000000000003');
  RAISE EXCEPTION 'Global audit snapshot path must not open payroll or derived modules';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $details$;
RESET ROLE;
ROLLBACK;
