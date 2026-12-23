-- Financial closure is independent of receiving and does not constitute a payment.
INSERT INTO public.permissions(module,action,description) VALUES
 ('procurement','request_financial_close','Request purchase order financial closure'),
 ('procurement','approve_financial_close','Independently decide purchase order financial closure')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE private.purchase_order_financial_closes (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 order_id uuid NOT NULL REFERENCES public.purchase_orders(id),
 reference text NOT NULL CHECK (length(reference) BETWEEN 1 AND 160),
 evidence text NOT NULL CHECK (length(evidence) BETWEEN 1 AND 500),
 summary jsonb NOT NULL,
 requested_by uuid NOT NULL REFERENCES auth.users(id),
 requested_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 decision text CHECK (decision IN ('approved','rejected')),
 decision_reference text CHECK (length(decision_reference) BETWEEN 1 AND 160),
 decided_by uuid REFERENCES auth.users(id) CHECK (decided_by<>requested_by),
 decided_at timestamptz,
 release_event_id uuid UNIQUE REFERENCES private.budget_source_events(id),
 UNIQUE(order_id,reference),
 CHECK ((decision IS NULL AND decided_by IS NULL AND decision_reference IS NULL AND decided_at IS NULL)
      OR (decision IS NOT NULL AND decided_by IS NOT NULL AND decision_reference IS NOT NULL AND decided_at IS NOT NULL)),
 CHECK (release_event_id IS NULL OR decision IS NOT DISTINCT FROM 'approved')
);
CREATE UNIQUE INDEX purchase_order_financial_closes_open_idx ON private.purchase_order_financial_closes(order_id)
 WHERE decision IS DISTINCT FROM 'rejected';
CREATE INDEX expense_records_po_closure_idx ON public.expense_records(purchase_order_id,status)
 WHERE purchase_order_id IS NOT NULL;
ALTER TABLE private.purchase_order_financial_closes ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_order_financial_closes FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.purchase_order_financial_closes FROM PUBLIC,anon,authenticated,service_role;

-- A versioned write fence also rejects stale transaction snapshots at REPEATABLE READ.
-- This has no financial meaning and is kept separate from the order and audit records.
CREATE TABLE private.purchase_order_invoice_fences (
 order_id uuid PRIMARY KEY REFERENCES public.purchase_orders(id),
 revision bigint NOT NULL DEFAULT 1
);
ALTER TABLE private.purchase_order_invoice_fences ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_order_invoice_fences FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.purchase_order_invoice_fences FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.bump_purchase_order_invoice_fence(p_order uuid)
RETURNS void LANGUAGE sql SET search_path='' AS $$
 INSERT INTO private.purchase_order_invoice_fences AS fence(order_id) VALUES(p_order)
 ON CONFLICT(order_id) DO UPDATE SET revision=fence.revision+1;
$$;

-- Called only after acquiring the order row lock. The same lock serializes every invoice admission,
-- approval and expense budget spend for the order with the terminal release.
CREATE FUNCTION private.purchase_order_close_summary(job public.purchase_orders)
RETURNS jsonb LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE
 commitment private.budget_source_events%ROWTYPE;
 invoice_total numeric;
 remaining numeric:=0;
 invoice_evidence jsonb;
BEGIN
 IF job.status<>'completed' OR NOT EXISTS(SELECT FROM private.purchase_order_lines l WHERE l.order_id=job.id)
    OR EXISTS(
      SELECT FROM private.purchase_order_lines l WHERE l.order_id=job.id
      AND l.quantity IS DISTINCT FROM (SELECT sum(x.quantity) FROM private.purchase_receipt_lines x
        JOIN private.purchase_receipts r ON r.id=x.receipt_id WHERE r.order_id=job.id AND x.order_line_id=l.id)
    ) THEN
   RAISE EXCEPTION 'procurement_close_receiving' USING ERRCODE='23514';
 END IF;
 IF EXISTS(SELECT FROM public.expense_records e WHERE e.purchase_order_id=job.id AND e.status NOT IN ('approved','cancelled')) THEN
   RAISE EXCEPTION 'procurement_close_pending_invoices' USING ERRCODE='23514';
 END IF;
 IF EXISTS(
   SELECT FROM public.expense_records e WHERE e.purchase_order_id=job.id AND e.status='approved' AND
    (e.expense_type<>'supplier_invoice' OR e.currency_code<>job.currency_code OR e.supplier_id IS DISTINCT FROM job.supplier_id
     OR NOT EXISTS(SELECT FROM private.procurement_invoice_match_evidence m WHERE m.expense_id=e.id AND m.stage='approved')
     OR e.amount IS DISTINCT FROM (SELECT sum(a.gross_amount) FROM private.procurement_invoice_allocations a WHERE a.expense_id=e.id)
     OR EXISTS(SELECT FROM private.procurement_invoice_allocations a
       JOIN private.purchase_receipts r ON r.id=a.receipt_id JOIN private.purchase_order_lines l ON l.id=a.order_line_id
       WHERE a.expense_id=e.id AND (r.order_id<>job.id OR l.order_id<>job.id)))
 ) OR EXISTS(
   SELECT FROM private.purchase_receipt_lines x JOIN private.purchase_receipts r ON r.id=x.receipt_id
   WHERE r.order_id=job.id AND x.quantity IS DISTINCT FROM
     (SELECT sum(a.quantity) FROM private.procurement_invoice_allocations a
      JOIN public.expense_records e ON e.id=a.expense_id
      WHERE a.receipt_id=x.receipt_id AND a.order_line_id=x.order_line_id AND e.purchase_order_id=job.id AND e.status='approved')
 ) THEN
   RAISE EXCEPTION 'procurement_close_unmatched' USING ERRCODE='23514';
 END IF;
 SELECT COALESCE(sum(e.amount),0),COALESCE(jsonb_agg(jsonb_build_object(
   'id',e.id,'amount',e.amount::text,'invoice',e.supplier_invoice_number,'budget_event_id',e.budget_expense_event_id
 ) ORDER BY e.id),'[]'::jsonb)
 INTO invoice_total,invoice_evidence
 FROM public.expense_records e WHERE e.purchase_order_id=job.id AND e.status='approved';

 IF job.budget_commitment_id IS NOT NULL THEN
   SELECT * INTO commitment FROM private.budget_source_events WHERE id=job.budget_commitment_id;
   IF commitment.id IS NULL OR commitment.source_type<>'purchase_order' OR commitment.source_id<>job.id
      OR commitment.action<>'commit' OR commitment.allocation_id IS DISTINCT FROM job.budget_allocation_id
      OR commitment.parent_event_id IS DISTINCT FROM job.budget_reservation_id OR commitment.amount IS DISTINCT FROM job.workflow_total
      OR EXISTS (SELECT FROM public.expense_records e LEFT JOIN private.budget_source_events b ON b.id=e.budget_expense_event_id
        WHERE e.purchase_order_id=job.id AND e.status='approved' AND (b.id IS NULL OR b.parent_event_id IS DISTINCT FROM commitment.id
          OR b.action<>'spend' OR b.source_type<>'expense' OR b.source_id<>e.id OR b.amount<>e.amount
          OR b.allocation_id<>commitment.allocation_id))
      OR EXISTS (SELECT FROM private.budget_source_events b WHERE b.parent_event_id=commitment.id
        AND NOT EXISTS(SELECT FROM public.expense_records e WHERE e.budget_expense_event_id=b.id
          AND e.purchase_order_id=job.id AND e.status='approved'))
      OR invoice_total>commitment.amount THEN
      RAISE EXCEPTION 'procurement_close_budget_mismatch' USING ERRCODE='23514';
   END IF;
   remaining:=commitment.amount-invoice_total;
 ELSIF job.budget_allocation_id IS NOT NULL OR job.budget_reservation_id IS NOT NULL
   OR EXISTS(SELECT FROM private.budget_source_events b WHERE b.source_type='purchase_order' AND b.source_id=job.id) THEN
   RAISE EXCEPTION 'procurement_close_budget_mismatch' USING ERRCODE='23514';
 END IF;
 RETURN jsonb_build_object('invoice_total',invoice_total::text,'remaining',remaining::text,
   'commitment_id',commitment.id,'allocation_id',commitment.allocation_id,'currency',job.currency_code,'invoices',invoice_evidence);
END;
$$;

CREATE FUNCTION private.purchase_order_close_operation(p_order uuid,p_action text,p_data jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 job public.purchase_orders%ROWTYPE;
 item private.purchase_order_financial_closes%ROWTYPE;
 input_reference text:=NULLIF(btrim(p_data->>'reference'),'');
 input_evidence text:=NULLIF(btrim(p_data->>'evidence'),'');
 snapshot jsonb;
 result uuid;
 release_event uuid;
 amount numeric;
 next_decision text;
BEGIN
 IF COALESCE(p_action,'') NOT IN ('request_close','approve_close','reject_close')
    OR input_reference IS NULL OR length(input_reference)>160
    OR (p_action='request_close' AND (input_evidence IS NULL OR length(input_evidence)>500)) THEN
   RAISE EXCEPTION 'procurement_invalid' USING ERRCODE='22023';
 END IF;
 IF actor IS NULL OR NOT public.has_permission('procurement','view') OR NOT public.has_permission('procurement',
    CASE WHEN p_action='request_close' THEN 'request_financial_close' ELSE 'approve_financial_close' END) THEN
   RAISE EXCEPTION 'procurement_forbidden' USING ERRCODE='42501';
 END IF;
 SELECT * INTO job FROM public.purchase_orders WHERE id=p_order FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'procurement_missing' USING ERRCODE='P0002'; END IF;
 IF p_action='request_close' THEN
   SELECT * INTO item FROM private.purchase_order_financial_closes c WHERE c.order_id=p_order AND c.reference=input_reference;
   IF FOUND THEN
     IF item.requested_by=actor AND item.evidence=input_evidence THEN RETURN item.id; END IF;
     RAISE EXCEPTION 'procurement_close_conflict' USING ERRCODE='23505';
   END IF;
   IF EXISTS(SELECT FROM private.purchase_order_financial_closes c WHERE c.order_id=p_order AND c.decision IS DISTINCT FROM 'rejected') THEN
     RAISE EXCEPTION 'procurement_close_conflict' USING ERRCODE='23505';
   END IF;
   snapshot:=private.purchase_order_close_summary(job);
   INSERT INTO private.purchase_order_financial_closes(order_id,reference,evidence,summary,requested_by)
   VALUES(p_order,input_reference,input_evidence,snapshot,actor) RETURNING id INTO result;
 ELSE
   SELECT * INTO item FROM private.purchase_order_financial_closes WHERE id=(p_data->>'close_id')::uuid AND order_id=p_order;
   IF NOT FOUND THEN RAISE EXCEPTION 'procurement_missing' USING ERRCODE='P0002'; END IF;
   IF actor IN (item.requested_by,job.created_by,job.submitted_by) THEN
     RAISE EXCEPTION 'procurement_independent' USING ERRCODE='42501';
   END IF;
   next_decision:=CASE p_action WHEN 'approve_close' THEN 'approved' ELSE 'rejected' END;
   IF item.decision IS NOT NULL THEN
     IF item.decision=next_decision AND item.decided_by=actor AND item.decision_reference=input_reference THEN RETURN item.id; END IF;
     RAISE EXCEPTION 'procurement_close_conflict' USING ERRCODE='23505';
   END IF;
   IF next_decision='approved' THEN
     PERFORM private.bump_purchase_order_invoice_fence(p_order);
     snapshot:=private.purchase_order_close_summary(job);
     IF snapshot IS DISTINCT FROM item.summary THEN RAISE EXCEPTION 'procurement_close_changed' USING ERRCODE='23514'; END IF;
     amount:=(snapshot->>'remaining')::numeric;
     IF amount>0 THEN
       release_event:=private.record_budget_source_event('purchase_order',p_order,'release_commitment',
         job.budget_allocation_id,job.budget_commitment_id,job.currency_code,amount,CURRENT_DATE);
     END IF;
   END IF;
   UPDATE private.purchase_order_financial_closes SET decision=next_decision,decision_reference=input_reference,
     decided_by=actor,decided_at=clock_timestamp(),release_event_id=release_event WHERE id=item.id;
   result:=item.id;
 END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,p_action,'procurement','purchase_order_financial_closes',result,'Recorded purchase order financial closure workflow.',
   jsonb_build_object('order_id',p_order,'reference',input_reference,'summary',COALESCE(snapshot,item.summary),'release_event_id',release_event));
 RETURN result;
END;
$$;

CREATE FUNCTION public.purchase_order_close_operation(p_order uuid,p_action text,p_data jsonb)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.purchase_order_close_operation(p_order,p_action,p_data);
$$;

CREATE FUNCTION private.guard_financially_closed_order()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 linked_order_id uuid;
 prior_order_id uuid;
BEGIN
 IF TG_OP='UPDATE' THEN
   prior_order_id:=OLD.purchase_order_id;
   IF NEW.purchase_order_id IS NOT DISTINCT FROM prior_order_id AND NEW.status IS NOT DISTINCT FROM OLD.status THEN RETURN NEW; END IF;
 END IF;
 FOR linked_order_id IN SELECT p.id FROM public.purchase_orders p WHERE p.id IN (prior_order_id,NEW.purchase_order_id)
   ORDER BY p.id FOR UPDATE
 LOOP
   PERFORM private.bump_purchase_order_invoice_fence(linked_order_id);
   IF EXISTS(SELECT FROM private.purchase_order_financial_closes c WHERE c.order_id=linked_order_id AND c.decision='approved') THEN
     RAISE EXCEPTION 'expense_order_financially_closed' USING ERRCODE='23514';
   END IF;
 END LOOP;
 RETURN NEW;
END;
$$;
CREATE TRIGGER a_guard_financially_closed_order BEFORE INSERT OR UPDATE OF purchase_order_id,status ON public.expense_records
 FOR EACH ROW EXECUTE FUNCTION private.guard_financially_closed_order();

REVOKE ALL ON FUNCTION private.purchase_order_close_summary(public.purchase_orders),private.guard_financially_closed_order(),
 private.bump_purchase_order_invoice_fence(uuid),
 private.purchase_order_close_operation(uuid,text,jsonb),public.purchase_order_close_operation(uuid,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.purchase_order_close_operation(uuid,text,jsonb),public.purchase_order_close_operation(uuid,text,jsonb)
 TO authenticated;

CREATE OR REPLACE FUNCTION private.read_purchase_order_workflow(p_order uuid)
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
  'financial_closes',COALESCE((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.requested_at DESC) FROM (
    SELECT c.id,c.reference,c.evidence,c.requested_at,c.decision,c.decision_reference,c.decided_at,
      c.requested_by=auth.uid() AS mine,c.summary->>'remaining' AS remaining,c.summary->>'invoice_total' AS invoice_total,
      c.release_event_id
    FROM private.purchase_order_financial_closes c WHERE c.order_id=p_order
    ORDER BY c.requested_at DESC LIMIT 100) x),'[]'::jsonb),
  'terms_options',COALESCE(private.procurement_policy_options(p.order_date)->'payment_terms','[]'::jsonb))
 INTO result FROM public.purchase_orders p WHERE p.id=p_order;
 IF result IS NULL THEN RAISE EXCEPTION 'procurement_missing' USING ERRCODE='P0002'; END IF;
 RETURN result;
END;
$$;
