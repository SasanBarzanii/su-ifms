BEGIN;
INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at
) VALUES
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', 'authenticated', 'authenticated', 'r1-create@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc', 'authenticated', 'authenticated', 'r1-approve@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now()),
  ('dddddddd-dddd-4ddd-8ddd-dddddddddddd', 'authenticated', 'authenticated', 'r1-read@example.invalid', '', '{}'::jsonb, '{}'::jsonb, now(), now());

INSERT INTO public.permissions (module, action, description) VALUES
  ('accounting', 'view', 'Synthetic R1 test'),
  ('accounting', 'create', 'Synthetic R1 test'),
  ('accounting', 'edit', 'Synthetic R1 test'),
  ('accounting', 'approve', 'Synthetic R1 test'),
  ('accounting', 'reverse', 'Synthetic R1 test'),
  ('accounting', 'close_period', 'Synthetic R1 test'),
  ('accounting', 'reopen_period', 'Synthetic R1 test'),
  ('accounting', 'delete', 'Synthetic R1 test'),
  ('audit', 'view', 'Synthetic R1 test')
ON CONFLICT (module, action) DO NOTHING;
INSERT INTO public.roles (name, description) VALUES
  ('r1-create-test-role', 'Synthetic R1 test'),
  ('r1-approve-test-role', 'Synthetic R1 test'),
  ('r1-read-test-role', 'Synthetic R1 test');
INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r JOIN public.permissions p ON
  (r.name = 'r1-create-test-role' AND (p.module, p.action) IN (('accounting','view'),('accounting','create'),('accounting','edit'),('accounting','approve'),('accounting','delete'),('accounting','reverse'),('accounting','close_period'),('accounting','reopen_period'),('audit','view')))
  OR (r.name = 'r1-approve-test-role' AND (p.module, p.action) IN (('accounting','view'),('accounting','approve')))
  OR (r.name = 'r1-read-test-role' AND (p.module, p.action) = ('accounting','view'));
INSERT INTO public.user_roles (user_id, role_id)
SELECT u.id, r.id FROM (VALUES
  ('bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'::uuid, 'r1-create-test-role'::text),
  ('cccccccc-cccc-4ccc-8ccc-cccccccccccc'::uuid, 'r1-approve-test-role'::text),
  ('dddddddd-dddd-4ddd-8ddd-dddddddddddd'::uuid, 'r1-read-test-role'::text)
) fixture(user_id, role_name) JOIN public.roles r ON r.name = fixture.role_name
JOIN auth.users u ON u.id = fixture.user_id;

INSERT INTO public.chart_of_accounts (
  id, account_code, account_name, account_type, normal_balance, is_postable, is_active
) VALUES
  ('11111111-1111-4111-8111-111111111111', 'R1-TEST-DR', 'Synthetic debit account', 'asset', 'debit', true, true),
  ('22222222-2222-4222-8222-222222222222', 'R1-TEST-CR', 'Synthetic credit account', 'revenue', 'credit', true, true),
  ('33333333-3333-4333-8333-333333333333', 'R1-TEST-INACTIVE', 'Synthetic inactive account', 'asset', 'debit', true, false);
INSERT INTO public.accounting_periods (
  id, period_name, financial_year, period_type, start_date, end_date, status
) VALUES (
  'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee', 'R1 synthetic test period', 'R1-TEST', 'monthly',
  DATE '2026-01-01', DATE '2026-12-31', 'open'
);


SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',true);
DO $make$
DECLARE j uuid; l uuid;
BEGIN
 j:=public.create_journal_entry(DATE '2026-06-15','Synthetic audit pagination','SYN-AUDIT', 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',jsonb_build_array(
 jsonb_build_object('account_id','11111111-1111-4111-8111-111111111111','debit','10','credit','0'),
 jsonb_build_object('account_id','22222222-2222-4222-8222-222222222222','debit','0','credit','10')));
 SELECT id INTO l FROM public.journal_entry_lines WHERE journal_entry_id=j AND line_number=1;
 DELETE FROM public.journal_entry_lines WHERE id=l;
 PERFORM set_config('test.audit_journal',j::text,true);
 PERFORM set_config('test.audit_line',l::text,true);
END $make$;
RESET ROLE;
INSERT INTO public.audit_logs(action,module,table_name,record_id,description,created_at,old_values)
SELECT 'UPDATE','accounting','journal_entries',current_setting('test.audit_journal')::uuid,'Synthetic row '||i,'2026-12-01T00:00:00Z',jsonb_build_object('private','hidden') FROM generate_series(1,60) i;
INSERT INTO public.audit_logs(action,module,table_name,record_id,description,created_at)
SELECT 'UPDATE','accounting','accounting_periods','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee','Synthetic period '||i,'2026-12-01T00:00:00Z' FROM generate_series(1,60) i;
SET LOCAL ROLE authenticated;
DO $verify$
DECLARE p jsonb; q jsonb; c jsonb; allrows jsonb; j uuid:=current_setting('test.audit_journal')::uuid; l uuid:=current_setting('test.audit_line')::uuid;
BEGIN
 p:=public.accounting_record_audit_page('journal',j);
 IF jsonb_array_length(p->'records')<>50 OR p->'next_cursor'='null'::jsonb THEN RAISE EXCEPTION 'Journal first page incorrect';END IF;
 c:=p->'next_cursor';q:=public.accounting_record_audit_page('journal',j,(c->>'at')::timestamptz,(c->>'id')::uuid);
 allrows:=(p->'records')||(q->'records');
 IF q->'next_cursor'<>'null'::jsonb OR jsonb_array_length(allrows)<64 THEN RAISE EXCEPTION 'Journal pages incomplete';END IF;
 IF NOT EXISTS(SELECT FROM jsonb_array_elements(allrows) x WHERE x->>'action'='DELETE' AND x->>'record_id'=l::text) THEN RAISE EXCEPTION 'Deleted line evidence absent';END IF;
 IF allrows::text LIKE '%private%' OR allrows::text LIKE '%old_values%' THEN RAISE EXCEPTION 'Audit snapshots leaked';END IF;
 IF (SELECT count(DISTINCT x->>'description') FROM jsonb_array_elements(allrows) x WHERE x->>'description' LIKE 'Synthetic row %')<>60 THEN RAISE EXCEPTION 'Cursor duplicate or missing';END IF;
 p:=public.accounting_record_audit_page('period','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee');
 c:=p->'next_cursor';q:=public.accounting_record_audit_page('period','eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',(c->>'at')::timestamptz,(c->>'id')::uuid);
 IF jsonb_array_length(p->'records')<>50 OR jsonb_array_length(q->'records')<10 OR q->'next_cursor'<>'null'::jsonb THEN RAISE EXCEPTION 'Period pagination incomplete';END IF;
 PERFORM set_config('request.jwt.claim.sub','dddddddd-dddd-4ddd-8ddd-dddddddddddd',true);
 BEGIN PERFORM public.accounting_record_audit_page('journal',j); RAISE EXCEPTION 'Unauthorized read accepted';EXCEPTION WHEN insufficient_privilege THEN NULL;END;
END $verify$;
RESET ROLE;
ROLLBACK;
