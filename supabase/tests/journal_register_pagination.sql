\set ON_ERROR_STOP on
BEGIN;

-- Isolated synthetic regression for the inaccessible 101st journal.
INSERT INTO auth.users(id,aud,role,email) VALUES
 ('3b000000-0000-4000-8000-000000000001','authenticated','authenticated','journal-register-operator@example.invalid'),
 ('3b000000-0000-4000-8000-000000000002','authenticated','authenticated','journal-register-reviewer@example.invalid'),
 ('3b000000-0000-4000-8000-000000000003','authenticated','authenticated','journal-register-outsider@example.invalid');
INSERT INTO public.roles(name,description) VALUES
 ('journal-register-operator','Synthetic only'),('journal-register-reviewer','Synthetic only');
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
 WHERE p.module='accounting' AND
 ((r.name='journal-register-operator' AND p.action IN ('view','create','edit'))
 OR (r.name='journal-register-reviewer' AND p.action IN ('view','approve')));
INSERT INTO public.user_roles(user_id,role_id)
 SELECT CASE name WHEN 'journal-register-operator' THEN '3b000000-0000-4000-8000-000000000001'::uuid
 ELSE '3b000000-0000-4000-8000-000000000002'::uuid END,id
 FROM public.roles WHERE name IN ('journal-register-operator','journal-register-reviewer');

INSERT INTO public.accounting_periods(id,period_name,financial_year,period_type,start_date,end_date,status)
 VALUES ('3b000000-0000-4000-8000-000000000010','Synthetic journal paging period','2025','monthly','2025-04-01','2025-04-30','open');
INSERT INTO public.chart_of_accounts(id,account_code,account_name,account_type,normal_balance,is_postable,is_active)
 VALUES ('3b000000-0000-4000-8000-000000000011','SYN-JOURNAL-CASH','Synthetic cash','asset','debit',true,true),
 ('3b000000-0000-4000-8000-000000000012','SYN-JOURNAL-REV','Synthetic revenue','revenue','credit',true,true);
SET LOCAL ROLE authenticated;
DO $journal_page$
DECLARE result jsonb; first_page jsonb; second_page jsonb;
 maker constant text:='3b000000-0000-4000-8000-000000000001';
 reviewer constant text:='3b000000-0000-4000-8000-000000000002';
 outsider constant text:='3b000000-0000-4000-8000-000000000003';
 period constant uuid:='3b000000-0000-4000-8000-000000000010';
 cash constant uuid:='3b000000-0000-4000-8000-000000000011';
 rev constant uuid:='3b000000-0000-4000-8000-000000000012';
 original uuid; n integer; number text;
BEGIN
 PERFORM set_config('request.jwt.claim.sub',maker,true);
 original:=(public.create_journal_entry('2025-04-01','Synthetic older submitted %_ journal','SYN-OLDER',period,
   jsonb_build_array(jsonb_build_object('account_id',cash,'debit','1.23'),
   jsonb_build_object('account_id',rev,'credit','1.23')),gen_random_uuid())->>'journal_entry_id')::uuid;
 UPDATE public.journal_entries SET status='submitted' WHERE id=original;
 SELECT entry_number INTO number FROM public.journal_entries WHERE id=original;
 FOR n IN 1..106 LOOP
  PERFORM public.create_journal_entry('2025-04-30','Synthetic later draft '||n,NULL,period,
    jsonb_build_array(jsonb_build_object('account_id',cash,'debit','2.34'),
    jsonb_build_object('account_id',rev,'credit','2.34')),gen_random_uuid());
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub',reviewer,true);
 first_page:=public.get_journal_register_page(NULL,NULL,100,0);
 second_page:=public.get_journal_register_page(NULL,NULL,100,100);
 IF (first_page->>'total')::int<>107 OR (second_page->>'total')::int<>107
   OR jsonb_array_length(first_page->'entries')<>100 OR jsonb_array_length(second_page->'entries')<>7
   OR (first_page->>'debit_total')::numeric IS DISTINCT FROM 249.27
   OR first_page->>'debit_total' IS DISTINCT FROM second_page->>'debit_total'
   OR first_page->>'debit_total' IS DISTINCT FROM first_page->>'credit_total'
   OR EXISTS(SELECT FROM jsonb_array_elements(first_page->'entries') a JOIN jsonb_array_elements(second_page->'entries') b ON a->>'id'=b->>'id')
   OR NOT EXISTS(SELECT FROM jsonb_array_elements(second_page->'entries') r WHERE r->>'id'=original::text)
 THEN RAISE EXCEPTION 'Journal page coverage or filtered totals are incorrect'; END IF;
 result:=public.get_journal_register_page('syn-OLDER','submitted',25,0);
 IF (result->>'total')::int IS DISTINCT FROM 1 OR result->'entries'->0->>'id' IS DISTINCT FROM original::text
    OR result->>'debit_total' IS DISTINCT FROM '1.23' OR result->>'credit_total' IS DISTINCT FROM '1.23'
    OR jsonb_array_length(result->'entries'->0->'journal_entry_lines') IS DISTINCT FROM 2
    OR result->'entries'->0->'journal_entry_lines'->0->'chart_of_accounts'->>'account_code' IS DISTINCT FROM 'SYN-JOURNAL-CASH'
 THEN RAISE EXCEPTION 'Older submitted journal is inaccessible or has incorrect amounts'; END IF;
 result:=public.get_journal_register_page('%_',NULL,25,0);
 IF (result->>'total')::int IS DISTINCT FROM 1 THEN RAISE EXCEPTION 'Search interpreted literal wildcard characters'; END IF;
 result:=public.get_journal_register_page(number,NULL,25,0);
 IF (result->>'total')::int IS DISTINCT FROM 1 OR result->'entries'->0->>'id' IS DISTINCT FROM original::text
 THEN RAISE EXCEPTION 'Journal number lookup did not find the older entry'; END IF;
 result:=public.get_journal_register_page('unmatched',NULL,25,100);
 IF (result->>'total')::int IS DISTINCT FROM 0 OR result->>'debit_total' IS DISTINCT FROM '0.00'
    OR jsonb_array_length(result->'entries') IS DISTINCT FROM 0
 THEN RAISE EXCEPTION 'Empty filtered page introduced misleading totals'; END IF;
 UPDATE public.journal_entries SET status='posted' WHERE id=original;
 result:=public.get_journal_register_page(NULL,'submitted',25,0);
 IF (result->>'total')::int IS DISTINCT FROM 0 THEN RAISE EXCEPTION 'Posted journal remains in pending work queue'; END IF;
 BEGIN
   PERFORM public.get_journal_register_page(NULL,'pending',100,0);
   RAISE EXCEPTION 'Unknown status accepted';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 BEGIN
   PERFORM public.get_journal_register_page(NULL,NULL,101,0);
   RAISE EXCEPTION 'Unbounded page size accepted';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 PERFORM set_config('request.jwt.claim.sub',outsider,true);
 BEGIN
   PERFORM public.get_journal_register_page(NULL,NULL,25,0);
   RAISE EXCEPTION 'Outsider read journal register';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
 IF has_function_privilege('anon','public.get_journal_register_page(text,text,integer,integer)','EXECUTE') THEN
   RAISE EXCEPTION 'Journal register exposed to anon';
 END IF;
END $journal_page$;
RESET ROLE;
ROLLBACK;
