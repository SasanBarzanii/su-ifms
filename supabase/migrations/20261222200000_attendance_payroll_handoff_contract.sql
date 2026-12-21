-- Versioned, append-only export contract from approved Attendance pay-period summaries to a future Payroll consumer.
-- This migration does not connect to Payroll, read salary data, or update Payroll/accounting records.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','export_financial_impacts','Prepare approved Attendance pay-period impacts for a controlled Payroll handoff'),
 ('attendance','acknowledge_financial_handoff','Record an external consumer acknowledgement for an Attendance financial handoff')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.attendance_payroll_handoff_batches(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_reference text NOT NULL UNIQUE,
 consumer_system text NOT NULL DEFAULT 'PAYROLL' CHECK(consumer_system='PAYROLL'),
 contract_version text NOT NULL DEFAULT '1.0' CHECK(contract_version='1.0'),
 idempotency_key uuid NOT NULL,
 period_ids uuid[] NOT NULL CHECK(cardinality(period_ids) BETWEEN 1 AND 100),
 handoff_action text NOT NULL DEFAULT 'initial' CHECK(handoff_action IN('initial','replacement')),
 supersedes_batch_ids uuid[] NOT NULL DEFAULT ARRAY[]::uuid[],
 requested_impact_ids uuid[] NOT NULL CHECK(cardinality(requested_impact_ids) BETWEEN 0 AND 500),
 period_count integer NOT NULL CHECK(period_count BETWEEN 1 AND 100),
 item_count integer NOT NULL CHECK(item_count BETWEEN 0 AND 500),
 payload_hash text NOT NULL CHECK(payload_hash ~ '^[0-9a-f]{32}$'),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(created_by,idempotency_key)
);
CREATE TABLE public.attendance_payroll_handoff_payloads(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL UNIQUE REFERENCES public.attendance_payroll_handoff_batches(id) ON DELETE RESTRICT,
 payload jsonb NOT NULL CHECK(jsonb_typeof(payload)='object'),
 payload_hash text NOT NULL CHECK(payload_hash ~ '^[0-9a-f]{32}
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL REFERENCES public.attendance_payroll_handoff_batches(id) ON DELETE RESTRICT,
 period_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_impact_periods(id) ON DELETE RESTRICT,
 period_version integer NOT NULL CHECK(period_version>0),
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start),
 period_status text NOT NULL CHECK(period_status IN('calculated','no_impact')),
 total_amount numeric(24,8),
 currency_code varchar(3) REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 impact_count integer NOT NULL CHECK(impact_count>=0),
 period_decision_id uuid NOT NULL REFERENCES public.attendance_financial_impact_period_decisions(id) ON DELETE RESTRICT,
 period_approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 period_approved_at timestamptz NOT NULL,
 period_approval_note text,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(batch_id,period_id),
 CHECK((period_status='calculated' AND impact_count>0 AND total_amount IS NOT NULL AND currency_code IS NOT NULL)
  OR (period_status='no_impact' AND impact_count=0 AND total_amount IS NULL AND currency_code IS NULL))
);
CREATE INDEX attendance_payroll_handoff_periods_batch_idx ON public.attendance_payroll_handoff_periods(batch_id,period_start);
CREATE TABLE public.attendance_payroll_handoff_items(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL REFERENCES public.attendance_payroll_handoff_batches(id) ON DELETE RESTRICT,
 period_id uuid NOT NULL REFERENCES public.attendance_financial_impact_periods(id) ON DELETE RESTRICT,
 period_version integer NOT NULL CHECK(period_version>0),
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start),
 period_decision_id uuid NOT NULL REFERENCES public.attendance_financial_impact_period_decisions(id) ON DELETE RESTRICT,
 period_approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 period_approved_at timestamptz NOT NULL,
 period_approval_note text,
 impact_id uuid NOT NULL REFERENCES public.attendance_financial_impacts(id) ON DELETE RESTRICT,
 calculation_run_id uuid NOT NULL REFERENCES public.attendance_calculation_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 employee_number text NOT NULL CHECK(length(btrim(employee_number)) BETWEEN 1 AND 80),
 attendance_date date NOT NULL,
 event_type text NOT NULL,
 quantity numeric(18,6),
 quantity_unit text,
 proposed_amount numeric(24,8) NOT NULL CHECK(proposed_amount>=0),
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 classification_value_id uuid REFERENCES public.attendance_financial_classification_values(id) ON DELETE RESTRICT,
 policy_version_id uuid NOT NULL REFERENCES public.attendance_financial_policy_versions(id) ON DELETE RESTRICT,
 policy_decision_id uuid NOT NULL REFERENCES public.attendance_financial_policy_decisions(id) ON DELETE RESTRICT,
 policy_approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 policy_approved_at timestamptz NOT NULL,
 impact_decision_id uuid NOT NULL REFERENCES public.attendance_financial_impact_decisions(id) ON DELETE RESTRICT,
 impact_approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 impact_approved_at timestamptz NOT NULL,
 impact_approval_note text,
 source_record_id uuid REFERENCES public.attendance_daily_records(id) ON DELETE RESTRICT,
 source_event_ids jsonb NOT NULL DEFAULT '[]'::jsonb CHECK(jsonb_typeof(source_event_ids)='array'),
 source_mode text NOT NULL CHECK(source_mode IN('manual','biometric')),
 source_snapshot jsonb NOT NULL CHECK(jsonb_typeof(source_snapshot)='object'),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(batch_id,impact_id)
);
CREATE INDEX attendance_payroll_handoff_items_batch_idx ON public.attendance_payroll_handoff_items(batch_id,created_at);
CREATE INDEX attendance_payroll_handoff_items_impact_idx ON public.attendance_payroll_handoff_items(impact_id,batch_id);
CREATE INDEX attendance_payroll_handoff_items_period_idx ON public.attendance_payroll_handoff_items(period_id,period_version);
CREATE TABLE public.attendance_payroll_handoff_acknowledgements(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL UNIQUE REFERENCES public.attendance_payroll_handoff_batches(id) ON DELETE RESTRICT,
 outcome text NOT NULL CHECK(outcome IN('accepted','rejected')),
 external_reference text NOT NULL UNIQUE CHECK(length(btrim(external_reference)) BETWEEN 1 AND 300),
 response_payload jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(response_payload)='object'),
 acknowledged_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 acknowledged_at timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['attendance_payroll_handoff_batches','attendance_payroll_handoff_payloads','attendance_payroll_handoff_periods','attendance_payroll_handoff_items','attendance_payroll_handoff_acknowledgements'] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated,service_role',t);
 END LOOP;
END $$;
GRANT SELECT ON public.attendance_payroll_handoff_batches,public.attendance_payroll_handoff_payloads,public.attendance_payroll_handoff_periods,public.attendance_payroll_handoff_items,public.attendance_payroll_handoff_acknowledgements TO authenticated;
CREATE POLICY attendance_payroll_handoff_batches_select ON public.attendance_payroll_handoff_batches
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_payroll_handoff_payloads_select ON public.attendance_payroll_handoff_payloads
 FOR SELECT TO authenticated USING(public.has_permission('attendance','export_financial_impacts') AND public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_payroll_handoff_periods_select ON public.attendance_payroll_handoff_periods
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_payroll_handoff_items_select ON public.attendance_payroll_handoff_items
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_payroll_handoff_acknowledgements_select ON public.attendance_payroll_handoff_acknowledgements
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));

CREATE OR REPLACE FUNCTION public.attendance_prepare_payroll_handoff(p_period_ids uuid[],p_idempotency_key uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_period_ids uuid[];v_impact_ids uuid[];v_existing public.attendance_payroll_handoff_batches%ROWTYPE;
 v_batch public.attendance_payroll_handoff_batches%ROWTYPE;v_count integer;v_total integer;v_reference text;v_hash text;v_payload jsonb;v_action text;v_supersedes uuid[];v_replacements jsonb;v_pending_replacements integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','export_financial_impacts')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial export and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_idempotency_key IS NULL OR p_period_ids IS NULL OR cardinality(p_period_ids)<1 OR cardinality(p_period_ids)>100
  OR array_position(p_period_ids,NULL) IS NOT NULL THEN
  RAISE EXCEPTION 'A unique idempotency key and between one and 100 approved period IDs are required.';
 END IF;
 SELECT array_agg(x ORDER BY x) INTO v_period_ids FROM (SELECT DISTINCT unnest(p_period_ids) AS x) q;
 IF cardinality(v_period_ids)<>cardinality(p_period_ids) THEN RAISE EXCEPTION 'Duplicate period IDs are not allowed in a handoff batch.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||':'||p_idempotency_key::text,0));
 SELECT * INTO v_existing FROM public.attendance_payroll_handoff_batches
 WHERE created_by=auth.uid() AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF v_existing.period_ids IS DISTINCT FROM v_period_ids THEN
   RAISE EXCEPTION 'The idempotency key was already used for a different set of Attendance periods.';
  END IF;
  RETURN jsonb_build_object('batch_id',v_existing.id,'batch_reference',v_existing.batch_reference,'contract_version',v_existing.contract_version,
   'handoff_action',v_existing.handoff_action,'supersedes_batch_ids',to_jsonb(v_existing.supersedes_batch_ids),'period_count',v_existing.period_count,'item_count',v_existing.item_count,'payload_hash',v_existing.payload_hash,'reused',true);
 END IF;
 IF NOT FOUND THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||p.employee_id::text,0))
  FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids) ORDER BY p.employee_id;
 END IF;
 PERFORM 1 FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids) ORDER BY p.id FOR UPDATE;
 SELECT count(*) INTO v_count
 FROM unnest(v_period_ids) q(id)
 LEFT JOIN public.attendance_financial_impact_periods p ON p.id=q.id
 LEFT JOIN public.attendance_financial_impact_period_decisions d ON d.period_id=p.id AND d.decision='approved'
 WHERE p.id IS NULL OR p.period_status NOT IN('calculated','no_impact') OR d.id IS NULL
  OR (p.period_status='calculated' AND (COALESCE(cardinality(p.impact_ids),0)=0 OR p.currency_code IS NULL OR p.total_amount IS NULL))
  OR (p.period_status='no_impact' AND (COALESCE(cardinality(p.impact_ids),0)<>0 OR p.currency_code IS NOT NULL OR p.total_amount IS NOT NULL))
  OR EXISTS(
   SELECT 1 FROM public.attendance_financial_impact_periods newer
   WHERE newer.employee_id=p.employee_id AND newer.period_start=p.period_start AND newer.period_end=p.period_end
    AND newer.version>p.version
  );
 IF v_count>0 THEN RAISE EXCEPTION 'Every exported period must be the latest independently approved calculated version.'; END IF;
 IF EXISTS(
  SELECT 1 FROM public.attendance_financial_impact_periods p
  WHERE p.id=ANY(v_period_ids) AND p.period_status='no_impact'
   AND NOT EXISTS(
    SELECT 1 FROM public.attendance_financial_impact_periods older
    JOIN public.attendance_payroll_handoff_periods hp ON hp.period_id=older.id
   JOIN public.attendance_payroll_handoff_batches b ON b.id=hp.batch_id
    WHERE older.employee_id=p.employee_id AND older.period_start=p.period_start AND older.period_end=p.period_end
     AND older.version<p.version
   )
 ) THEN RAISE EXCEPTION 'A no-impact period can be handed off only to replace a previously exported period.'; END IF;
 WITH prior AS (
  SELECT p.id AS current_period_id,older.id AS prior_period_id,older.version AS prior_period_version,
   b.id AS previous_batch_id,a.outcome AS previous_outcome
  FROM public.attendance_financial_impact_periods p
  JOIN public.attendance_financial_impact_periods older
   ON older.employee_id=p.employee_id AND older.period_start=p.period_start AND older.period_end=p.period_end AND older.version<p.version
  JOIN public.attendance_payroll_handoff_periods hp ON hp.period_id=older.id
     JOIN public.attendance_payroll_handoff_batches b ON b.id=hp.batch_id
  LEFT JOIN public.attendance_payroll_handoff_acknowledgements a ON a.batch_id=b.id
  WHERE p.id=ANY(v_period_ids)
  ORDER BY p.id,older.version DESC,b.created_at DESC
 )
 SELECT array_agg(DISTINCT previous_batch_id ORDER BY previous_batch_id),
  COALESCE(jsonb_agg(jsonb_build_object('period_id',current_period_id,'prior_period_id',prior_period_id,
   'prior_period_version',prior_period_version,'supersedes_batch_id',previous_batch_id,'previous_outcome',previous_outcome)
   ORDER BY current_period_id),'[]'::jsonb),
  count(*) FILTER(WHERE previous_outcome IS NULL)
 INTO v_supersedes,v_replacements,v_pending_replacements FROM prior;
 IF COALESCE(v_pending_replacements,0)>0 THEN
  RAISE EXCEPTION 'A prior Payroll handoff for a superseded period has no acknowledgement; reconcile it before exporting a replacement.';
 END IF;
 IF EXISTS(
  SELECT 1 FROM public.attendance_financial_impact_periods p
  WHERE p.id=ANY(v_period_ids) AND p.period_status='no_impact'
   AND NOT EXISTS(
    SELECT 1 FROM public.attendance_financial_impact_periods older
    JOIN public.attendance_payroll_handoff_periods hp ON hp.period_id=older.id
     JOIN public.attendance_payroll_handoff_batches b ON b.id=hp.batch_id
    WHERE older.employee_id=p.employee_id AND older.period_start=p.period_start
     AND older.period_end=p.period_end AND older.version<p.version
   )
 ) THEN RAISE EXCEPTION 'A no-impact period can be handed off only to replace a previously exported period.'; END IF;
 v_supersedes:=COALESCE(v_supersedes,ARRAY[]::uuid[]);
 v_action:=CASE WHEN cardinality(v_supersedes)>0 THEN 'replacement' ELSE 'initial' END;
 IF EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_periods hp WHERE hp.period_id=ANY(v_period_ids)) THEN
  RAISE EXCEPTION 'One or more exact Attendance period versions have already been handed off.';
 END IF;
 SELECT COALESCE(sum(cardinality(p.impact_ids)),0)::integer INTO v_total
 FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids);
 SELECT COALESCE(array_agg(x ORDER BY x),ARRAY[]::uuid[]) INTO v_impact_ids
 FROM (SELECT DISTINCT unnest(p.impact_ids) AS x FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids)) q;
 IF v_total>500 OR cardinality(v_impact_ids)<>v_total OR (v_total=0 AND cardinality(v_supersedes)=0) THEN
  RAISE EXCEPTION 'Selected periods must contain up to 500 distinct impacts; a zero-impact export is allowed only as a replacement.';
 END IF;
 PERFORM 1 FROM public.attendance_financial_impacts i WHERE i.id=ANY(v_impact_ids) ORDER BY i.id FOR UPDATE;
 SELECT count(*) INTO v_count
 FROM unnest(v_impact_ids) q(id)
 LEFT JOIN public.attendance_financial_impacts i ON i.id=q.id
 LEFT JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 LEFT JOIN public.attendance_financial_impact_periods p ON i.id=ANY(p.impact_ids) AND p.id=ANY(v_period_ids)
 WHERE i.id IS NULL OR d.id IS NULL OR p.id IS NULL OR i.impact_status<>'calculated'
  OR i.proposed_amount IS NULL OR i.proposed_amount<0 OR i.currency_code IS NULL OR i.currency_code IS DISTINCT FROM p.currency_code
  OR i.employee_id IS DISTINCT FROM p.employee_id OR i.attendance_date NOT BETWEEN p.period_start AND p.period_end
  OR i.policy_version_id IS NULL;
 IF v_count>0 THEN RAISE EXCEPTION 'Every period item must have an independent approval and a fully calculated amount and currency.'; END IF;
 IF EXISTS(
  SELECT 1 FROM public.attendance_payroll_handoff_items x
  WHERE x.impact_id=ANY(v_impact_ids)
   AND NOT EXISTS(
    SELECT 1 FROM public.attendance_financial_impact_periods older
    JOIN public.attendance_financial_impact_periods current
     ON current.id=ANY(v_period_ids)
    WHERE older.id=x.period_id AND older.employee_id=current.employee_id
     AND older.period_start=current.period_start AND older.period_end=current.period_end
     AND older.version<current.version
   )
 ) THEN
  RAISE EXCEPTION 'An Attendance impact was already handed off outside the superseded period batch.';
 END IF;
 v_reference:='SU-IFMS-ATT-'||to_char(clock_timestamp(),'YYYYMMDD')||'-'||upper(replace(gen_random_uuid()::text,'-',''));
 SELECT jsonb_build_object(
  'schema','su-ifms.attendance.payroll-handoff','contract_version','1.0','batch_reference',v_reference,
  'consumer_system','PAYROLL','handoff_action',v_action,'supersedes_batch_ids',to_jsonb(v_supersedes),'replacements',v_replacements,
  'period_count',cardinality(v_period_ids),'period_ids',to_jsonb(v_period_ids),'item_count',cardinality(v_impact_ids),
  'periods',(SELECT COALESCE(jsonb_agg(jsonb_build_object(
   'period_id',p.id,'employee_id',p.employee_id,'period_start',p.period_start,'period_end',p.period_end,
   'period_version',p.version,'period_status',p.period_status,'total_amount',COALESCE(p.total_amount,0),
   'currency_code',p.currency_code,'impact_count',cardinality(p.impact_ids),
   'period_approval',jsonb_build_object('decision','approved','decision_id',pd.id,'decided_by',pd.decided_by,'decided_at',pd.decided_at)
  ) ORDER BY p.employee_id,p.period_start),'[]'::jsonb)
   FROM public.attendance_financial_impact_periods p
   JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
   WHERE p.id=ANY(v_period_ids)),
  'items',COALESCE(jsonb_agg(jsonb_build_object(
   'source_system','SU-IFMS','source_table','attendance_financial_impacts','source_id',i.id,
   'period_id',p.id,'period_version',p.version,'period_start',p.period_start,'period_end',p.period_end,
   'period_approval',jsonb_build_object('decision','approved','decision_id',pd.id,'decided_by',pd.decided_by,'decided_at',pd.decided_at),
   'calculation_run_id',i.calculation_run_id,'employee_id',i.employee_id,'employee_number',e.employee_number,
   'attendance_date',i.attendance_date,'event_type',i.event_type,'quantity',i.quantity,'quantity_unit',i.quantity_unit,
   'proposed_amount',i.proposed_amount,'currency_code',i.currency_code,
   'classification_value_id',i.classification_value_id,'policy_version_id',i.policy_version_id,
   'policy_approval',jsonb_build_object('decision','approved','decision_id',pdp.id,'decided_by',pdp.decided_by,'decided_at',pdp.decided_at),
   'approval',jsonb_build_object('decision','approved','decision_id',d.id,'decided_by',d.decided_by,'decided_at',d.decided_at),
   'source_snapshot',jsonb_build_object('impact_status',i.impact_status,'base_reference',i.base_reference,
    'rule_snapshot',i.rule_snapshot,'breakdown',i.breakdown,'reason',i.reason,'source_created_at',i.created_at,
    'calculation_source',jsonb_build_object('source_mode',r.source_mode,'source_record_id',r.source_record_id,
     'source_event_ids',r.source_event_ids,'schedule_id',r.schedule_id,'schedule_assignment_id',r.schedule_assignment_id,
     'operating_mode_assignment_id',r.operating_mode_assignment_id))
  ) ORDER BY i.id),'[]'::jsonb)
 ) INTO v_payload
 FROM public.attendance_financial_impacts i
 JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 JOIN public.attendance_financial_impact_periods p ON i.id=ANY(p.impact_ids) AND p.id=ANY(v_period_ids)
 JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
 JOIN public.attendance_calculation_runs r ON r.id=i.calculation_run_id
 JOIN public.hr_employees e ON e.id=i.employee_id
 WHERE i.id=ANY(v_impact_ids);
 v_hash:=md5(v_payload::text);
 INSERT INTO public.attendance_payroll_handoff_batches(batch_reference,idempotency_key,period_ids,handoff_action,supersedes_batch_ids,requested_impact_ids,period_count,item_count,payload_hash,created_by)
 VALUES(v_reference,p_idempotency_key,v_period_ids,v_action,v_supersedes,v_impact_ids,cardinality(v_period_ids),cardinality(v_impact_ids),v_hash,auth.uid())
 RETURNING * INTO v_batch;
 INSERT INTO public.attendance_payroll_handoff_payloads(batch_id,payload,payload_hash) VALUES(v_batch.id,v_payload,v_hash);
 INSERT INTO public.attendance_payroll_handoff_periods(
  batch_id,period_id,period_version,period_start,period_end,period_status,total_amount,currency_code,impact_count,
  period_decision_id,period_approved_by,period_approved_at,period_approval_note
 )
 SELECT v_batch.id,p.id,p.version,p.period_start,p.period_end,p.period_status,p.total_amount,p.currency_code,cardinality(p.impact_ids),
  pd.id,pd.decided_by,pd.decided_at,pd.decision_note
 FROM public.attendance_financial_impact_periods p
 JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
 WHERE p.id=ANY(v_period_ids);
 INSERT INTO public.attendance_payroll_handoff_items(
  batch_id,period_id,period_version,period_start,period_end,period_decision_id,period_approved_by,period_approved_at,period_approval_note,
  impact_id,calculation_run_id,employee_id,employee_number,attendance_date,event_type,quantity,quantity_unit,proposed_amount,currency_code,
  classification_value_id,policy_version_id,policy_decision_id,policy_approved_by,policy_approved_at,impact_decision_id,impact_approved_by,impact_approved_at,impact_approval_note,
  source_record_id,source_event_ids,source_mode,source_snapshot
 )
 SELECT v_batch.id,p.id,p.version,p.period_start,p.period_end,pd.id,pd.decided_by,pd.decided_at,pd.decision_note,
  i.id,i.calculation_run_id,i.employee_id,e.employee_number,i.attendance_date,i.event_type,i.quantity,i.quantity_unit,i.proposed_amount,
  i.currency_code,i.classification_value_id,i.policy_version_id,pdp.id,pdp.decided_by,pdp.decided_at,d.id,d.decided_by,d.decided_at,d.decision_note,
  r.source_record_id,COALESCE(r.source_event_ids,'[]'::jsonb),r.source_mode,
  jsonb_build_object('impact_status',i.impact_status,'base_reference',i.base_reference,'rule_snapshot',i.rule_snapshot,
   'breakdown',i.breakdown,'reason',i.reason,'source_created_at',i.created_at,
   'calculation_source',jsonb_build_object('source_mode',r.source_mode,'source_record_id',r.source_record_id,
    'source_event_ids',r.source_event_ids,'schedule_id',r.schedule_id,'schedule_assignment_id',r.schedule_assignment_id,
    'operating_mode_assignment_id',r.operating_mode_assignment_id))
 FROM public.attendance_financial_impacts i
 JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 JOIN public.attendance_financial_impact_periods p ON i.id=ANY(p.impact_ids) AND p.id=ANY(v_period_ids)
 JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
 JOIN public.attendance_calculation_runs r ON r.id=i.calculation_run_id
 JOIN public.hr_employees e ON e.id=i.employee_id
 WHERE i.id=ANY(v_impact_ids);
 GET DIAGNOSTICS v_count=ROW_COUNT;
 IF v_count<>cardinality(v_impact_ids) THEN RAISE EXCEPTION 'The complete approved Attendance period set could not be exported.'; END IF;
 RETURN jsonb_build_object('batch_id',v_batch.id,'batch_reference',v_batch.batch_reference,'contract_version',v_batch.contract_version,
  'handoff_action',v_batch.handoff_action,'supersedes_batch_ids',to_jsonb(v_batch.supersedes_batch_ids),'period_count',v_batch.period_count,'item_count',v_batch.item_count,'payload_hash',v_batch.payload_hash,'reused',false);
END $$;
ALTER FUNCTION public.attendance_prepare_payroll_handoff(uuid[],uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_prepare_payroll_handoff(uuid[],uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_prepare_payroll_handoff(uuid[],uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.attendance_acknowledge_payroll_handoff(
 p_batch_id uuid,p_outcome text,p_external_reference text,p_response_payload jsonb DEFAULT '{}'::jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_batch public.attendance_payroll_handoff_batches%ROWTYPE;v_existing public.attendance_payroll_handoff_acknowledgements%ROWTYPE;v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','acknowledge_financial_handoff')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial handoff acknowledgement and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_batch_id IS NULL OR p_outcome NOT IN('accepted','rejected') OR p_external_reference IS NULL
  OR length(btrim(p_external_reference)) NOT BETWEEN 1 AND 300
  OR p_response_payload IS NULL OR jsonb_typeof(p_response_payload)<>'object'
  OR octet_length(p_response_payload::text)>10000 THEN
  RAISE EXCEPTION 'A valid batch, outcome, external reference and bounded JSON acknowledgement are required.';
 END IF;
 SELECT * INTO v_batch FROM public.attendance_payroll_handoff_batches WHERE id=p_batch_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'The Attendance Payroll handoff batch was not found.'; END IF;
 IF v_batch.created_by=auth.uid() THEN RAISE EXCEPTION 'The person who prepared a Payroll handoff cannot acknowledge the same batch.'; END IF;
 SELECT * INTO v_existing FROM public.attendance_payroll_handoff_acknowledgements WHERE batch_id=p_batch_id;
 IF FOUND THEN
  IF v_existing.outcome=p_outcome AND v_existing.external_reference=btrim(p_external_reference) AND v_existing.response_payload=p_response_payload THEN
   RETURN jsonb_build_object('acknowledgement_id',v_existing.id,'batch_id',p_batch_id,'outcome',v_existing.outcome,'reused',true);
  END IF;
  RAISE EXCEPTION 'This handoff batch already has a different acknowledgement.';
 END IF;
 INSERT INTO public.attendance_payroll_handoff_acknowledgements(batch_id,outcome,external_reference,response_payload,acknowledged_by)
 VALUES(p_batch_id,p_outcome,btrim(p_external_reference),p_response_payload,auth.uid()) RETURNING id INTO v_id;
 RETURN jsonb_build_object('acknowledgement_id',v_id,'batch_id',p_batch_id,'outcome',p_outcome,'reused',false);
END $$;
ALTER FUNCTION public.attendance_acknowledge_payroll_handoff(uuid,text,text,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_acknowledge_payroll_handoff(uuid,text,text,jsonb) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_acknowledge_payroll_handoff(uuid,text,text,jsonb) TO authenticated;

CREATE TRIGGER attendance_payroll_handoff_batches_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_payloads_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_payloads
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_periods_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_periods
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_items_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_acknowledgements_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_acknowledgements
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_batches_audit AFTER INSERT ON public.attendance_payroll_handoff_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_payroll_handoff_payloads_audit AFTER INSERT ON public.attendance_payroll_handoff_payloads
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_payroll_handoff_periods_audit AFTER INSERT ON public.attendance_payroll_handoff_periods
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_payroll_handoff_items_audit AFTER INSERT ON public.attendance_payroll_handoff_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_payroll_handoff_acknowledgements_audit AFTER INSERT ON public.attendance_payroll_handoff_acknowledgements
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
),
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.attendance_payroll_handoff_periods(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL REFERENCES public.attendance_payroll_handoff_batches(id) ON DELETE RESTRICT,
 period_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_impact_periods(id) ON DELETE RESTRICT,
 period_version integer NOT NULL CHECK(period_version>0),
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start),
 period_status text NOT NULL CHECK(period_status IN('calculated','no_impact')),
 total_amount numeric(24,8),
 currency_code varchar(3) REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 impact_count integer NOT NULL CHECK(impact_count>=0),
 period_decision_id uuid NOT NULL REFERENCES public.attendance_financial_impact_period_decisions(id) ON DELETE RESTRICT,
 period_approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 period_approved_at timestamptz NOT NULL,
 period_approval_note text,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(batch_id,period_id),
 CHECK((period_status='calculated' AND impact_count>0 AND total_amount IS NOT NULL AND currency_code IS NOT NULL)
  OR (period_status='no_impact' AND impact_count=0 AND total_amount IS NULL AND currency_code IS NULL))
);
CREATE INDEX attendance_payroll_handoff_periods_batch_idx ON public.attendance_payroll_handoff_periods(batch_id,period_start);
CREATE TABLE public.attendance_payroll_handoff_items(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL REFERENCES public.attendance_payroll_handoff_batches(id) ON DELETE RESTRICT,
 period_id uuid NOT NULL REFERENCES public.attendance_financial_impact_periods(id) ON DELETE RESTRICT,
 period_version integer NOT NULL CHECK(period_version>0),
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start),
 period_decision_id uuid NOT NULL REFERENCES public.attendance_financial_impact_period_decisions(id) ON DELETE RESTRICT,
 period_approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 period_approved_at timestamptz NOT NULL,
 period_approval_note text,
 impact_id uuid NOT NULL REFERENCES public.attendance_financial_impacts(id) ON DELETE RESTRICT,
 calculation_run_id uuid NOT NULL REFERENCES public.attendance_calculation_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 employee_number text NOT NULL CHECK(length(btrim(employee_number)) BETWEEN 1 AND 80),
 attendance_date date NOT NULL,
 event_type text NOT NULL,
 quantity numeric(18,6),
 quantity_unit text,
 proposed_amount numeric(24,8) NOT NULL CHECK(proposed_amount>=0),
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 classification_value_id uuid REFERENCES public.attendance_financial_classification_values(id) ON DELETE RESTRICT,
 policy_version_id uuid NOT NULL REFERENCES public.attendance_financial_policy_versions(id) ON DELETE RESTRICT,
 impact_decision_id uuid NOT NULL REFERENCES public.attendance_financial_impact_decisions(id) ON DELETE RESTRICT,
 impact_approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 impact_approved_at timestamptz NOT NULL,
 impact_approval_note text,
 source_record_id uuid REFERENCES public.attendance_daily_records(id) ON DELETE RESTRICT,
 source_event_ids jsonb NOT NULL DEFAULT '[]'::jsonb CHECK(jsonb_typeof(source_event_ids)='array'),
 source_mode text NOT NULL CHECK(source_mode IN('manual','biometric')),
 source_snapshot jsonb NOT NULL CHECK(jsonb_typeof(source_snapshot)='object'),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(batch_id,impact_id)
);
CREATE INDEX attendance_payroll_handoff_items_batch_idx ON public.attendance_payroll_handoff_items(batch_id,created_at);
CREATE INDEX attendance_payroll_handoff_items_impact_idx ON public.attendance_payroll_handoff_items(impact_id,batch_id);
CREATE INDEX attendance_payroll_handoff_items_period_idx ON public.attendance_payroll_handoff_items(period_id,period_version);
CREATE TABLE public.attendance_payroll_handoff_acknowledgements(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL UNIQUE REFERENCES public.attendance_payroll_handoff_batches(id) ON DELETE RESTRICT,
 outcome text NOT NULL CHECK(outcome IN('accepted','rejected')),
 external_reference text NOT NULL UNIQUE CHECK(length(btrim(external_reference)) BETWEEN 1 AND 300),
 response_payload jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(response_payload)='object'),
 acknowledged_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 acknowledged_at timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['attendance_payroll_handoff_batches','attendance_payroll_handoff_periods','attendance_payroll_handoff_items','attendance_payroll_handoff_acknowledgements'] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated,service_role',t);
 END LOOP;
END $$;
GRANT SELECT ON public.attendance_payroll_handoff_batches,public.attendance_payroll_handoff_periods,public.attendance_payroll_handoff_items,public.attendance_payroll_handoff_acknowledgements TO authenticated;
CREATE POLICY attendance_payroll_handoff_batches_select ON public.attendance_payroll_handoff_batches
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_payroll_handoff_periods_select ON public.attendance_payroll_handoff_periods
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_payroll_handoff_items_select ON public.attendance_payroll_handoff_items
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_payroll_handoff_acknowledgements_select ON public.attendance_payroll_handoff_acknowledgements
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));

CREATE OR REPLACE FUNCTION public.attendance_prepare_payroll_handoff(p_period_ids uuid[],p_idempotency_key uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_period_ids uuid[];v_impact_ids uuid[];v_existing public.attendance_payroll_handoff_batches%ROWTYPE;
 v_batch public.attendance_payroll_handoff_batches%ROWTYPE;v_count integer;v_total integer;v_reference text;v_hash text;v_payload jsonb;v_action text;v_supersedes uuid[];v_replacements jsonb;v_pending_replacements integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','export_financial_impacts')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial export and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_idempotency_key IS NULL OR p_period_ids IS NULL OR cardinality(p_period_ids)<1 OR cardinality(p_period_ids)>100
  OR array_position(p_period_ids,NULL) IS NOT NULL THEN
  RAISE EXCEPTION 'A unique idempotency key and between one and 100 approved period IDs are required.';
 END IF;
 SELECT array_agg(x ORDER BY x) INTO v_period_ids FROM (SELECT DISTINCT unnest(p_period_ids) AS x) q;
 IF cardinality(v_period_ids)<>cardinality(p_period_ids) THEN RAISE EXCEPTION 'Duplicate period IDs are not allowed in a handoff batch.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||':'||p_idempotency_key::text,0));
 SELECT * INTO v_existing FROM public.attendance_payroll_handoff_batches
 WHERE created_by=auth.uid() AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF v_existing.period_ids IS DISTINCT FROM v_period_ids THEN
   RAISE EXCEPTION 'The idempotency key was already used for a different set of Attendance periods.';
  END IF;
  RETURN jsonb_build_object('batch_id',v_existing.id,'batch_reference',v_existing.batch_reference,'contract_version',v_existing.contract_version,
   'handoff_action',v_existing.handoff_action,'supersedes_batch_ids',to_jsonb(v_existing.supersedes_batch_ids),'period_count',v_existing.period_count,'item_count',v_existing.item_count,'payload_hash',v_existing.payload_hash,'reused',true);
 END IF;
 IF NOT FOUND THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||p.employee_id::text,0))
  FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids) ORDER BY p.employee_id;
 END IF;
 PERFORM 1 FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids) ORDER BY p.id FOR UPDATE;
 SELECT count(*) INTO v_count
 FROM unnest(v_period_ids) q(id)
 LEFT JOIN public.attendance_financial_impact_periods p ON p.id=q.id
 LEFT JOIN public.attendance_financial_impact_period_decisions d ON d.period_id=p.id AND d.decision='approved'
 WHERE p.id IS NULL OR p.period_status NOT IN('calculated','no_impact') OR d.id IS NULL
  OR (p.period_status='calculated' AND (COALESCE(cardinality(p.impact_ids),0)=0 OR p.currency_code IS NULL OR p.total_amount IS NULL))
  OR (p.period_status='no_impact' AND (COALESCE(cardinality(p.impact_ids),0)<>0 OR p.currency_code IS NOT NULL OR p.total_amount IS NOT NULL))
  OR EXISTS(
   SELECT 1 FROM public.attendance_financial_impact_periods newer
   WHERE newer.employee_id=p.employee_id AND newer.period_start=p.period_start AND newer.period_end=p.period_end
    AND newer.version>p.version
  );
 IF v_count>0 THEN RAISE EXCEPTION 'Every exported period must be the latest independently approved calculated version.'; END IF;
 IF EXISTS(
  SELECT 1 FROM public.attendance_financial_impact_periods p
  WHERE p.id=ANY(v_period_ids) AND p.period_status='no_impact'
   AND NOT EXISTS(
    SELECT 1 FROM public.attendance_financial_impact_periods older
    JOIN public.attendance_payroll_handoff_periods hp ON hp.period_id=older.id
   JOIN public.attendance_payroll_handoff_batches b ON b.id=hp.batch_id
    WHERE older.employee_id=p.employee_id AND older.period_start=p.period_start AND older.period_end=p.period_end
     AND older.version<p.version
   )
 ) THEN RAISE EXCEPTION 'A no-impact period can be handed off only to replace a previously exported period.'; END IF;
 WITH prior AS (
  SELECT p.id AS current_period_id,older.id AS prior_period_id,older.version AS prior_period_version,
   b.id AS previous_batch_id,a.outcome AS previous_outcome
  FROM public.attendance_financial_impact_periods p
  JOIN public.attendance_financial_impact_periods older
   ON older.employee_id=p.employee_id AND older.period_start=p.period_start AND older.period_end=p.period_end AND older.version<p.version
  JOIN public.attendance_payroll_handoff_periods hp ON hp.period_id=older.id
     JOIN public.attendance_payroll_handoff_batches b ON b.id=hp.batch_id
  LEFT JOIN public.attendance_payroll_handoff_acknowledgements a ON a.batch_id=b.id
  WHERE p.id=ANY(v_period_ids)
  ORDER BY p.id,older.version DESC,b.created_at DESC
 )
 SELECT array_agg(DISTINCT previous_batch_id ORDER BY previous_batch_id),
  COALESCE(jsonb_agg(jsonb_build_object('period_id',current_period_id,'prior_period_id',prior_period_id,
   'prior_period_version',prior_period_version,'supersedes_batch_id',previous_batch_id,'previous_outcome',previous_outcome)
   ORDER BY current_period_id),'[]'::jsonb),
  count(*) FILTER(WHERE previous_outcome IS NULL)
 INTO v_supersedes,v_replacements,v_pending_replacements FROM prior;
 IF COALESCE(v_pending_replacements,0)>0 THEN
  RAISE EXCEPTION 'A prior Payroll handoff for a superseded period has no acknowledgement; reconcile it before exporting a replacement.';
 END IF;
 IF EXISTS(
  SELECT 1 FROM public.attendance_financial_impact_periods p
  WHERE p.id=ANY(v_period_ids) AND p.period_status='no_impact'
   AND NOT EXISTS(
    SELECT 1 FROM public.attendance_financial_impact_periods older
    JOIN public.attendance_payroll_handoff_periods hp ON hp.period_id=older.id
     JOIN public.attendance_payroll_handoff_batches b ON b.id=hp.batch_id
    WHERE older.employee_id=p.employee_id AND older.period_start=p.period_start
     AND older.period_end=p.period_end AND older.version<p.version
   )
 ) THEN RAISE EXCEPTION 'A no-impact period can be handed off only to replace a previously exported period.'; END IF;
 v_supersedes:=COALESCE(v_supersedes,ARRAY[]::uuid[]);
 v_action:=CASE WHEN cardinality(v_supersedes)>0 THEN 'replacement' ELSE 'initial' END;
 IF EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_periods hp WHERE hp.period_id=ANY(v_period_ids)) THEN
  RAISE EXCEPTION 'One or more exact Attendance period versions have already been handed off.';
 END IF;
 SELECT COALESCE(sum(cardinality(p.impact_ids)),0)::integer INTO v_total
 FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids);
 SELECT COALESCE(array_agg(x ORDER BY x),ARRAY[]::uuid[]) INTO v_impact_ids
 FROM (SELECT DISTINCT unnest(p.impact_ids) AS x FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids)) q;
 IF v_total>500 OR cardinality(v_impact_ids)<>v_total OR (v_total=0 AND cardinality(v_supersedes)=0) THEN
  RAISE EXCEPTION 'Selected periods must contain up to 500 distinct impacts; a zero-impact export is allowed only as a replacement.';
 END IF;
 PERFORM 1 FROM public.attendance_financial_impacts i WHERE i.id=ANY(v_impact_ids) ORDER BY i.id FOR UPDATE;
 SELECT count(*) INTO v_count
 FROM unnest(v_impact_ids) q(id)
 LEFT JOIN public.attendance_financial_impacts i ON i.id=q.id
 LEFT JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 LEFT JOIN public.attendance_financial_impact_periods p ON i.id=ANY(p.impact_ids) AND p.id=ANY(v_period_ids)
 WHERE i.id IS NULL OR d.id IS NULL OR p.id IS NULL OR i.impact_status<>'calculated'
  OR i.proposed_amount IS NULL OR i.proposed_amount<0 OR i.currency_code IS NULL OR i.currency_code IS DISTINCT FROM p.currency_code
  OR i.employee_id IS DISTINCT FROM p.employee_id OR i.attendance_date NOT BETWEEN p.period_start AND p.period_end
  OR i.policy_version_id IS NULL;
 IF v_count>0 THEN RAISE EXCEPTION 'Every period item must have an independent approval and a fully calculated amount and currency.'; END IF;
 IF EXISTS(
  SELECT 1 FROM public.attendance_payroll_handoff_items x
  WHERE x.impact_id=ANY(v_impact_ids)
   AND NOT EXISTS(
    SELECT 1 FROM public.attendance_financial_impact_periods older
    JOIN public.attendance_financial_impact_periods current
     ON current.id=ANY(v_period_ids)
    WHERE older.id=x.period_id AND older.employee_id=current.employee_id
     AND older.period_start=current.period_start AND older.period_end=current.period_end
     AND older.version<current.version
   )
 ) THEN
  RAISE EXCEPTION 'An Attendance impact was already handed off outside the superseded period batch.';
 END IF;
 v_reference:='SU-IFMS-ATT-'||to_char(clock_timestamp(),'YYYYMMDD')||'-'||upper(replace(gen_random_uuid()::text,'-',''));
 SELECT jsonb_build_object(
  'schema','su-ifms.attendance.payroll-handoff','contract_version','1.0','batch_reference',v_reference,
  'consumer_system','PAYROLL','handoff_action',v_action,'supersedes_batch_ids',to_jsonb(v_supersedes),'replacements',v_replacements,
  'period_count',cardinality(v_period_ids),'period_ids',to_jsonb(v_period_ids),'item_count',cardinality(v_impact_ids),
  'periods',(SELECT COALESCE(jsonb_agg(jsonb_build_object(
   'period_id',p.id,'employee_id',p.employee_id,'period_start',p.period_start,'period_end',p.period_end,
   'period_version',p.version,'period_status',p.period_status,'total_amount',COALESCE(p.total_amount,0),
   'currency_code',p.currency_code,'impact_count',cardinality(p.impact_ids),
   'period_approval',jsonb_build_object('decision','approved','decision_id',pd.id,'decided_by',pd.decided_by,'decided_at',pd.decided_at)
  ) ORDER BY p.employee_id,p.period_start),'[]'::jsonb)
   FROM public.attendance_financial_impact_periods p
   JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
   WHERE p.id=ANY(v_period_ids)),
  'items',COALESCE(jsonb_agg(jsonb_build_object(
   'source_system','SU-IFMS','source_table','attendance_financial_impacts','source_id',i.id,
   'period_id',p.id,'period_version',p.version,'period_start',p.period_start,'period_end',p.period_end,
   'period_approval',jsonb_build_object('decision','approved','decision_id',pd.id,'decided_by',pd.decided_by,'decided_at',pd.decided_at),
   'calculation_run_id',i.calculation_run_id,'employee_id',i.employee_id,'employee_number',e.employee_number,
   'attendance_date',i.attendance_date,'event_type',i.event_type,'quantity',i.quantity,'quantity_unit',i.quantity_unit,
   'proposed_amount',i.proposed_amount,'currency_code',i.currency_code,
   'classification_value_id',i.classification_value_id,'policy_version_id',i.policy_version_id,
   'approval',jsonb_build_object('decision','approved','decision_id',d.id,'decided_by',d.decided_by,'decided_at',d.decided_at),
   'source_snapshot',jsonb_build_object('impact_status',i.impact_status,'base_reference',i.base_reference,
    'rule_snapshot',i.rule_snapshot,'breakdown',i.breakdown,'reason',i.reason,'source_created_at',i.created_at,
    'calculation_source',jsonb_build_object('source_mode',r.source_mode,'source_record_id',r.source_record_id,
     'source_event_ids',r.source_event_ids,'schedule_id',r.schedule_id,'schedule_assignment_id',r.schedule_assignment_id,
     'operating_mode_assignment_id',r.operating_mode_assignment_id))
  ) ORDER BY i.id),'[]'::jsonb)
 ) INTO v_payload
 FROM public.attendance_financial_impacts i
 JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 JOIN public.attendance_financial_impact_periods p ON i.id=ANY(p.impact_ids) AND p.id=ANY(v_period_ids)
 JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
 JOIN public.attendance_calculation_runs r ON r.id=i.calculation_run_id
 JOIN public.hr_employees e ON e.id=i.employee_id
 WHERE i.id=ANY(v_impact_ids);
 v_hash:=md5(v_payload::text);
 INSERT INTO public.attendance_payroll_handoff_batches(batch_reference,idempotency_key,period_ids,handoff_action,supersedes_batch_ids,requested_impact_ids,period_count,item_count,payload_hash,payload,created_by)
 VALUES(v_reference,p_idempotency_key,v_period_ids,v_action,v_supersedes,v_impact_ids,cardinality(v_period_ids),cardinality(v_impact_ids),v_hash,v_payload,auth.uid())
 RETURNING * INTO v_batch;
 INSERT INTO public.attendance_payroll_handoff_periods(
  batch_id,period_id,period_version,period_start,period_end,period_status,total_amount,currency_code,impact_count,
  period_decision_id,period_approved_by,period_approved_at,period_approval_note
 )
 SELECT v_batch.id,p.id,p.version,p.period_start,p.period_end,p.period_status,p.total_amount,p.currency_code,cardinality(p.impact_ids),
  pd.id,pd.decided_by,pd.decided_at,pd.decision_note
 FROM public.attendance_financial_impact_periods p
 JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
 WHERE p.id=ANY(v_period_ids);
 INSERT INTO public.attendance_payroll_handoff_items(
  batch_id,period_id,period_version,period_start,period_end,period_decision_id,period_approved_by,period_approved_at,period_approval_note,
  impact_id,calculation_run_id,employee_id,employee_number,attendance_date,event_type,quantity,quantity_unit,proposed_amount,currency_code,
  classification_value_id,policy_version_id,impact_decision_id,impact_approved_by,impact_approved_at,impact_approval_note,
  source_record_id,source_event_ids,source_mode,source_snapshot
 )
 SELECT v_batch.id,p.id,p.version,p.period_start,p.period_end,pd.id,pd.decided_by,pd.decided_at,pd.decision_note,
  i.id,i.calculation_run_id,i.employee_id,e.employee_number,i.attendance_date,i.event_type,i.quantity,i.quantity_unit,i.proposed_amount,
  i.currency_code,i.classification_value_id,i.policy_version_id,d.id,d.decided_by,d.decided_at,d.decision_note,
  r.source_record_id,COALESCE(r.source_event_ids,'[]'::jsonb),r.source_mode,
  jsonb_build_object('impact_status',i.impact_status,'base_reference',i.base_reference,'rule_snapshot',i.rule_snapshot,
   'breakdown',i.breakdown,'reason',i.reason,'source_created_at',i.created_at,
   'calculation_source',jsonb_build_object('source_mode',r.source_mode,'source_record_id',r.source_record_id,
    'source_event_ids',r.source_event_ids,'schedule_id',r.schedule_id,'schedule_assignment_id',r.schedule_assignment_id,
    'operating_mode_assignment_id',r.operating_mode_assignment_id))
 FROM public.attendance_financial_impacts i
 JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 JOIN public.attendance_financial_impact_periods p ON i.id=ANY(p.impact_ids) AND p.id=ANY(v_period_ids)
 JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
 JOIN public.attendance_calculation_runs r ON r.id=i.calculation_run_id
 JOIN public.hr_employees e ON e.id=i.employee_id
 WHERE i.id=ANY(v_impact_ids);
 GET DIAGNOSTICS v_count=ROW_COUNT;
 IF v_count<>cardinality(v_impact_ids) THEN RAISE EXCEPTION 'The complete approved Attendance period set could not be exported.'; END IF;
 RETURN jsonb_build_object('batch_id',v_batch.id,'batch_reference',v_batch.batch_reference,'contract_version',v_batch.contract_version,
  'handoff_action',v_batch.handoff_action,'supersedes_batch_ids',to_jsonb(v_batch.supersedes_batch_ids),'period_count',v_batch.period_count,'item_count',v_batch.item_count,'payload_hash',v_batch.payload_hash,'reused',false);
END $$;
ALTER FUNCTION public.attendance_prepare_payroll_handoff(uuid[],uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_prepare_payroll_handoff(uuid[],uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_prepare_payroll_handoff(uuid[],uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.attendance_acknowledge_payroll_handoff(
 p_batch_id uuid,p_outcome text,p_external_reference text,p_response_payload jsonb DEFAULT '{}'::jsonb
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_batch public.attendance_payroll_handoff_batches%ROWTYPE;v_existing public.attendance_payroll_handoff_acknowledgements%ROWTYPE;v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','acknowledge_financial_handoff')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial handoff acknowledgement and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_batch_id IS NULL OR p_outcome NOT IN('accepted','rejected') OR p_external_reference IS NULL
  OR length(btrim(p_external_reference)) NOT BETWEEN 1 AND 300
  OR p_response_payload IS NULL OR jsonb_typeof(p_response_payload)<>'object'
  OR octet_length(p_response_payload::text)>10000 THEN
  RAISE EXCEPTION 'A valid batch, outcome, external reference and bounded JSON acknowledgement are required.';
 END IF;
 SELECT * INTO v_batch FROM public.attendance_payroll_handoff_batches WHERE id=p_batch_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'The Attendance Payroll handoff batch was not found.'; END IF;
 IF v_batch.created_by=auth.uid() THEN RAISE EXCEPTION 'The person who prepared a Payroll handoff cannot acknowledge the same batch.'; END IF;
 SELECT * INTO v_existing FROM public.attendance_payroll_handoff_acknowledgements WHERE batch_id=p_batch_id;
 IF FOUND THEN
  IF v_existing.outcome=p_outcome AND v_existing.external_reference=btrim(p_external_reference) AND v_existing.response_payload=p_response_payload THEN
   RETURN jsonb_build_object('acknowledgement_id',v_existing.id,'batch_id',p_batch_id,'outcome',v_existing.outcome,'reused',true);
  END IF;
  RAISE EXCEPTION 'This handoff batch already has a different acknowledgement.';
 END IF;
 INSERT INTO public.attendance_payroll_handoff_acknowledgements(batch_id,outcome,external_reference,response_payload,acknowledged_by)
 VALUES(p_batch_id,p_outcome,btrim(p_external_reference),p_response_payload,auth.uid()) RETURNING id INTO v_id;
 RETURN jsonb_build_object('acknowledgement_id',v_id,'batch_id',p_batch_id,'outcome',p_outcome,'reused',false);
END $$;
ALTER FUNCTION public.attendance_acknowledge_payroll_handoff(uuid,text,text,jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_acknowledge_payroll_handoff(uuid,text,text,jsonb) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_acknowledge_payroll_handoff(uuid,text,text,jsonb) TO authenticated;

CREATE TRIGGER attendance_payroll_handoff_batches_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_batches
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_periods_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_periods
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_items_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_acknowledgements_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_acknowledgements
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_batches_audit AFTER INSERT ON public.attendance_payroll_handoff_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_payroll_handoff_periods_audit AFTER INSERT ON public.attendance_payroll_handoff_periods
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_payroll_handoff_items_audit AFTER INSERT ON public.attendance_payroll_handoff_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_payroll_handoff_acknowledgements_audit AFTER INSERT ON public.attendance_payroll_handoff_acknowledgements
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
