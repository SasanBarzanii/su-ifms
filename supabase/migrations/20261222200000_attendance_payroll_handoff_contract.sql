-- Versioned, append-only export contract from Attendance to a future Payroll consumer.
-- This migration does not connect to Payroll, read salary data, or update Payroll/accounting records.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','export_financial_impacts','Prepare approved Attendance financial impacts for a controlled Payroll handoff'),
 ('attendance','acknowledge_financial_handoff','Record an external consumer acknowledgement for an Attendance financial handoff')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.attendance_payroll_handoff_batches(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_reference text NOT NULL UNIQUE,
 consumer_system text NOT NULL DEFAULT 'PAYROLL' CHECK(consumer_system='PAYROLL'),
 contract_version text NOT NULL DEFAULT '1.0' CHECK(contract_version='1.0'),
 idempotency_key uuid NOT NULL,
 requested_impact_ids uuid[] NOT NULL CHECK(cardinality(requested_impact_ids) BETWEEN 1 AND 500),
 item_count integer NOT NULL CHECK(item_count BETWEEN 1 AND 500),
 payload_hash text NOT NULL CHECK(payload_hash ~ '^[0-9a-f]{32}$'),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(created_by,idempotency_key)
);
CREATE TABLE public.attendance_payroll_handoff_items(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL REFERENCES public.attendance_payroll_handoff_batches(id) ON DELETE RESTRICT,
 impact_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_impacts(id) ON DELETE RESTRICT,
 calculation_run_id uuid NOT NULL REFERENCES public.attendance_calculation_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 employee_number text NOT NULL CHECK(length(btrim(employee_number)) BETWEEN 1 AND 80),
 attendance_date date NOT NULL,
 event_type text NOT NULL,
 quantity numeric(18,6),
 quantity_unit text,
 proposed_amount numeric(24,6) NOT NULL CHECK(proposed_amount>=0),
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 classification_value_id uuid REFERENCES public.attendance_financial_classification_values(id) ON DELETE RESTRICT,
 policy_version_id uuid NOT NULL REFERENCES public.attendance_financial_policy_versions(id) ON DELETE RESTRICT,
 impact_decision_id uuid NOT NULL REFERENCES public.attendance_financial_impact_decisions(id) ON DELETE RESTRICT,
 impact_approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 impact_approved_at timestamptz NOT NULL,
 source_snapshot jsonb NOT NULL CHECK(jsonb_typeof(source_snapshot)='object'),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(batch_id,impact_id)
);
CREATE INDEX attendance_payroll_handoff_items_batch_idx ON public.attendance_payroll_handoff_items(batch_id,created_at);
CREATE TABLE public.attendance_payroll_handoff_acknowledgements(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 batch_id uuid NOT NULL UNIQUE REFERENCES public.attendance_payroll_handoff_batches(id) ON DELETE RESTRICT,
 outcome text NOT NULL CHECK(outcome IN('accepted','rejected')),
 external_reference text NOT NULL CHECK(length(btrim(external_reference)) BETWEEN 1 AND 300),
 response_payload jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(response_payload)='object'),
 acknowledged_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 acknowledged_at timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['attendance_payroll_handoff_batches','attendance_payroll_handoff_items','attendance_payroll_handoff_acknowledgements'] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated,service_role',t);
 END LOOP;
END $$;
GRANT SELECT ON public.attendance_payroll_handoff_batches,public.attendance_payroll_handoff_items,public.attendance_payroll_handoff_acknowledgements TO authenticated;
CREATE POLICY attendance_payroll_handoff_batches_select ON public.attendance_payroll_handoff_batches
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_payroll_handoff_items_select ON public.attendance_payroll_handoff_items
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_payroll_handoff_acknowledgements_select ON public.attendance_payroll_handoff_acknowledgements
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));

CREATE OR REPLACE FUNCTION public.attendance_prepare_payroll_handoff(p_impact_ids uuid[],p_idempotency_key uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_ids uuid[];v_existing public.attendance_payroll_handoff_batches%ROWTYPE;v_batch public.attendance_payroll_handoff_batches%ROWTYPE;
 v_count integer;v_reference text;v_hash text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','export_financial_impacts')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial export and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_idempotency_key IS NULL OR p_impact_ids IS NULL OR cardinality(p_impact_ids)<1 OR cardinality(p_impact_ids)>500
  OR array_position(p_impact_ids,NULL) IS NOT NULL THEN
  RAISE EXCEPTION 'A unique idempotency key and between one and 500 impact IDs are required.';
 END IF;
 SELECT array_agg(x ORDER BY x) INTO v_ids FROM (SELECT DISTINCT unnest(p_impact_ids) AS x) q;
 IF cardinality(v_ids)<>cardinality(p_impact_ids) THEN RAISE EXCEPTION 'Duplicate impact IDs are not allowed in a handoff batch.'; END IF;
 SELECT * INTO v_existing FROM public.attendance_payroll_handoff_batches
 WHERE created_by=auth.uid() AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF v_existing.requested_impact_ids IS DISTINCT FROM v_ids THEN
   RAISE EXCEPTION 'The idempotency key was already used for a different set of Attendance impacts.';
  END IF;
  RETURN jsonb_build_object('batch_id',v_existing.id,'batch_reference',v_existing.batch_reference,'contract_version',v_existing.contract_version,'item_count',v_existing.item_count,'payload_hash',v_existing.payload_hash,'reused',true);
 END IF;
 PERFORM 1 FROM public.attendance_financial_impacts i WHERE i.id=ANY(v_ids) ORDER BY i.id FOR UPDATE;
 SELECT count(*) INTO v_count
 FROM unnest(v_ids) q(id)
 LEFT JOIN public.attendance_financial_impacts i ON i.id=q.id
 LEFT JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 WHERE i.id IS NULL OR d.id IS NULL OR i.impact_status<>'calculated'
  OR i.proposed_amount IS NULL OR i.proposed_amount<0 OR i.currency_code IS NULL OR i.policy_version_id IS NULL;
 IF v_count>0 THEN RAISE EXCEPTION 'Every exported impact must exist, have an independent approval, and contain a fully calculated amount and currency.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_items x WHERE x.impact_id=ANY(v_ids)) THEN
  RAISE EXCEPTION 'One or more Attendance impacts have already been included in a Payroll handoff.';
 END IF;
 SELECT md5(COALESCE(string_agg(jsonb_build_object(
  'source_system','SU-IFMS','source_table','attendance_financial_impacts','source_id',i.id,
  'calculation_run_id',i.calculation_run_id,'employee_id',i.employee_id,'employee_number',e.employee_number,
  'attendance_date',i.attendance_date,'event_type',i.event_type,'quantity',i.quantity,'quantity_unit',i.quantity_unit,
  'proposed_amount',i.proposed_amount,'currency_code',i.currency_code,
  'classification_value_id',i.classification_value_id,'policy_version_id',i.policy_version_id,
  'approval',jsonb_build_object('decision','approved','decision_id',d.id,'decided_by',d.decided_by,'decided_at',d.decided_at,'note',d.decision_note),
  'source_snapshot',jsonb_build_object('impact_status',i.impact_status,'base_reference',i.base_reference,
   'rule_snapshot',i.rule_snapshot,'breakdown',i.breakdown,'reason',i.reason,'source_created_at',i.created_at)
 )::text,E'\\n' ORDER BY i.id),''))
 INTO v_hash
 FROM public.attendance_financial_impacts i
 JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 JOIN public.hr_employees e ON e.id=i.employee_id
 WHERE i.id=ANY(v_ids);
 v_reference:='SU-IFMS-ATT-'||to_char(clock_timestamp(),'YYYYMMDD')||'-'||upper(replace(gen_random_uuid()::text,'-',''));
 INSERT INTO public.attendance_payroll_handoff_batches(batch_reference,idempotency_key,requested_impact_ids,item_count,payload_hash,created_by)
 VALUES(v_reference,p_idempotency_key,v_ids,cardinality(v_ids),v_hash,auth.uid())
 RETURNING * INTO v_batch;
 INSERT INTO public.attendance_payroll_handoff_items(
  batch_id,impact_id,calculation_run_id,employee_id,employee_number,attendance_date,event_type,quantity,quantity_unit,
  proposed_amount,currency_code,classification_value_id,policy_version_id,impact_decision_id,
  impact_approved_by,impact_approved_at,source_snapshot
 )
 SELECT v_batch.id,i.id,i.calculation_run_id,i.employee_id,e.employee_number,i.attendance_date,i.event_type,i.quantity,i.quantity_unit,
  i.proposed_amount,i.currency_code,i.classification_value_id,i.policy_version_id,d.id,d.decided_by,d.decided_at,
  jsonb_build_object('impact_status',i.impact_status,'base_reference',i.base_reference,
   'rule_snapshot',i.rule_snapshot,'breakdown',i.breakdown,'reason',i.reason,'source_created_at',i.created_at)
 FROM public.attendance_financial_impacts i
 JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 JOIN public.hr_employees e ON e.id=i.employee_id
 WHERE i.id=ANY(v_ids);
 GET DIAGNOSTICS v_count=ROW_COUNT;
 IF v_count<>cardinality(v_ids) THEN RAISE EXCEPTION 'The complete approved Attendance impact set could not be exported.'; END IF;
 RETURN jsonb_build_object('batch_id',v_batch.id,'batch_reference',v_batch.batch_reference,'contract_version',v_batch.contract_version,'item_count',v_batch.item_count,'payload_hash',v_batch.payload_hash,'reused',false);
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
CREATE TRIGGER attendance_payroll_handoff_items_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_items
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_acknowledgements_append_only BEFORE UPDATE OR DELETE ON public.attendance_payroll_handoff_acknowledgements
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_payroll_handoff_batches_audit AFTER INSERT ON public.attendance_payroll_handoff_batches
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_payroll_handoff_items_audit AFTER INSERT ON public.attendance_payroll_handoff_items
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_payroll_handoff_acknowledgements_audit AFTER INSERT ON public.attendance_payroll_handoff_acknowledgements
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
