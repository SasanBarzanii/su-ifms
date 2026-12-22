-- Separate correction approval from actual refund/reversal execution and settlement.
-- No historical financial records or institutional policy values are backfilled.

INSERT INTO public.permissions(module,action,description) VALUES
 ('tuition','record_payment_correction_execution','Record execution of an approved Tuition payment correction'),
 ('tuition','confirm_payment_correction_settlement','Independently confirm or fail settlement of an executed Tuition correction')
ON CONFLICT(module,action) DO NOTHING;

-- Before this migration every approved monetary correction affected the balance.
-- Identify that cohort without changing its policy or recording a settlement.
ALTER TABLE public.tuition_payment_correction_events
 ADD COLUMN predates_settlement_workflow boolean NOT NULL DEFAULT true;
ALTER TABLE public.tuition_payment_correction_events
 ALTER COLUMN predates_settlement_workflow SET DEFAULT false;

CREATE TABLE public.tuition_payment_correction_settlement_events(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 correction_event_id uuid NOT NULL REFERENCES public.tuition_payment_correction_events(id) ON DELETE RESTRICT,
 action text NOT NULL CHECK(action IN('execution_recorded','settlement_confirmed','settlement_failed')),
 parent_event_id uuid REFERENCES public.tuition_payment_correction_settlement_events(id) ON DELETE RESTRICT,
 execution_reference varchar(120),
 decision_reference varchar(120),
 evidence_reference text,
 event_at timestamptz NOT NULL,
 actor_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(
  (action='execution_recorded' AND parent_event_id IS NULL
   AND execution_reference IS NOT NULL AND length(btrim(execution_reference)) BETWEEN 1 AND 120
   AND decision_reference IS NULL)
  OR
  (action IN('settlement_confirmed','settlement_failed') AND parent_event_id IS NOT NULL
   AND execution_reference IS NULL
   AND decision_reference IS NOT NULL AND length(btrim(decision_reference)) BETWEEN 1 AND 120)
 )
);
CREATE INDEX tuition_payment_correction_settlement_event_idx
 ON public.tuition_payment_correction_settlement_events(correction_event_id,event_at DESC);
CREATE UNIQUE INDEX tuition_payment_correction_execution_reference_idx
 ON public.tuition_payment_correction_settlement_events(correction_event_id,execution_reference)
 WHERE action='execution_recorded';
CREATE UNIQUE INDEX tuition_payment_correction_settlement_one_decision_idx
 ON public.tuition_payment_correction_settlement_events(parent_event_id) WHERE parent_event_id IS NOT NULL;
CREATE UNIQUE INDEX tuition_payment_correction_settlement_one_confirmation_idx
 ON public.tuition_payment_correction_settlement_events(correction_event_id)
 WHERE action='settlement_confirmed';
ALTER TABLE public.tuition_payment_correction_settlement_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tuition_payment_correction_settlement_events FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.tuition_payment_correction_settlement_events FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_payment_correction_effective_stage(p_policy_id uuid,p_type text)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $function$
 SELECT CASE p_type
  WHEN 'refund' THEN s.value_text::jsonb->>'refund_effective_stage'
  WHEN 'payment_reversal' THEN s.value_text::jsonb->>'reversal_effective_stage'
  ELSE NULL END
 FROM public.institutional_policy_settings s
 WHERE s.id=p_policy_id AND s.setting_key='tuition.payment_corrections'
  AND s.status IN('active','superseded') AND s.value_type='json';
$function$;
ALTER FUNCTION private.tuition_payment_correction_effective_stage(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_correction_effective_stage(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_payment_correction_settlement_event_guard()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE v_parent public.tuition_payment_correction_settlement_events%ROWTYPE;
 v_event public.tuition_payment_correction_events%ROWTYPE;
 v_requires_evidence boolean;
BEGIN
 IF TG_OP<>'INSERT' THEN RAISE EXCEPTION 'Tuition correction settlement events are append-only.' USING ERRCODE='23514'; END IF;
 SELECT * INTO v_event FROM public.tuition_payment_correction_events WHERE id=NEW.correction_event_id;
 IF v_event.id IS NULL OR v_event.predates_settlement_workflow OR v_event.event_type NOT IN('refund','payment_reversal') THEN
  RAISE EXCEPTION 'Only approved refunds and payment reversals have execution/settlement events.' USING ERRCODE='23514';
 END IF;
 IF NEW.action='execution_recorded' THEN
  IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x
    WHERE x.correction_event_id=NEW.correction_event_id AND x.action='settlement_confirmed') THEN
   RAISE EXCEPTION 'This correction is already settled.' USING ERRCODE='23514';
  END IF;
  IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x
    WHERE x.correction_event_id=NEW.correction_event_id AND x.action='execution_recorded'
     AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events d WHERE d.parent_event_id=x.id)) THEN
   RAISE EXCEPTION 'A previous execution attempt is awaiting an independent settlement decision.' USING ERRCODE='23514';
  END IF;
 ELSE
  SELECT * INTO v_parent FROM public.tuition_payment_correction_settlement_events
   WHERE id=NEW.parent_event_id FOR UPDATE;
  IF v_parent.id IS NULL OR v_parent.action<>'execution_recorded'
    OR v_parent.correction_event_id<>NEW.correction_event_id THEN
   RAISE EXCEPTION 'Settlement decision must reference an execution attempt for the same correction.' USING ERRCODE='23514';
  END IF;
  IF EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events d WHERE d.parent_event_id=v_parent.id) THEN
   RAISE EXCEPTION 'This execution attempt already has a settlement decision.' USING ERRCODE='23514';
  END IF;
  IF NEW.actor_id=v_parent.actor_id THEN
   RAISE EXCEPTION 'The execution recorder cannot confirm or fail their own settlement.' USING ERRCODE='42501';
  END IF;
  v_requires_evidence:=private.tuition_payment_correction_policy_boolean(v_event.policy_setting_id,'require_settlement_evidence');
  IF v_requires_evidence IS NULL OR (v_requires_evidence AND NULLIF(btrim(NEW.evidence_reference),'') IS NULL) THEN
   RAISE EXCEPTION 'Settlement evidence requirements are missing or unsatisfied.' USING ERRCODE='23514';
  END IF;
 END IF;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION private.tuition_payment_correction_settlement_event_guard() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_correction_settlement_event_guard() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER tuition_payment_correction_settlement_event_guard
 BEFORE INSERT OR UPDATE OR DELETE ON public.tuition_payment_correction_settlement_events
 FOR EACH ROW EXECUTE FUNCTION private.tuition_payment_correction_settlement_event_guard();

CREATE OR REPLACE FUNCTION private.tuition_payment_correction_settlement_event_immutable()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
BEGIN RAISE EXCEPTION 'Tuition correction settlement events are immutable.' USING ERRCODE='23514'; END;
$function$;
ALTER FUNCTION private.tuition_payment_correction_settlement_event_immutable() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_correction_settlement_event_immutable() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER tuition_payment_correction_settlement_event_immutable
 BEFORE UPDATE OR DELETE ON public.tuition_payment_correction_settlement_events
 FOR EACH ROW EXECUTE FUNCTION private.tuition_payment_correction_settlement_event_immutable();

CREATE OR REPLACE FUNCTION public.record_tuition_payment_correction_execution(
 p_correction_event uuid,p_execution_reference text,p_evidence_reference text,p_executed_at timestamptz
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE v_event public.tuition_payment_correction_events%ROWTYPE;v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','record_payment_correction_execution')
  OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN
  RAISE EXCEPTION 'Payment-correction execution permission required.' USING ERRCODE='42501';
 END IF;
 IF p_correction_event IS NULL OR p_execution_reference IS NULL
  OR length(btrim(p_execution_reference)) NOT BETWEEN 1 AND 120
  OR (p_evidence_reference IS NOT NULL AND length(p_evidence_reference)>1024)
  OR p_executed_at IS NULL THEN RAISE EXCEPTION 'Execution reference, date and valid correction event are required.' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_event FROM public.tuition_payment_correction_events WHERE id=p_correction_event FOR UPDATE;
 IF v_event.id IS NULL OR v_event.predates_settlement_workflow OR v_event.event_type NOT IN('refund','payment_reversal') THEN
  RAISE EXCEPTION 'Approved refund or payment-reversal event not found.' USING ERRCODE='P0002';
 END IF;
 INSERT INTO public.tuition_payment_correction_settlement_events(correction_event_id,action,execution_reference,evidence_reference,event_at,actor_id)
 VALUES(v_event.id,'execution_recorded',btrim(p_execution_reference),NULLIF(btrim(p_evidence_reference),''),p_executed_at,auth.uid())
 RETURNING id INTO v_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'TUITION_PAYMENT_CORRECTION_EXECUTION_RECORDED','tuition','tuition_payment_correction_settlement_events',v_id,
  'Execution of an approved Tuition payment correction recorded',
  jsonb_build_object('correction_event_id',v_event.id,'execution_reference',btrim(p_execution_reference),'executed_at',p_executed_at));
 RETURN v_id;
END;
$function$;
ALTER FUNCTION public.record_tuition_payment_correction_execution(uuid,text,text,timestamptz) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_tuition_payment_correction_execution(uuid,text,text,timestamptz) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.record_tuition_payment_correction_execution(uuid,text,text,timestamptz) TO authenticated;

CREATE OR REPLACE FUNCTION public.confirm_tuition_payment_correction_settlement(
 p_execution_event uuid,p_outcome text,p_decision_reference text,p_evidence_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE v_execution public.tuition_payment_correction_settlement_events%ROWTYPE;
 v_correction public.tuition_payment_correction_events%ROWTYPE;v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','confirm_payment_correction_settlement')
  OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN
  RAISE EXCEPTION 'Payment-correction settlement confirmation permission required.' USING ERRCODE='42501';
 END IF;
 IF p_execution_event IS NULL OR p_outcome IS NULL OR p_outcome NOT IN('confirmed','failed')
  OR p_decision_reference IS NULL OR length(btrim(p_decision_reference)) NOT BETWEEN 1 AND 120
  OR (p_evidence_reference IS NOT NULL AND length(p_evidence_reference)>1024) THEN
  RAISE EXCEPTION 'A valid execution attempt, settlement outcome and decision reference are required.' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_execution FROM public.tuition_payment_correction_settlement_events
  WHERE id=p_execution_event AND action='execution_recorded' FOR UPDATE;
 IF v_execution.id IS NULL THEN RAISE EXCEPTION 'Execution attempt not found.' USING ERRCODE='P0002'; END IF;
 SELECT * INTO v_correction FROM public.tuition_payment_correction_events WHERE id=v_execution.correction_event_id FOR UPDATE;
 INSERT INTO public.tuition_payment_correction_settlement_events(correction_event_id,action,parent_event_id,decision_reference,evidence_reference,event_at,actor_id)
 VALUES(v_correction.id,CASE p_outcome WHEN 'confirmed' THEN 'settlement_confirmed' ELSE 'settlement_failed' END,
  v_execution.id,btrim(p_decision_reference),NULLIF(btrim(p_evidence_reference),''),now(),auth.uid())
 RETURNING id INTO v_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),CASE p_outcome WHEN 'confirmed' THEN 'TUITION_PAYMENT_CORRECTION_SETTLEMENT_CONFIRMED' ELSE 'TUITION_PAYMENT_CORRECTION_SETTLEMENT_FAILED' END,
  'tuition','tuition_payment_correction_settlement_events',v_id,
  CASE p_outcome WHEN 'confirmed' THEN 'Tuition payment correction settlement independently confirmed' ELSE 'Tuition payment correction settlement attempt failed' END,
  jsonb_build_object('correction_event_id',v_correction.id,'execution_event_id',v_execution.id,'decision_reference',btrim(p_decision_reference)));
 RETURN v_id;
END;
$function$;
ALTER FUNCTION public.confirm_tuition_payment_correction_settlement(uuid,text,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.confirm_tuition_payment_correction_settlement(uuid,text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.confirm_tuition_payment_correction_settlement(uuid,text,text,text) TO authenticated;

CREATE OR REPLACE FUNCTION private.tuition_payment_correction_effective_amount(p_payment uuid,p_type text)
RETURNS numeric LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $function$
 SELECT COALESCE(sum(e.amount),0)
 FROM public.tuition_payment_correction_events e
 WHERE e.payment_id=p_payment AND e.event_type=p_type
  AND (e.predates_settlement_workflow OR private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='approval'
   OR EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x
    WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed'));
$function$;
ALTER FUNCTION private.tuition_payment_correction_effective_amount(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_correction_effective_amount(uuid,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.tuition_payment_net_paid_for_installment(p_installment uuid)
RETURNS numeric LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $function$
 SELECT
  COALESCE((SELECT sum(p.amount) FROM public.tuition_payments p WHERE p.installment_id=p_installment),0)
  - COALESCE((SELECT sum(e.amount) FROM public.tuition_payment_correction_events e
    JOIN public.tuition_payments p ON p.id=e.payment_id
    WHERE p.installment_id=p_installment AND e.event_type IN('refund','payment_reversal')
     AND (e.predates_settlement_workflow OR private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='approval'
      OR EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x
       WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed'))),0);
$function$;
ALTER FUNCTION private.tuition_payment_net_paid_for_installment(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_payment_net_paid_for_installment(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.tuition_payment_net_paid_for_installment(uuid) TO authenticated;

-- Update receipt detail to show only financially effective corrections as refunded/reversed.
CREATE OR REPLACE FUNCTION public.get_tuition_receipt(p_payment uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE refunded numeric;reversed numeric;refund_pending boolean;reversal_pending boolean;v_receipt_status text;result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501'; END IF;
 SELECT private.tuition_payment_correction_effective_amount(p_payment,'refund') INTO refunded;
 SELECT private.tuition_payment_correction_effective_amount(p_payment,'payment_reversal') INTO reversed;
 SELECT EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e
  WHERE e.payment_id=p_payment AND e.event_type='refund'
   AND NOT e.predates_settlement_workflow AND private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='settlement_confirmation'
   AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed'))
 INTO refund_pending;
 SELECT EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e
  WHERE e.payment_id=p_payment AND e.event_type='payment_reversal'
   AND NOT e.predates_settlement_workflow AND private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='settlement_confirmation'
   AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed'))
 INTO reversal_pending;
 SELECT CASE WHEN EXISTS(SELECT 1 FROM public.tuition_payment_correction_events WHERE payment_id=p_payment AND event_type='receipt_void') THEN 'voided'
  WHEN reversed>0 THEN 'reversed' WHEN refunded>0 AND refunded>=(SELECT amount FROM public.tuition_payments WHERE id=p_payment) THEN 'refunded'
  WHEN refund_pending AND refunded>0 THEN 'partially_refunded_pending_settlement' WHEN refunded>0 THEN 'partially_refunded' WHEN reversal_pending THEN 'reversal_pending_settlement' WHEN refund_pending THEN 'refund_pending_settlement' ELSE 'valid' END INTO v_receipt_status;
 SELECT jsonb_build_object('receipt_number',p.receipt_number,'payment_id',p.id,'payment_date',p.payment_date,
  'amount',p.amount::text,'currency',p.currency,'payment_method',p.payment_method,'reference_number',p.reference_number,
  'received_by',p.received_by,'student_number',s.student_number,'student_name',s.full_name,'academic_year',a.academic_year,
  'faculty_name',e.faculty_name,'department_name',e.department_name,'study_mode',e.study_mode,
  'installment_label',i.label,'installment_amount',i.original_amount::text,'receipt_status',v_receipt_status,
  'refunded_amount',refunded::text,'reversed_amount',reversed::text,'refund_pending_settlement',refund_pending,'reversal_pending_settlement',reversal_pending,'net_amount',(p.amount-refunded-reversed)::text)
 INTO result
 FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
 JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
 JOIN public.student_enrollments e ON e.id=a.enrollment_id WHERE p.id=p_payment;
 IF result IS NULL THEN RAISE EXCEPTION 'Receipt not found.' USING ERRCODE='P0002'; END IF;
 RETURN result;
END;
$function$;
ALTER FUNCTION public.get_tuition_receipt(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_receipt(uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_receipt(uuid) TO authenticated;

-- Receipt register totals now use the same policy-aware effective amount helper.
CREATE OR REPLACE FUNCTION public.get_tuition_receipt_register(p_query text DEFAULT NULL,p_year text DEFAULT NULL,p_start date DEFAULT NULL,p_end date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE rows jsonb;total bigint;by_currency jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Receipt register permission denied' USING ERRCODE='42501'; END IF;
 IF (p_query IS NOT NULL AND length(p_query)>80) OR (p_year IS NOT NULL AND p_year !~ '^[0-9]{4}-[0-9]{4}$')
  OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid receipt filters.' USING ERRCODE='22023'; END IF;
 WITH pt AS (
  SELECT p.id,p.receipt_number,p.amount,p.currency,p.payment_date,p.payment_method,p.reference_number,p.installment_id,
   private.tuition_payment_correction_effective_amount(p.id,'refund') refunded,
   private.tuition_payment_correction_effective_amount(p.id,'payment_reversal') reversed,
   EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='receipt_void') voided,
   EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='refund'
    AND NOT e.predates_settlement_workflow AND private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='settlement_confirmation'
    AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed')) refund_pending,
   EXISTS(SELECT 1 FROM public.tuition_payment_correction_events e WHERE e.payment_id=p.id AND e.event_type='payment_reversal'
    AND NOT e.predates_settlement_workflow AND private.tuition_payment_correction_effective_stage(e.policy_setting_id,e.event_type)='settlement_confirmation'
    AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events x WHERE x.correction_event_id=e.id AND x.action='settlement_confirmed')) reversal_pending
  FROM public.tuition_payments p
 )
 SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.payment_date DESC,x.receipt_number),'[]'::jsonb) INTO rows
 FROM (
  SELECT p.id AS receipt_id,p.receipt_number,p.amount::text AS amount,p.currency,p.payment_date,p.payment_method,p.reference_number,
   p.refunded::text AS refunded_amount,p.reversed::text AS reversed_amount,(p.amount-p.refunded-p.reversed)::text AS net_amount,
   CASE WHEN p.voided THEN 'voided' WHEN p.reversed>0 THEN 'reversed' WHEN p.refunded>0 AND p.refunded>=p.amount THEN 'refunded'
    WHEN p.refund_pending AND p.refunded>0 THEN 'partially_refunded_pending_settlement' WHEN p.refunded>0 THEN 'partially_refunded' WHEN p.reversal_pending THEN 'reversal_pending_settlement' WHEN p.refund_pending THEN 'refund_pending_settlement' ELSE 'valid' END AS receipt_status,
   s.student_number,s.full_name,a.academic_year,e.faculty_name,e.department_name,e.study_mode,i.label AS installment_label
  FROM pt p JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
  JOIN public.student_enrollments e ON e.id=a.enrollment_id
  WHERE (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%' OR p.receipt_number ILIKE '%'||p_query||'%')
   AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
  ORDER BY p.payment_date DESC,p.receipt_number LIMIT 500
 ) x;
 SELECT count(*) INTO total FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
 JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
 WHERE (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%' OR p.receipt_number ILIKE '%'||p_query||'%')
  AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end);
 WITH pt AS (
  SELECT p.id,p.amount,p.currency,
   private.tuition_payment_correction_effective_amount(p.id,'refund') refunded,
   private.tuition_payment_correction_effective_amount(p.id,'payment_reversal') reversed
  FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
  WHERE (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%' OR p.receipt_number ILIKE '%'||p_query||'%')
   AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
 )
 SELECT COALESCE(jsonb_agg(jsonb_build_object('currency',x.currency,'gross_collected',x.gross::text,
  'refunded',x.refunded::text,'reversed',x.reversed::text,'net_collected',(x.gross-x.refunded-x.reversed)::text) ORDER BY x.currency),'[]'::jsonb)
 INTO by_currency FROM (SELECT currency,sum(amount) gross,sum(refunded) refunded,sum(reversed) reversed FROM pt GROUP BY currency) x;
 RETURN jsonb_build_object('rows',rows,'count',total,'by_currency',by_currency);
END;
$function$;
ALTER FUNCTION public.get_tuition_receipt_register(text,text,date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_receipt_register(text,text,date,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_receipt_register(text,text,date,date) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_tuition_payment_correction_requests(p_status text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE rows jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501'; END IF;
 IF p_status IS NOT NULL AND p_status NOT IN('pending','approved','rejected','cancelled') THEN RAISE EXCEPTION 'Invalid status.' USING ERRCODE='22023'; END IF;
 SELECT COALESCE(jsonb_agg(to_jsonb(x) ORDER BY x.created_at DESC),'[]'::jsonb) INTO rows
 FROM (
  SELECT r.id,r.payment_id,r.request_type,r.requested_amount::text AS amount,r.currency,r.refund_method,r.reason_code,r.reason_details,
   r.policy_reference,r.supporting_document_reference,r.settlement_evidence_reference,r.request_date,r.status,r.requested_by,
   r.reviewed_by,r.reviewed_at,r.approval_reference,r.rejection_reason,r.created_at,
   p.receipt_number,p.amount::text AS original_payment_amount,p.payment_date,s.student_number,s.full_name,i.label AS installment_label,
   ce.id AS correction_event_id,
   private.tuition_payment_correction_policy_boolean(r.policy_setting_id,'require_settlement_evidence') AS requires_settlement_evidence,
   latest.execution_event_id,latest.execution_reference,latest.execution_at,latest.execution_actor_id,
   COALESCE(latest.settlement_status,CASE WHEN ce.id IS NULL OR ce.event_type='receipt_void' THEN NULL WHEN ce.predates_settlement_workflow THEN 'effective_on_approval' WHEN private.tuition_payment_correction_effective_stage(ce.policy_setting_id,ce.event_type)='approval' THEN 'effective_on_approval' ELSE 'awaiting_execution' END) AS settlement_status,
   (r.status='pending' AND r.requested_by=auth.uid()) AS can_cancel,
   (r.status='pending' AND public.has_permission('tuition','approve_payment_corrections') AND r.requested_by<>auth.uid()) AS can_approve,
   (ce.id IS NOT NULL AND NOT ce.predates_settlement_workflow AND COALESCE(private.tuition_payment_correction_effective_stage(ce.policy_setting_id,ce.event_type),'') IN('approval','settlement_confirmation')
    AND (latest.execution_event_id IS NULL OR latest.settlement_status='failed') AND NOT EXISTS(SELECT 1 FROM public.tuition_payment_correction_settlement_events z WHERE z.correction_event_id=ce.id AND z.action='settlement_confirmed')
    AND public.has_permission('tuition','record_payment_correction_execution')) AS can_execute,
   (latest.execution_event_id IS NOT NULL AND latest.settlement_status='awaiting_confirmation'
    AND latest.execution_actor_id<>auth.uid() AND public.has_permission('tuition','confirm_payment_correction_settlement')) AS can_confirm
  FROM public.tuition_payment_correction_requests r
  JOIN public.tuition_payments p ON p.id=r.payment_id
  JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id
  JOIN public.students s ON s.id=a.student_id
  LEFT JOIN public.tuition_payment_correction_events ce ON ce.request_id=r.id
  LEFT JOIN LATERAL (
   SELECT x.id AS execution_event_id,x.execution_reference,x.event_at AS execution_at,x.actor_id AS execution_actor_id,
    CASE WHEN d.action='settlement_confirmed' THEN 'settled' WHEN d.action='settlement_failed' THEN 'failed'
     WHEN x.id IS NOT NULL THEN 'awaiting_confirmation' ELSE NULL END AS settlement_status
   FROM public.tuition_payment_correction_settlement_events x
   LEFT JOIN public.tuition_payment_correction_settlement_events d ON d.parent_event_id=x.id
   WHERE x.correction_event_id=ce.id AND x.action='execution_recorded'
   ORDER BY (d.id IS NULL OR d.action='settlement_confirmed') DESC,x.created_at DESC,x.id DESC LIMIT 1
  ) latest ON true
  WHERE (p_status IS NULL OR r.status=p_status)
   AND (public.has_permission('tuition','approve_payment_corrections') OR r.requested_by=auth.uid()
    OR (ce.event_type IN('refund','payment_reversal') AND NOT ce.predates_settlement_workflow AND
      (public.has_permission('tuition','record_payment_correction_execution')
       OR public.has_permission('tuition','confirm_payment_correction_settlement'))))
 ) x;
 RETURN jsonb_build_object('rows',rows,'count',jsonb_array_length(rows));
END;
$function$;
ALTER FUNCTION public.get_tuition_payment_correction_requests(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_tuition_payment_correction_requests(text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_payment_correction_requests(text) TO authenticated;

REVOKE ALL ON FUNCTION public.get_tuition_receipt(uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.get_tuition_receipt(uuid) TO authenticated;
