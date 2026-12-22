\set ON_ERROR_STOP on
BEGIN;
DO $attendance_payroll_handoff$
DECLARE def text; t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['attendance_payroll_handoff_batches','attendance_payroll_handoff_payloads','attendance_payroll_handoff_periods','attendance_payroll_handoff_items','attendance_payroll_handoff_acknowledgements'] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid=format('public.%I',t)::regclass AND relrowsecurity AND relforcerowsecurity) THEN
   RAISE EXCEPTION 'Payroll handoff table % must enforce RLS',t;
  END IF;
  IF has_table_privilege('authenticated',format('public.%I',t),'INSERT')
   OR has_table_privilege('authenticated',format('public.%I',t),'UPDATE')
   OR has_table_privilege('authenticated',format('public.%I',t),'DELETE')
   OR has_table_privilege('anon',format('public.%I',t),'SELECT') THEN
   RAISE EXCEPTION 'Payroll handoff tables must not expose direct writes or anonymous reads';
  END IF;
 END LOOP;
 IF NOT has_function_privilege('authenticated','public.attendance_prepare_payroll_handoff(uuid[],uuid)','EXECUTE')
  OR has_function_privilege('anon','public.attendance_prepare_payroll_handoff(uuid[],uuid)','EXECUTE')
  OR has_function_privilege('service_role','public.attendance_prepare_payroll_handoff(uuid[],uuid)','EXECUTE')
  OR NOT has_function_privilege('authenticated','public.attendance_acknowledge_payroll_handoff(uuid,text,text,jsonb)','EXECUTE')
  OR has_function_privilege('anon','public.attendance_acknowledge_payroll_handoff(uuid,text,text,jsonb)','EXECUTE') THEN
  RAISE EXCEPTION 'Only authenticated, explicitly permissioned application calls may use handoff RPCs';
 END IF;
 SELECT pg_get_functiondef('public.attendance_prepare_payroll_handoff(uuid[],uuid)'::regprocedure) INTO def;
 IF position('export_financial_impacts' in def)=0 OR position('impact_status<>' in def)=0
  OR position('d.decision=''approved''' in def)=0 OR position('idempotency_key' in def)=0
  OR position('pg_advisory_xact_lock' in def)=0 OR position('already handed off outside the superseded period lineage' in def)=0
  OR position('policy_version_id' in def)=0
  OR position('attendance_financial_impact_periods' in def)=0
  OR position('attendance_financial_impact_period_decisions' in def)=0
  OR position('period_status' in def)=0 OR position('newer.version>p.version' in def)=0
  OR position('source_record_id' in def)=0 OR position('source_event_ids' in def)=0
  OR position('period_approval' in def)=0 OR position('COALESCE(cardinality(p.impact_ids),0)=0' in def)=0
  OR position('p.total_amount IS NULL' in def)=0 OR position('p.currency_code IS NULL' in def)=0
  OR position('md5(v_payload::text)' in def)=0
  OR position('attendance-financial-period:' in def)=0 OR position('supersedes_batch_ids' in def)=0
  OR position('handoff_action' in def)=0 OR position('previous_outcome' in def)=0
  OR position('hp.period_id=older.id' in def)=0 OR position('older.version<p.version' in def)=0
  OR position('has no acknowledgement' in def)=0 OR position('no_impact' in def)=0
  OR position('previously exported period' in def)=0 OR position('v_total=0' in def)=0
  OR position('attendance_payroll_handoff_periods' in def)=0 OR position('periods' in def)=0
  OR position('attendance_payroll_handoff_payloads' in def)=0 THEN
  RAISE EXCEPTION 'Handoff must export only complete latest approved periods, retain evidence references and prevent duplicate application';
 END IF;
 IF position('base_amount' in def)>0 OR position('payroll.' in lower(def))>0 THEN
  RAISE EXCEPTION 'Attendance handoff must not export salary base values or access Payroll tables';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_payroll_handoff_items'::regclass
  AND tgname='attendance_handoff_item_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Handoff item validation must run on every append';
 END IF;
 SELECT pg_get_functiondef('private.validate_attendance_handoff_item()'::regprocedure) INTO def;
 IF position('p.employee_id=NEW.employee_id' in def)=0
  OR position('i.attendance_date BETWEEN p.period_start AND p.period_end' in def)=0
  OR position('i.currency_code=p.currency_code' in def)=0
  OR position('i.id=ANY(p.impact_ids)' in def)=0 THEN
  RAISE EXCEPTION 'Handoff items must match the approved employee, dates, currency and set of impact IDs';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.attendance_payroll_handoff_items'::regclass
  AND attname='proposed_amount' AND atttypid='numeric'::regtype AND atttypmod=24*65536+8+4) THEN
  RAISE EXCEPTION 'Handoff item amount precision must preserve Attendance financial impact precision';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.attendance_payroll_handoff_periods'::regclass AND contype='u'
  AND pg_get_constraintdef(oid)='UNIQUE (period_id)') THEN
  RAISE EXCEPTION 'Each exact Attendance period version must be handed off at most once';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_payroll_handoff_periods'::regclass
  AND tgname='attendance_payroll_handoff_periods_append_only' AND tgenabled='O') THEN
  RAISE EXCEPTION 'The immutable period-to-batch handoff registry must be append-only';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.attendance_payroll_handoff_batches'::regclass
  AND attname='handoff_action' AND attnotnull)
  OR NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.attendance_payroll_handoff_batches'::regclass
  AND attname='supersedes_batch_ids' AND attnotnull) THEN
  RAISE EXCEPTION 'Revised pay periods must identify replacement handoffs and the batch versions they supersede';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.attendance_payroll_handoff_payloads'::regclass
  AND attname='payload' AND atttypid='jsonb'::regtype) OR EXISTS(
   SELECT 1 FROM pg_attribute WHERE attrelid='public.attendance_payroll_handoff_batches'::regclass AND attname='payload'
  ) THEN
  RAISE EXCEPTION 'The canonical handoff payload must be stored separately from view-only batch metadata';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='attendance_payroll_handoff_payloads'
  AND qual LIKE '%export_financial_impacts%') THEN
  RAISE EXCEPTION 'Only users with the dedicated export permission may read Payroll payloads';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.attendance_payroll_handoff_payloads'::regclass
  AND tgname='attendance_payroll_handoff_payloads_append_only' AND tgenabled='O') THEN
  RAISE EXCEPTION 'The canonical Payroll payload must be append-only';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.attendance_payroll_handoff_items'::regclass
  AND attname='period_decision_id' AND attnotnull) THEN
  RAISE EXCEPTION 'Each handoff item must preserve its independent period approval reference';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='public.attendance_payroll_handoff_items'::regclass
  AND attname='source_event_ids' AND atttypid='jsonb'::regtype) THEN
  RAISE EXCEPTION 'Biometric source-event references must preserve their native JSONB representation';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.attendance_payroll_handoff_items'::regclass AND contype='u'
  AND pg_get_constraintdef(oid) LIKE '%batch_id, impact_id%')
  OR EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.attendance_payroll_handoff_items'::regclass AND contype='u'
   AND pg_get_constraintdef(oid)='UNIQUE (impact_id)') THEN
  RAISE EXCEPTION 'An impact can repeat only in an explicit replacement batch, never as an additional application';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.attendance_payroll_handoff_acknowledgements'::regclass AND contype='u'
  AND pg_get_constraintdef(oid) LIKE '%external_reference%') THEN
  RAISE EXCEPTION 'A downstream external reference must not acknowledge multiple handoff batches';
 END IF;
 SELECT pg_get_functiondef('public.attendance_acknowledge_payroll_handoff(uuid,text,text,jsonb)'::regprocedure) INTO def;
 IF position('acknowledge_financial_handoff' in def)=0 OR position('external_reference' in def)=0
  OR position('already has a different acknowledgement' in def)=0
  OR position('created_by=auth.uid()' in def)=0 THEN
  RAISE EXCEPTION 'Handoff acknowledgement must be permissioned, referenced and immutable';
 END IF;
 SELECT pg_get_functiondef('private.prevent_attendance_financial_history_mutation()'::regprocedure) INTO def;
 IF position('append-only' in def)=0 THEN RAISE EXCEPTION 'Handoff history must use append-only protection'; END IF;
END
$attendance_payroll_handoff$;
ROLLBACK;
