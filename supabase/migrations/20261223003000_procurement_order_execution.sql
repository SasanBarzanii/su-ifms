INSERT INTO public.permissions(module,action,description) VALUES
 ('procurement','submit','Submit configured purchase orders for review'),
 ('procurement','approve','Independently decide purchase orders at the regular approval level'),
 ('procurement','approve_high','Independently decide purchase orders at the higher approval level'),
 ('procurement','receive','Record receipt of goods or services on approved purchase orders'),
 ('procurement','cancel','Cancel eligible purchase orders and release unused reservations or commitments')
ON CONFLICT (module,action) DO NOTHING;

ALTER TABLE public.purchase_orders
 ADD COLUMN workflow_policy_id uuid REFERENCES public.institutional_policy_settings(id),
 ADD COLUMN options_policy_id uuid REFERENCES public.institutional_policy_settings(id),
 ADD COLUMN payment_terms text,
 ADD COLUMN budget_allocation_id uuid REFERENCES private.budget_allocations(id),
 ADD COLUMN budget_reservation_id uuid REFERENCES private.budget_source_events(id),
 ADD COLUMN budget_commitment_id uuid REFERENCES private.budget_source_events(id),
 ADD COLUMN workflow_total numeric(20,2),
 ADD COLUMN submitted_by uuid REFERENCES auth.users(id),
 ADD COLUMN approved_by uuid REFERENCES auth.users(id),
 ADD COLUMN approved_at timestamptz;

CREATE TABLE private.purchase_order_lines (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 order_id uuid NOT NULL REFERENCES public.purchase_orders(id),
 position int NOT NULL,
 description text NOT NULL CHECK (length(btrim(description)) BETWEEN 1 AND 300),
 unit text NOT NULL CHECK (length(btrim(unit)) BETWEEN 1 AND 60),
 quantity numeric(20,6) NOT NULL CHECK (quantity>0),
 unit_price numeric(20,2) NOT NULL CHECK (unit_price>=0),
 net_amount numeric(20,2) NOT NULL CHECK (net_amount>=0),
 gross_amount numeric(20,2) NOT NULL CHECK (gross_amount>=net_amount),
 UNIQUE(order_id,position)
);
CREATE TABLE private.purchase_receipts (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 order_id uuid NOT NULL REFERENCES public.purchase_orders(id),
 reference text NOT NULL CHECK (length(btrim(reference)) BETWEEN 1 AND 160),
 received_on date NOT NULL,
 evidence text,
 received_by uuid NOT NULL REFERENCES auth.users(id),
 recorded_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(order_id,reference)
);
CREATE TABLE private.purchase_receipt_lines (
 receipt_id uuid NOT NULL REFERENCES private.purchase_receipts(id),
 order_line_id uuid NOT NULL REFERENCES private.purchase_order_lines(id),
 quantity numeric(20,6) NOT NULL CHECK (quantity>0),
 PRIMARY KEY(receipt_id,order_line_id)
);
CREATE INDEX purchase_receipt_lines_by_order_line ON private.purchase_receipt_lines(order_line_id);
CREATE TABLE private.purchase_order_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 order_id uuid NOT NULL REFERENCES public.purchase_orders(id),
 action text NOT NULL,
 reference text,
 actor uuid NOT NULL REFERENCES auth.users(id),
 occurred_at timestamptz NOT NULL DEFAULT now(),
 policy_id uuid REFERENCES public.institutional_policy_settings(id)
);
CREATE INDEX purchase_order_events_by_order ON private.purchase_order_events(order_id,occurred_at);
ALTER TABLE private.purchase_order_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_order_lines FORCE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_receipts FORCE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_receipt_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_receipt_lines FORCE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_order_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_order_events FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.purchase_order_lines,private.purchase_receipts,private.purchase_receipt_lines,private.purchase_order_events
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.validate_procurement_workflow()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE policy jsonb; rule record;
BEGIN
 policy := NEW.value_text::jsonb;
 IF NEW.value_type<>'json' OR jsonb_typeof(policy->'currencies') IS DISTINCT FROM 'object'
    OR policy->'currencies'='{}'::jsonb
    OR COALESCE(policy->>'quantity_scale','') !~ '^[0-6]$'
    OR COALESCE(policy->>'rounding','') NOT IN ('exact','round_2')
    OR jsonb_typeof(policy->'allow_partial_receipts') IS DISTINCT FROM 'boolean'
    OR jsonb_typeof(policy->'require_receipt_evidence') IS DISTINCT FROM 'boolean'
    OR jsonb_typeof(policy->'independent_receiver') IS DISTINCT FROM 'boolean' THEN
   RAISE EXCEPTION 'procurement_policy_required' USING ERRCODE='23514';
 END IF;
 FOR rule IN SELECT key,value FROM jsonb_each(policy->'currencies') LOOP
   IF NOT EXISTS(SELECT 1 FROM public.currencies WHERE currency_code=rule.key)
      OR COALESCE(rule.value->>'tax_percent','') !~ '^[0-9]{1,3}([.][0-9]{1,6})?$'
      OR (rule.value->>'tax_percent')::numeric>100
      OR NOT rule.value ? 'high_approval_from'
      OR (rule.value->'high_approval_from'<>'null'::jsonb AND
        (COALESCE(rule.value->>'high_approval_from','') !~ '^[0-9]{1,18}([.][0-9]{1,2})?$'
          OR (rule.value->>'high_approval_from')::numeric<=0)) THEN
     RAISE EXCEPTION 'procurement_policy_required' USING ERRCODE='23514';
   END IF;
 END LOOP;
 RETURN NEW;
END
$$;
CREATE TRIGGER validate_procurement_workflow BEFORE INSERT OR UPDATE OF status ON public.institutional_policy_settings
FOR EACH ROW WHEN (NEW.setting_key='procurement.workflow' AND NEW.status='active')
EXECUTE FUNCTION private.validate_procurement_workflow();

CREATE FUNCTION private.round_procurement_amount(p_amount numeric,p_rule text)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
 IF p_rule='round_2' THEN RETURN round(p_amount,2); END IF;
 IF p_rule='exact' AND p_amount=trunc(p_amount,2) THEN RETURN p_amount; END IF;
 RAISE EXCEPTION 'procurement_precision' USING ERRCODE='23514';
END
$$;

CREATE FUNCTION private.purchase_order_operation(p_order uuid,p_action text,p_data jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 job public.purchase_orders%ROWTYPE;
 supplier public.suppliers%ROWTYPE;
 policy public.institutional_policy_settings%ROWTYPE;
 catalogue_id uuid;
 config jsonb;
 currency_rule jsonb;
 event_ref text:=NULLIF(btrim(p_data->>'reference'),'');
 terms text:=NULLIF(btrim(p_data->>'payment_terms'),'');
 allocation uuid:=(p_data->>'allocation_id')::uuid;
 reservation uuid;
 commitment uuid;
 op_permission text;
 entry record;
 order_line private.purchase_order_lines%ROWTYPE;
 item_quantity numeric;
 price numeric;
 net numeric;
 gross numeric;
 total numeric:=0;
 threshold numeric;
 receipt private.purchase_receipts%ROWTYPE;
 receipt_id uuid;
 receipt_date date;
 evidence text;
 remaining numeric;
 fully_received boolean;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('procurement','view') THEN
   RAISE EXCEPTION 'procurement_forbidden' USING ERRCODE='42501';
 END IF;
 op_permission := CASE p_action WHEN 'save_lines' THEN 'create' WHEN 'submit' THEN 'submit'
   WHEN 'approve' THEN 'approve' WHEN 'reject' THEN 'approve' WHEN 'cancel' THEN 'cancel' WHEN 'receive' THEN 'receive' END;
 IF op_permission IS NULL OR (NOT public.has_permission('procurement',op_permission)
   AND NOT (op_permission='approve' AND public.has_permission('procurement','approve_high'))) THEN
   RAISE EXCEPTION 'procurement_forbidden' USING ERRCODE='42501';
 END IF;
 IF length(event_ref)>160 THEN RAISE EXCEPTION 'procurement_invalid' USING ERRCODE='22023'; END IF;
 SELECT * INTO job FROM public.purchase_orders WHERE id=p_order FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'procurement_missing' USING ERRCODE='P0002'; END IF;

 IF p_action='save_lines' THEN
   IF job.status<>'draft' OR job.created_by<>actor THEN RAISE EXCEPTION 'procurement_forbidden' USING ERRCODE='42501'; END IF;
   IF jsonb_typeof(p_data->'lines') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'procurement_lines' USING ERRCODE='22023'; END IF;
   IF jsonb_array_length(p_data->'lines') NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'procurement_lines' USING ERRCODE='22023'; END IF;
   IF terms IS NULL OR NOT private.procurement_policy_option_allowed('payment_terms',terms,job.order_date) THEN
     RAISE EXCEPTION 'procurement_terms' USING ERRCODE='23514';
   END IF;
   DELETE FROM private.purchase_order_lines WHERE order_id=p_order;
   FOR entry IN SELECT value,ordinality FROM jsonb_array_elements(p_data->'lines') WITH ORDINALITY LOOP
     item_quantity := (entry.value->>'quantity')::numeric;
     price := (entry.value->>'unit_price')::numeric;
     IF item_quantity IS NULL OR item_quantity NOT BETWEEN 0.000001 AND 99999999999999.999999
        OR item_quantity<>trunc(item_quantity,6) OR price IS NULL OR price NOT BETWEEN 0 AND 999999999999999999.99
        OR price<>trunc(price,2) THEN RAISE EXCEPTION 'procurement_precision' USING ERRCODE='23514'; END IF;
     INSERT INTO private.purchase_order_lines(order_id,position,description,unit,quantity,unit_price,net_amount,gross_amount)
     VALUES(p_order,entry.ordinality,btrim(entry.value->>'description'),btrim(entry.value->>'unit'),item_quantity,price,0,0);
   END LOOP;
   UPDATE public.purchase_orders SET payment_terms=terms,budget_allocation_id=allocation WHERE id=p_order;

 ELSIF p_action='submit' THEN
   IF job.status='submitted' AND job.submitted_by=actor THEN RETURN p_order; END IF;
   IF job.status<>'draft' OR job.order_date>CURRENT_DATE OR event_ref IS NULL THEN
     RAISE EXCEPTION 'procurement_transition' USING ERRCODE='23514';
   END IF;
   SELECT * INTO policy FROM public.institutional_policy_settings s
    WHERE s.setting_key='procurement.workflow' AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
      AND job.order_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
    ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
   SELECT s.id INTO catalogue_id FROM public.institutional_policy_settings s
    WHERE s.setting_key='procurement.options' AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
      AND job.order_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
    ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
   config := policy.value_text::jsonb;
   currency_rule := config->'currencies'->job.currency_code;
   IF policy.id IS NULL OR catalogue_id IS NULL OR currency_rule IS NULL
      OR NOT private.procurement_policy_option_allowed('payment_terms',job.payment_terms,job.order_date)
      OR NOT private.procurement_policy_option_allowed('procurement_methods',job.procurement_method,job.order_date)
      OR NOT private.procurement_policy_option_allowed('purchasing_categories',job.purchasing_category,job.order_date)
      OR NOT private.procurement_policy_option_allowed('currencies',job.currency_code,job.order_date) THEN
     RAISE EXCEPTION 'procurement_policy_required' USING ERRCODE='23514';
   END IF;
   SELECT * INTO supplier FROM public.suppliers WHERE id=job.supplier_id AND is_active FOR SHARE;
   IF supplier.id IS NULL OR NOT private.procurement_supplier_requirements_met(
        supplier.email,supplier.phone,supplier.address,supplier.tax_id,job.order_date) THEN
     RAISE EXCEPTION 'procurement_supplier' USING ERRCODE='23514';
   END IF;
   FOR order_line IN SELECT * FROM private.purchase_order_lines WHERE order_id=p_order ORDER BY position LOOP
     IF order_line.quantity<>trunc(order_line.quantity,(config->>'quantity_scale')::int) THEN
       RAISE EXCEPTION 'procurement_precision' USING ERRCODE='23514';
     END IF;
     net:=private.round_procurement_amount(order_line.quantity*order_line.unit_price,config->>'rounding');
     gross:=net+private.round_procurement_amount(net*(currency_rule->>'tax_percent')::numeric/100,config->>'rounding');
     UPDATE private.purchase_order_lines SET net_amount=net,gross_amount=gross WHERE id=order_line.id;
     total:=total+gross;
   END LOOP;
   IF total<=0 THEN RAISE EXCEPTION 'procurement_lines' USING ERRCODE='23514'; END IF;
   reservation:=private.record_budget_source_event('purchase_order',p_order,'reserve',job.budget_allocation_id,
     NULL,job.currency_code,total,job.order_date);
   UPDATE public.purchase_orders SET status='submitted',workflow_policy_id=policy.id,options_policy_id=catalogue_id,
     workflow_total=total,budget_reservation_id=reservation,submitted_by=actor WHERE id=p_order;

 ELSIF p_action IN ('approve','reject') THEN
   IF p_action='approve' AND job.status='approved' AND job.approved_by=actor THEN RETURN p_order; END IF;
   IF job.status<>'submitted' OR event_ref IS NULL THEN RAISE EXCEPTION 'procurement_transition' USING ERRCODE='23514'; END IF;
   IF actor IN (job.created_by,job.submitted_by) THEN RAISE EXCEPTION 'procurement_independent' USING ERRCODE='42501'; END IF;
   SELECT * INTO policy FROM public.institutional_policy_settings WHERE id=job.workflow_policy_id;
   threshold:=(policy.value_text::jsonb->'currencies'->job.currency_code->>'high_approval_from')::numeric;
   op_permission:=CASE WHEN job.workflow_total>=threshold THEN 'approve_high' ELSE 'approve' END;
   IF NOT public.has_permission('procurement',op_permission) THEN RAISE EXCEPTION 'procurement_independent' USING ERRCODE='42501'; END IF;
   IF p_action='approve' THEN
     IF job.budget_reservation_id IS NOT NULL THEN
       commitment:=private.record_budget_source_event('purchase_order',p_order,'commit',job.budget_allocation_id,
         job.budget_reservation_id,job.currency_code,job.workflow_total,CURRENT_DATE);
     END IF;
     UPDATE public.purchase_orders SET status='approved',approved_by=actor,approved_at=now(),
       budget_commitment_id=commitment WHERE id=p_order;
   ELSE
     IF job.budget_reservation_id IS NOT NULL THEN
       PERFORM private.record_budget_source_event('purchase_order',p_order,'release_reservation',job.budget_allocation_id,
         job.budget_reservation_id,job.currency_code,job.workflow_total,CURRENT_DATE);
     END IF;
     UPDATE public.purchase_orders SET status='cancelled' WHERE id=p_order;
   END IF;

 ELSIF p_action='cancel' THEN
   IF job.status='cancelled' THEN RETURN p_order; END IF;
   IF job.status NOT IN ('draft','submitted','approved') OR event_ref IS NULL
      OR EXISTS(SELECT 1 FROM private.purchase_receipts WHERE order_id=p_order) THEN
     RAISE EXCEPTION 'procurement_transition' USING ERRCODE='23514';
   END IF;
   IF job.status='submitted' AND job.budget_reservation_id IS NOT NULL THEN
     PERFORM private.record_budget_source_event('purchase_order',p_order,'release_reservation',job.budget_allocation_id,
       job.budget_reservation_id,job.currency_code,job.workflow_total,CURRENT_DATE);
   ELSIF job.status='approved' AND job.budget_commitment_id IS NOT NULL THEN
     PERFORM private.record_budget_source_event('purchase_order',p_order,'release_commitment',job.budget_allocation_id,
       job.budget_commitment_id,job.currency_code,job.workflow_total,CURRENT_DATE);
   END IF;
   UPDATE public.purchase_orders SET status='cancelled' WHERE id=p_order;

 ELSIF p_action='receive' THEN
   receipt_date:=(p_data->>'received_on')::date;
   evidence:=NULLIF(btrim(p_data->>'evidence'),'');
   SELECT * INTO receipt FROM private.purchase_receipts WHERE order_id=p_order AND reference=event_ref;
   IF receipt.id IS NOT NULL THEN
     IF receipt.received_by<>actor OR receipt.received_on IS DISTINCT FROM receipt_date OR receipt.evidence IS DISTINCT FROM evidence
       OR jsonb_typeof(p_data->'lines') IS DISTINCT FROM 'array'
       OR jsonb_array_length(p_data->'lines')<>(SELECT count(*) FROM private.purchase_receipt_lines x WHERE x.receipt_id=receipt.id)
       OR EXISTS(SELECT 1 FROM private.purchase_receipt_lines l WHERE l.receipt_id=receipt.id AND NOT EXISTS (
          SELECT 1 FROM jsonb_array_elements(p_data->'lines') x WHERE (x->>'id')::uuid=l.order_line_id AND (x->>'quantity')::numeric=l.quantity))
       THEN RAISE EXCEPTION 'procurement_duplicate_receipt' USING ERRCODE='23505';
     END IF;
     RETURN receipt.id;
   END IF;
   SELECT * INTO policy FROM public.institutional_policy_settings WHERE id=job.workflow_policy_id;
   config:=policy.value_text::jsonb;
   IF job.status<>'approved' OR event_ref IS NULL OR receipt_date IS NULL
     OR receipt_date NOT BETWEEN GREATEST(job.order_date,job.approved_at::date) AND CURRENT_DATE THEN
     RAISE EXCEPTION 'procurement_transition' USING ERRCODE='23514';
   END IF;
   IF config->>'independent_receiver'='true' AND actor IN(job.created_by,job.submitted_by,job.approved_by) THEN
     RAISE EXCEPTION 'procurement_independent' USING ERRCODE='42501';
   END IF;
   IF (config->>'require_receipt_evidence'='true' AND evidence IS NULL) OR length(evidence)>500 THEN
     RAISE EXCEPTION 'procurement_evidence' USING ERRCODE='23514';
   END IF;
   IF jsonb_typeof(p_data->'lines') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'procurement_lines' USING ERRCODE='22023'; END IF;
   IF jsonb_array_length(p_data->'lines') NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'procurement_lines' USING ERRCODE='22023'; END IF;
   INSERT INTO private.purchase_receipts(order_id,reference,received_on,evidence,received_by)
   VALUES(p_order,event_ref,receipt_date,evidence,actor) RETURNING id INTO receipt_id;
   FOR entry IN SELECT value FROM jsonb_array_elements(p_data->'lines') LOOP
     SELECT * INTO order_line FROM private.purchase_order_lines WHERE id=(entry.value->>'id')::uuid AND order_id=p_order;
     item_quantity:=(entry.value->>'quantity')::numeric;
     SELECT order_line.quantity-COALESCE(sum(quantity),0) INTO remaining
     FROM private.purchase_receipt_lines WHERE order_line_id=order_line.id;
     IF order_line.id IS NULL OR item_quantity IS NULL OR item_quantity NOT BETWEEN 0.000001 AND remaining
        OR item_quantity<>trunc(item_quantity,(config->>'quantity_scale')::int) THEN
       RAISE EXCEPTION 'procurement_receipt_quantity' USING ERRCODE='23514';
     END IF;
     INSERT INTO private.purchase_receipt_lines(receipt_id,order_line_id,quantity) VALUES(receipt_id,order_line.id,item_quantity);
   END LOOP;
   SELECT NOT EXISTS(
     SELECT 1 FROM private.purchase_order_lines l WHERE l.order_id=p_order AND l.quantity>
       (SELECT COALESCE(sum(r.quantity),0) FROM private.purchase_receipt_lines r WHERE r.order_line_id=l.id))
   INTO fully_received;
   IF NOT fully_received AND config->>'allow_partial_receipts' IS DISTINCT FROM 'true' THEN
     RAISE EXCEPTION 'procurement_receipt_quantity' USING ERRCODE='23514';
   END IF;
   IF fully_received THEN UPDATE public.purchase_orders SET status='completed' WHERE id=p_order; END IF;
 END IF;
 INSERT INTO private.purchase_order_events(order_id,action,reference,actor,policy_id)
 VALUES(p_order,p_action,event_ref,actor,COALESCE(policy.id,job.workflow_policy_id));
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,p_action,'procurement','purchase_orders',p_order,'Processed a purchase order workflow event.',
   jsonb_build_object('policy_id',COALESCE(policy.id,job.workflow_policy_id),'receipt_id',receipt_id,'reference',event_ref));
 RETURN COALESCE(receipt_id,p_order);
END;
$$;

CREATE FUNCTION private.read_purchase_order_workflow(p_order uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('procurement','view') THEN
   RAISE EXCEPTION 'procurement_forbidden' USING ERRCODE='42501';
 END IF;
 SELECT jsonb_build_object('id',p.id,'status',p.status,'number',p.po_number,'currency',p.currency_code,
  'total',p.workflow_total::text,'payment_terms',p.payment_terms,'allocation_id',p.budget_allocation_id,
  'maker',p.created_by=auth.uid(),'submitter',p.submitted_by=auth.uid(),'approver',p.approved_by=auth.uid(),
  'lines',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
    SELECT l.id,l.position,l.description,l.unit,l.quantity::text,l.unit_price::text,l.gross_amount::text,
      (l.quantity-(SELECT COALESCE(sum(r.quantity),0) FROM private.purchase_receipt_lines r WHERE r.order_line_id=l.id))::text AS remaining
    FROM private.purchase_order_lines l WHERE l.order_id=p_order ORDER BY l.position) x),'[]'::jsonb),
  'events',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
    SELECT action,reference,occurred_at,s.version FROM private.purchase_order_events e
    LEFT JOIN public.institutional_policy_settings s ON s.id=e.policy_id WHERE order_id=p_order ORDER BY occurred_at DESC LIMIT 100) x),'[]'::jsonb),
  'receipts',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
    SELECT id,reference,received_on,evidence FROM private.purchase_receipts WHERE order_id=p_order ORDER BY recorded_at DESC LIMIT 100) x),'[]'::jsonb),
  'terms_options',COALESCE(private.procurement_policy_options(p.order_date)->'payment_terms','[]'::jsonb))
 INTO result FROM public.purchase_orders p WHERE p.id=p_order;
 IF result IS NULL THEN RAISE EXCEPTION 'procurement_missing' USING ERRCODE='P0002'; END IF;
 RETURN result;
END;
$$;
CREATE FUNCTION public.purchase_order_operation(p_order uuid,p_action text,p_data jsonb)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.purchase_order_operation(p_order,p_action,p_data)
$$;
CREATE FUNCTION public.read_purchase_order_workflow(p_order uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT private.read_purchase_order_workflow(p_order)
$$;
REVOKE ALL ON FUNCTION private.validate_procurement_workflow(),private.round_procurement_amount(numeric,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.purchase_order_operation(uuid,text,jsonb),public.purchase_order_operation(uuid,text,jsonb),
 private.read_purchase_order_workflow(uuid),public.read_purchase_order_workflow(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.purchase_order_operation(uuid,text,jsonb),public.purchase_order_operation(uuid,text,jsonb),
 private.read_purchase_order_workflow(uuid),public.read_purchase_order_workflow(uuid) TO authenticated;
