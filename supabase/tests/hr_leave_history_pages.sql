\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('efefefef-7200-4000-8000-000000000001','authenticated','authenticated','leave-history-reader@example.invalid','','{}','{}',now(),now()),
 ('efefefef-7200-4000-8000-000000000002','authenticated','authenticated','leave-history-outsider@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description) VALUES ('synthetic-leave-history-reader','Synthetic leave read actor'),('synthetic-basic-hr-viewer','Synthetic HR viewer');
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r,public.permissions p WHERE r.name='synthetic-leave-history-reader' AND p.module='hr' AND p.action IN('view','view_leave_balances');
INSERT INTO public.role_permissions(role_id,permission_id) SELECT r.id,p.id FROM public.roles r,public.permissions p WHERE r.name='synthetic-basic-hr-viewer' AND p.module='hr' AND p.action='view';
INSERT INTO public.user_roles(user_id,role_id) SELECT 'efefefef-7200-4000-8000-000000000001',id FROM public.roles WHERE name='synthetic-leave-history-reader';

-- Seed only disposable historical snapshots directly, not through policy operations.
-- Explicit foreign keys are supplied; production triggers are unchanged.
SET LOCAL session_replication_role=replica;
INSERT INTO public.institutional_policy_settings(id,setting_key,category,label,value_text,value_type,effective_from,version,status,created_by)
 VALUES ('efefefef-7200-4000-8000-000000000003','synthetic.leave_history','Synthetic','Historical fixture','1','number','2020-01-01',1,'draft','efefefef-7200-4000-8000-000000000001');
INSERT INTO public.hr_employees(id,employee_number,full_name,job_title,employment_type,employment_status,appointment_date,created_by,updated_by)
 SELECT ('efefefef-7200-4001-8000-'||lpad(i::text,12,'0'))::uuid,'LEAVE-HISTORY-'||i,'Synthetic Employee '||i,'synthetic','synthetic','synthetic','2020-01-01','efefefef-7200-4000-8000-000000000001','efefefef-7200-4000-8000-000000000001'
 FROM generate_series(1,1105) i;
INSERT INTO public.hr_leave_accrual_batches(id,leave_type,measurement_unit,period_start,period_end,policy_setting_id,created_by,created_at)
 SELECT ('efefefef-7200-4002-8000-'||lpad(i::text,12,'0'))::uuid,'synthetic','units',date '2020-01-01'+i,date '2020-01-01'+i,'efefefef-7200-4000-8000-000000000003','efefefef-7200-4000-8000-000000000001',timestamp '2020-01-01'+i*interval '1 day'
 FROM generate_series(1,52) i;
INSERT INTO public.hr_leave_accrual_batch_items(batch_id,employee_id,units,employment_type_snapshot,employment_status_snapshot,appointment_date_snapshot,eligible_days,period_days)
 SELECT 'efefefef-7200-4002-8000-000000000001',id,1.25,'synthetic','synthetic','2020-01-01',1,1 FROM public.hr_employees WHERE employee_number LIKE 'LEAVE-HISTORY-%';
INSERT INTO public.hr_leave_balance_adjustments(id,employee_id,leave_type,measurement_unit,adjustment_type,units,effective_date,reason,created_by,created_at)
 SELECT ('efefefef-7200-4003-8000-'||lpad(i::text,12,'0'))::uuid,'efefefef-7200-4001-8000-000000000001','synthetic','units','manual_credit',1.25,'2020-01-01','Historical fixture','efefefef-7200-4000-8000-000000000001',timestamp '2020-01-01'+i*interval '1 day'
 FROM generate_series(1,1105) i;
INSERT INTO public.hr_leave_balance_entries(employee_id,leave_type,measurement_unit,units_delta,entry_type,effective_date,policy_setting_id,adjustment_id,created_by)
 SELECT employee_id,leave_type,measurement_unit,units,'manual_credit',effective_date,'efefefef-7200-4000-8000-000000000003',id,created_by FROM public.hr_leave_balance_adjustments WHERE reason='Historical fixture';
INSERT INTO public.hr_leave_balance_adjustment_decisions(adjustment_id,decision,decided_by)
 SELECT id,'approved','efefefef-7200-4000-8000-000000000002' FROM public.hr_leave_balance_adjustments WHERE reason='Historical fixture' AND id<>'efefefef-7200-4003-8000-000000000001';
INSERT INTO public.hr_organisational_units(id,unit_code,unit_type,name,name_ku,name_ar,parent_unit_id,effective_from,is_active,created_by,updated_by)
 SELECT ('efefefef-7200-4004-8000-'||lpad(i::text,12,'0'))::uuid,'HIST-'||lpad(i::text,4,'0'),'synthetic','Synthetic Unit '||i,'یه‌که‌ '||i,'وحدة '||i,CASE WHEN i=61 THEN 'efefefef-7200-4004-8000-000000000001'::uuid END,'2020-01-01',i<>60,'efefefef-7200-4000-8000-000000000001','efefefef-7200-4000-8000-000000000001'
 FROM generate_series(1,61) i;
SET LOCAL session_replication_role=origin;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','efefefef-7200-4000-8000-000000000001',true);
DO $test$
DECLARE v jsonb;
BEGIN
 v:=public.hr_leave_history_page('balances',0,50,'efefefef-7200-4001-8000-000000000001',false);
 IF (v->'rows'->0->>'balance')::numeric<>1381.25 THEN RAISE EXCEPTION 'Ledger total truncated: %',v; END IF;
 v:=public.hr_leave_history_page('accrualBatches',50,50,NULL,false);
 IF jsonb_array_length(v->'rows')<>2 OR (v->'rows'->1->>'employee_count')::int<>1105 OR (v->'rows'->1->>'total_units')::numeric<>1381.25 THEN RAISE EXCEPTION 'Batch totals or paging wrong: %',v; END IF;
 v:=public.hr_leave_history_page('adjustments',0,50,NULL,true);
 IF jsonb_array_length(v->'rows')<>1 OR v->'rows'->0->>'id'<>'efefefef-7200-4003-8000-000000000001' THEN RAISE EXCEPTION 'Old actionable adjustment hidden: %',v; END IF;
 v:=public.hr_leave_history_page('adjustments',50,50,NULL,false);
 IF jsonb_array_length(v->'rows')<>50 OR (v->>'has_more')::boolean IS NOT TRUE OR v->'rows'->0->>'status'<>'approved' THEN RAISE EXCEPTION 'Adjustment paging wrong: %',v; END IF;
 v:=public.hr_leave_history_page('entries',1100,50,NULL,false);
 IF jsonb_array_length(v->'rows')<>5 OR (v->>'has_more')::boolean THEN RAISE EXCEPTION 'Ledger history paging wrong: %',v; END IF;
END
$test$;
SELECT set_config('request.jwt.claim.sub','efefefef-7200-4000-8000-000000000002',true);
DO $deny$ BEGIN
 BEGIN PERFORM public.hr_leave_history_page('balances',0,50,NULL,false); RAISE EXCEPTION 'Unauthorized history read'; EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END $deny$;
RESET ROLE;
INSERT INTO public.user_roles(user_id,role_id) SELECT 'efefefef-7200-4000-8000-000000000002',id FROM public.roles WHERE name='synthetic-basic-hr-viewer';
SET LOCAL ROLE authenticated;
DO $restricted$
DECLARE s text;
BEGIN
 FOREACH s IN ARRAY ARRAY['balances','adjustments','accrualBatches','carryForwardBatches','expiryBatches','entries','lots'] LOOP
  IF jsonb_array_length(public.hr_leave_history_page(s,0,50,NULL,false)->'rows')<>0 THEN RAISE EXCEPTION 'Basic HR view exposes %',s; END IF;
 END LOOP;
END $restricted$;
DO $org$
DECLARE v jsonb;
BEGIN
 v:=public.hr_organisational_unit_page('',50,50,false,'efefefef-7200-4004-8000-000000000001');
 IF jsonb_array_length(v->'units')<>11 OR v->'units'->10->'parent'->>'unit_code'<>'HIST-0001' OR v->'selected'->>'unit_code'<>'HIST-0001' THEN RAISE EXCEPTION 'Org historical parent missing: %',v; END IF;
 v:=public.hr_organisational_unit_page('وحدة 61',0,50,true,'efefefef-7200-4004-8000-000000000001');
 IF jsonb_array_length(v->'units')<>1 OR v->'units'->0->>'unit_code'<>'HIST-0061' OR v->'selected'->>'unit_code'<>'HIST-0001' THEN RAISE EXCEPTION 'Arabic search or selected parent wrong: %',v; END IF;
 IF jsonb_array_length(public.hr_organisational_unit_page('HIST-0060',0,50,true,NULL)->'units')<>0 THEN RAISE EXCEPTION 'Inactive unit offered for assignment'; END IF;
END $org$;
ROLLBACK;
