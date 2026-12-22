-- Historical matching records receipt evidence without changing original approvals, payments, or ledger entries.
INSERT INTO public.permissions(module,action,description) VALUES
 ('procurement','reconcile_historical_invoice','Draft a documentary reconciliation of an approved historical invoice'),
 ('procurement','approve_historical_invoice','Independently approve or reject a historical invoice reconciliation')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE private.historical_invoice_reconciliations(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 expense_id uuid NOT NULL REFERENCES public.expense_records(id),
 request_key uuid NOT NULL,
 source_reference text NOT NULL CHECK(length(btrim(source_reference)) BETWEEN 1 AND 160),
 allocations jsonb NOT NULL CHECK(jsonb_typeof(allocations)='array'),
 requested_by uuid NOT NULL REFERENCES auth.users(id),
 requested_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 decision text CHECK(decision IN ('approved','rejected')),
 decided_by uuid REFERENCES auth.users(id),
 decided_at timestamptz,
 decision_reference text CHECK(length(btrim(decision_reference)) BETWEEN 1 AND 160),
 CHECK(decided_by IS NULL OR decided_by<>requested_by),
 CHECK((decision IS NULL AND decided_by IS NULL AND decided_at IS NULL AND decision_reference IS NULL)
   OR (decision IS NOT NULL AND decided_by IS NOT NULL AND decided_at IS NOT NULL AND decision_reference IS NOT NULL)),
 UNIQUE(expense_id,request_key)
);
CREATE UNIQUE INDEX historical_invoice_one_live_reconciliation ON private.historical_invoice_reconciliations(expense_id)
 WHERE decision IS DISTINCT FROM 'rejected';
ALTER TABLE private.historical_invoice_reconciliations ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.historical_invoice_reconciliations FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.historical_invoice_reconciliations FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.historical_invoice_allocations(p_invoice public.expense_records,p_data jsonb)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=''
AS $$
DECLARE result jsonb;
BEGIN
 IF p_data IS NULL OR jsonb_typeof(p_data)<>'array' OR jsonb_array_length(p_data) NOT BETWEEN 1 AND 100
   OR octet_length(p_data::text)>100000 THEN RAISE EXCEPTION 'expense_invoice_invalid' USING ERRCODE='22023'; END IF;
 IF EXISTS(SELECT FROM jsonb_array_elements(p_data) a
  WHERE jsonb_typeof(a)<>'object' OR length(btrim(COALESCE(a->>'supplier_line',''))) NOT BETWEEN 1 AND 100
   OR COALESCE(a->>'quantity','') !~ '^[0-9]{1,14}([.][0-9]{1,6})?$'
   OR COALESCE(a->>'gross_amount','') !~ '^[0-9]{1,18}([.][0-9]{1,2})?$'
   OR a->>'receipt_id' IS NULL OR a->>'order_line_id' IS NULL) THEN
  RAISE EXCEPTION 'expense_invoice_invalid' USING ERRCODE='22023';
 END IF;
 SELECT jsonb_agg(jsonb_build_object('position',ordinality,'supplier_line',btrim(a->>'supplier_line'),
   'receipt_id',(a->>'receipt_id')::uuid,'order_line_id',(a->>'order_line_id')::uuid,
   'quantity',((a->>'quantity')::numeric)::text,'gross_amount',((a->>'gross_amount')::numeric)::text) ORDER BY ordinality)
 INTO result FROM jsonb_array_elements(p_data) WITH ORDINALITY t(a,ordinality);
 IF EXISTS (SELECT FROM jsonb_array_elements(result) a WHERE (a->>'quantity')::numeric<=0)
   OR EXISTS (SELECT FROM jsonb_array_elements(result) a GROUP BY a->>'supplier_line',a->>'receipt_id',a->>'order_line_id' HAVING count(*)>1)
   OR EXISTS (SELECT FROM jsonb_array_elements(result) a GROUP BY a->>'supplier_line' HAVING count(DISTINCT a->>'order_line_id')>1) THEN
  RAISE EXCEPTION 'expense_invoice_invalid' USING ERRCODE='22023';
 END IF;
 IF (SELECT sum((a->>'gross_amount')::numeric) FROM jsonb_array_elements(result) a)<>p_invoice.amount THEN
  RAISE EXCEPTION 'expense_invoice_historical_total' USING ERRCODE='23514';
 END IF;
 IF EXISTS (
   SELECT FROM (SELECT (a->>'receipt_id')::uuid AS receipt_id,(a->>'order_line_id')::uuid AS order_line_id,
           sum((a->>'quantity')::numeric) AS quantity FROM jsonb_array_elements(result) a GROUP BY 1,2) q
   LEFT JOIN private.purchase_receipt_lines l USING(receipt_id,order_line_id)
   LEFT JOIN private.purchase_receipts r ON r.id=l.receipt_id
   LEFT JOIN private.purchase_order_lines o ON o.id=l.order_line_id
   WHERE l.receipt_id IS NULL OR r.order_id IS DISTINCT FROM p_invoice.purchase_order_id
      OR o.order_id IS DISTINCT FROM p_invoice.purchase_order_id
      OR r.received_on>(p_invoice.approved_at AT TIME ZONE 'UTC')::date
      OR q.quantity+COALESCE((SELECT sum(a.quantity) FROM private.procurement_invoice_allocations a
        JOIN public.expense_records e ON e.id=a.expense_id WHERE a.receipt_id=q.receipt_id AND a.order_line_id=q.order_line_id
             AND e.status='approved'),0)>l.quantity
 ) THEN RAISE EXCEPTION 'expense_invoice_receipt_quantity' USING ERRCODE='23514'; END IF;
 -- Historical documentary reconciliation must fit the original accepted value.
 IF EXISTS (
   SELECT FROM (SELECT (a->>'order_line_id')::uuid AS order_line_id,sum((a->>'gross_amount')::numeric) AS amount
            FROM jsonb_array_elements(result) a GROUP BY 1) q JOIN private.purchase_order_lines l ON l.id=q.order_line_id
   WHERE q.amount+COALESCE((SELECT sum(a.gross_amount) FROM private.procurement_invoice_allocations a
        JOIN public.expense_records e ON e.id=a.expense_id WHERE a.order_line_id=l.id AND e.status='approved'),0)
    > trunc(l.gross_amount*COALESCE((SELECT sum(received.quantity) FROM private.purchase_receipt_lines received
       JOIN private.purchase_receipts r ON r.id=received.receipt_id
       WHERE received.order_line_id=l.id AND r.order_id=p_invoice.purchase_order_id
        AND r.received_on<=CURRENT_DATE),0)/l.quantity,2)
 ) THEN RAISE EXCEPTION 'expense_invoice_received_value' USING ERRCODE='23514'; END IF;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION private.historical_invoice_allocations(public.expense_records,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.reconcile_historical_invoice(p_expense uuid,p_action text,p_data jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE actor uuid:=auth.uid(); invoice public.expense_records%ROWTYPE; rec private.historical_invoice_reconciliations%ROWTYPE;
        ref text; key_id uuid; allocations jsonb; decision_value text;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('expenses','view') OR NOT public.has_permission('procurement','view')
 OR p_action IS NULL OR p_action NOT IN ('submit_legacy','approve_legacy','reject_legacy')
 OR (p_action='submit_legacy' AND NOT public.has_permission('procurement','reconcile_historical_invoice'))
 OR (p_action<>'submit_legacy' AND NOT public.has_permission('procurement','approve_historical_invoice')) THEN
  RAISE EXCEPTION 'expense_invoice_forbidden' USING ERRCODE='42501';
 END IF;
 IF p_data IS NULL OR jsonb_typeof(p_data)<>'object' OR octet_length(p_data::text)>125000
   THEN RAISE EXCEPTION 'expense_invoice_invalid' USING ERRCODE='22023'; END IF;
 ref:=NULLIF(btrim(p_data->>'reference'),'');
 IF ref IS NULL OR length(ref)>160 THEN RAISE EXCEPTION 'expense_invoice_invalid' USING ERRCODE='22023'; END IF;
 SELECT * INTO invoice FROM public.expense_records WHERE id=p_expense AND status='approved'
   AND expense_type='supplier_invoice' AND purchase_order_id IS NOT NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_invoice_missing' USING ERRCODE='P0002'; END IF;
 PERFORM FROM public.purchase_orders p WHERE p.id=invoice.purchase_order_id AND p.supplier_id=invoice.supplier_id
   AND p.currency_code=invoice.currency_code AND p.status IN ('approved','completed') FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_receipt_match' USING ERRCODE='23514'; END IF;
 IF EXISTS(SELECT FROM private.procurement_invoice_match_evidence h WHERE h.expense_id=invoice.id AND h.stage='approved')
  THEN RAISE EXCEPTION 'expense_invoice_historical_already_matched' USING ERRCODE='23514'; END IF;
 IF p_action='submit_legacy' THEN
  key_id:=(p_data->>'request_key')::uuid;
  IF key_id IS NULL THEN RAISE EXCEPTION 'expense_invoice_invalid' USING ERRCODE='22023'; END IF;
  SELECT * INTO rec FROM private.historical_invoice_reconciliations WHERE expense_id=invoice.id AND request_key=key_id;
  IF FOUND THEN RAISE EXCEPTION 'expense_invoice_historical_already_requested' USING ERRCODE='23505'; END IF;
  IF EXISTS(SELECT FROM private.historical_invoice_reconciliations h WHERE h.expense_id=invoice.id AND h.decision IS DISTINCT FROM 'rejected')
   THEN RAISE EXCEPTION 'expense_invoice_historical_already_requested' USING ERRCODE='23505'; END IF;
  allocations:=private.historical_invoice_allocations(invoice,p_data->'lines');
  INSERT INTO private.historical_invoice_reconciliations(expense_id,request_key,source_reference,allocations,requested_by)
   VALUES(invoice.id,key_id,ref,allocations,actor) RETURNING * INTO rec;
 ELSE
  SELECT * INTO rec FROM private.historical_invoice_reconciliations WHERE expense_id=invoice.id
   AND id=(p_data->>'reconciliation_id')::uuid FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'expense_invoice_missing' USING ERRCODE='P0002'; END IF;
  IF rec.requested_by=actor OR actor=invoice.created_by OR actor=invoice.submitted_by THEN RAISE EXCEPTION 'expense_invoice_independent' USING ERRCODE='42501'; END IF;
  IF rec.decision IS NOT NULL THEN RAISE EXCEPTION 'expense_invoice_historical_already_requested' USING ERRCODE='23505'; END IF;
  decision_value:=CASE WHEN p_action='approve_legacy' THEN 'approved' ELSE 'rejected' END;
  IF decision_value='approved' THEN
    allocations:=private.historical_invoice_allocations(invoice,rec.allocations);
    IF EXISTS(SELECT FROM private.procurement_invoice_allocations a WHERE a.expense_id=invoice.id) THEN
      RAISE EXCEPTION 'expense_invoice_historical_already_matched' USING ERRCODE='23514';
    END IF;
    INSERT INTO private.procurement_invoice_allocations(expense_id,position,supplier_line,receipt_id,order_line_id,quantity,gross_amount)
     SELECT invoice.id,(a->>'position')::int,a->>'supplier_line',(a->>'receipt_id')::uuid,(a->>'order_line_id')::uuid,
       (a->>'quantity')::numeric,(a->>'gross_amount')::numeric FROM jsonb_array_elements(allocations) a;
  END IF;
  UPDATE private.historical_invoice_reconciliations SET decision=decision_value,decided_by=actor,decided_at=statement_timestamp(),decision_reference=ref
    WHERE id=rec.id RETURNING * INTO rec;
 END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,'historical_invoice_'||COALESCE(rec.decision,'submitted'),'procurement','expense_records',invoice.id,
  'Historical supplier invoice receipt reconciliation recorded.',
  jsonb_build_object('reconciliation_id',rec.id,'line_count',jsonb_array_length(rec.allocations),'document_reference',rec.source_reference,
    'decision_reference',rec.decision_reference,'decision',rec.decision));
 RETURN jsonb_build_object('id',rec.id,'decision',rec.decision);
END $$;
REVOKE ALL ON FUNCTION public.reconcile_historical_invoice(uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.reconcile_historical_invoice(uuid,text,jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION private.calculate_procurement_invoice_match(p_expense public.expense_records,p_policy uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 po public.purchase_orders%ROWTYPE;
 policy public.institutional_policy_settings%ROWTYPE;
 rule jsonb;
 saved record;
 prior_quantity numeric;
 earlier_quantity numeric;
 expected numeric;
 expected_invoice numeric:=0;
 value_invoice numeric:=0;
 sum_line_variance numeric:=0;
 line_delta numeric;
 row_details jsonb:='[]'::jsonb;
BEGIN
 SELECT * INTO po FROM public.purchase_orders WHERE id=p_expense.purchase_order_id FOR UPDATE;
 IF po.id IS NULL OR po.status NOT IN ('approved','completed') OR po.workflow_policy_id IS NULL
    OR po.supplier_id IS DISTINCT FROM p_expense.supplier_id
    OR po.currency_code IS DISTINCT FROM p_expense.currency_code
    OR p_expense.expense_date<po.order_date
 THEN RAISE EXCEPTION 'expense_receipt_match' USING ERRCODE='23514'; END IF;
 IF p_policy IS NULL THEN
   policy:=private.requisition_policy(p_expense.expense_date,'procurement.invoice_matching');
 ELSE
   SELECT * INTO policy FROM public.institutional_policy_settings
   WHERE id=p_policy AND setting_key='procurement.invoice_matching'
     AND status IN ('active','superseded') AND approved_at IS NOT NULL
     AND p_expense.expense_date BETWEEN effective_from AND COALESCE(effective_to,'infinity'::date);
 END IF;
 IF policy.id IS NULL OR NOT private.valid_invoice_matching_policy(policy.value_text::jsonb)
 THEN RAISE EXCEPTION 'expense_invoice_policy_required' USING ERRCODE='23514'; END IF;
 rule:=policy.value_text::jsonb->'currencies'->p_expense.currency_code;
 IF rule IS NULL THEN RAISE EXCEPTION 'expense_invoice_policy_required' USING ERRCODE='23514'; END IF;

 -- Historical aggregate-only approvals remain immutable. The allocation of
 -- their quantity cannot be inferred, so fail closed for new invoices on that PO.
 IF EXISTS (
   SELECT 1 FROM public.expense_records e
   WHERE e.purchase_order_id=po.id AND e.status='approved' AND e.id<>p_expense.id
     AND NOT EXISTS (SELECT 1 FROM private.procurement_invoice_match_evidence h
         WHERE h.expense_id=e.id AND h.stage='approved')
     AND NOT EXISTS (SELECT FROM private.historical_invoice_reconciliations rec WHERE rec.expense_id=e.id AND rec.decision='approved')
 ) THEN RAISE EXCEPTION 'expense_invoice_legacy_reconciliation' USING ERRCODE='23514'; END IF;

 IF NOT EXISTS (SELECT 1 FROM private.procurement_invoice_allocations a WHERE a.expense_id=p_expense.id)
 THEN RAISE EXCEPTION 'expense_invoice_lines_required' USING ERRCODE='23514'; END IF;
 -- Cap both quantity (per accepted receipt) and posted value (per order line).
 -- Grouping includes all allocations of the same receipt in this invoice.
 IF EXISTS (
   SELECT 1 FROM (
    SELECT a.receipt_id,a.order_line_id,sum(a.quantity) quantity
    FROM private.procurement_invoice_allocations a WHERE a.expense_id=p_expense.id GROUP BY 1,2
   ) item
   JOIN private.purchase_receipt_lines rl USING(receipt_id,order_line_id)
   JOIN private.purchase_receipts r ON r.id=rl.receipt_id
   JOIN private.purchase_order_lines l ON l.id=rl.order_line_id
   WHERE r.order_id<>po.id OR l.order_id<>po.id OR r.received_on>CURRENT_DATE
      OR item.quantity+COALESCE((SELECT sum(a.quantity)
          FROM private.procurement_invoice_allocations a JOIN public.expense_records e ON e.id=a.expense_id
          WHERE a.receipt_id=item.receipt_id AND a.order_line_id=item.order_line_id
            AND a.expense_id<>p_expense.id AND e.status='approved'),0)>rl.quantity
 ) THEN RAISE EXCEPTION 'expense_invoice_receipt_quantity' USING ERRCODE='23514'; END IF;
 IF EXISTS (
   SELECT 1
   FROM (
     SELECT a.order_line_id,sum(a.gross_amount) gross_amount
     FROM private.procurement_invoice_allocations a WHERE a.expense_id=p_expense.id GROUP BY 1
   ) item JOIN private.purchase_order_lines l ON l.id=item.order_line_id
   WHERE item.gross_amount+COALESCE((SELECT sum(a.gross_amount)
        FROM private.procurement_invoice_allocations a JOIN public.expense_records e ON e.id=a.expense_id
        WHERE a.order_line_id=l.id AND a.expense_id<>p_expense.id AND e.status='approved'),0)
     > trunc(l.gross_amount*COALESCE((SELECT sum(rl.quantity) FROM private.purchase_receipt_lines rl
       JOIN private.purchase_receipts r ON r.id=rl.receipt_id
       WHERE rl.order_line_id=l.id AND r.order_id=po.id AND r.received_on<=CURRENT_DATE),0)/l.quantity,2)
 ) THEN RAISE EXCEPTION 'expense_invoice_received_value' USING ERRCODE='23514'; END IF;

 FOR saved IN SELECT a.*,l.quantity AS ordered_quantity,l.gross_amount AS ordered_value
     FROM private.procurement_invoice_allocations a JOIN private.purchase_order_lines l ON l.id=a.order_line_id
     WHERE a.expense_id=p_expense.id ORDER BY a.position
 LOOP
   SELECT COALESCE(sum(a.quantity),0) INTO prior_quantity
   FROM private.procurement_invoice_allocations a JOIN public.expense_records e ON e.id=a.expense_id
   WHERE a.order_line_id=saved.order_line_id AND a.expense_id<>p_expense.id AND e.status='approved';
   SELECT COALESCE(sum(a.quantity),0) INTO earlier_quantity
   FROM private.procurement_invoice_allocations a
   WHERE a.expense_id=p_expense.id AND a.order_line_id=saved.order_line_id AND a.position<saved.position;
   -- Cumulative cent allocation retains the last-cent remainder rather than
   -- independently rounding each receipt/partial split away from the PO amount.
   expected:=trunc(saved.ordered_value*(prior_quantity+earlier_quantity+saved.quantity)/saved.ordered_quantity,2)
      -trunc(saved.ordered_value*(prior_quantity+earlier_quantity)/saved.ordered_quantity,2);
   expected_invoice:=expected_invoice+expected;
   value_invoice:=value_invoice+saved.gross_amount;
   row_details:=row_details||jsonb_build_array(jsonb_build_object(
     'position',saved.position,'supplier_line',saved.supplier_line,'receipt_id',saved.receipt_id,
     'order_line_id',saved.order_line_id,'quantity',saved.quantity::text,
     'gross_amount',saved.gross_amount::text,'expected',expected::text));
 END LOOP;
 -- Tolerances apply to the supplier line (potentially split across receipts).
 -- Additionally count the absolute variance of allocations so differently
 -- priced lines or receipt splits cannot hide a variance by cancelling out.
 FOR saved IN SELECT x->>'supplier_line' supplier_line, sum((x->>'expected')::numeric) expected_value,
       sum(abs((x->>'gross_amount')::numeric-(x->>'expected')::numeric)) absolute_delta
     FROM jsonb_array_elements(row_details) x GROUP BY 1
 LOOP
   line_delta:=saved.absolute_delta;
   IF line_delta>(rule->>'max_line_variance_amount')::numeric
      OR line_delta*100>saved.expected_value*(rule->>'max_line_variance_percent')::numeric
   THEN RAISE EXCEPTION 'expense_invoice_variance_limit' USING ERRCODE='23514'; END IF;
   sum_line_variance:=sum_line_variance+line_delta;
 END LOOP;
 IF sum_line_variance>(rule->>'max_invoice_variance_amount')::numeric
 THEN RAISE EXCEPTION 'expense_invoice_variance_limit' USING ERRCODE='23514'; END IF;
 IF value_invoice<>p_expense.amount
 THEN RAISE EXCEPTION 'expense_invoice_total_mismatch' USING ERRCODE='23514'; END IF;

 RETURN jsonb_build_object('policy_id',policy.id,'policy_version',policy.version,
   'absolute_variance',sum_line_variance::text,'invoice_gross',value_invoice::text,
   'expected_gross',expected_invoice::text,'allocations',row_details,
   'evidence_required',(rule->>'require_variance_evidence')::boolean);
END
$$;

CREATE OR REPLACE FUNCTION private.read_procurement_invoice_match(p_expense uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 expense public.expense_records%ROWTYPE;
 po public.purchase_orders%ROWTYPE;
 submitted private.procurement_invoice_match_evidence%ROWTYPE;
 variance private.procurement_invoice_match_evidence%ROWTYPE;
 approved private.procurement_invoice_match_evidence%ROWTYPE;
 result jsonb;
 config public.institutional_policy_settings%ROWTYPE;
 gross numeric;
 net numeric;
 fee_rule jsonb;
 fees numeric;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('expenses','view')
 THEN RAISE EXCEPTION 'expense_invoice_forbidden' USING ERRCODE='42501'; END IF;
 SELECT * INTO expense FROM public.expense_records WHERE id=p_expense;
 IF expense.id IS NULL OR expense.expense_type<>'supplier_invoice' OR expense.purchase_order_id IS NULL
 THEN RAISE EXCEPTION 'expense_invoice_missing' USING ERRCODE='P0002'; END IF;
 IF expense.created_by<>actor AND NOT (
   public.has_permission('expenses','approve') OR public.has_permission('expenses','view_audit')
   OR public.has_permission('procurement','approve_invoice_variance')
   OR (public.has_permission('procurement','view') AND (public.has_permission('procurement','reconcile_historical_invoice')
     OR public.has_permission('procurement','approve_historical_invoice'))))
 THEN RAISE EXCEPTION 'expense_invoice_forbidden' USING ERRCODE='42501'; END IF;

 SELECT * INTO po FROM public.purchase_orders WHERE id=expense.purchase_order_id;
 SELECT * INTO submitted FROM private.procurement_invoice_match_evidence
 WHERE expense_id=expense.id AND stage='submitted' ORDER BY revision DESC LIMIT 1;
 SELECT * INTO variance FROM private.procurement_invoice_match_evidence
 WHERE expense_id=expense.id AND revision=submitted.revision AND stage='variance_authorized';
 SELECT * INTO approved FROM private.procurement_invoice_match_evidence
 WHERE expense_id=expense.id AND revision=submitted.revision AND stage='approved';
 gross:=expense.amount;
 IF expense.status IN ('draft','rejected') THEN
   config:=private.expense_workflow_policy(expense.expense_date,'expenses.workflow');
   fee_rule:=config.value_text::jsonb->'currencies'->expense.currency_code;
   net:=COALESCE(expense.net_amount,expense.amount);
   fees:=net*(fee_rule->>'tax_percent')::numeric/100+(fee_rule->>'fixed_fee')::numeric;
   IF config.value_text::jsonb->>'rounding'='round_2' THEN fees:=round(fees,2); END IF;
   gross:=CASE WHEN fees=trunc(fees,2) THEN net+fees ELSE NULL END;
 END IF;
 SELECT jsonb_build_object('order',po.po_number,'currency',expense.currency_code,'gross',gross::text,
   'editable',expense.created_by=actor AND expense.status IN ('draft','rejected') AND public.has_permission('expenses','create'),
   'can_authorize',expense.status='submitted' AND actor NOT IN (expense.created_by,expense.submitted_by)
     AND variance.expense_id IS NULL AND public.has_permission('procurement','approve_invoice_variance'),
   'legacy',expense.status IN ('submitted','approved') AND submitted.expense_id IS NULL
      AND NOT EXISTS(SELECT FROM private.historical_invoice_reconciliations h WHERE h.expense_id=expense.id AND h.decision='approved'),
   'can_submit_legacy',expense.status='approved' AND submitted.expense_id IS NULL
      AND public.has_permission('procurement','view') AND public.has_permission('procurement','reconcile_historical_invoice')
      AND NOT EXISTS (SELECT FROM private.historical_invoice_reconciliations h WHERE h.expense_id=expense.id AND h.decision IS DISTINCT FROM 'rejected'),
   'legacy_review',(SELECT jsonb_build_object('id',h.id,'decision',h.decision,'source_reference',h.source_reference,
        'decision_reference',h.decision_reference,'lines',h.allocations,
        'can_decide',h.decision IS NULL AND h.requested_by<>actor AND expense.created_by<>actor AND expense.submitted_by IS DISTINCT FROM actor AND public.has_permission('procurement','view')
          AND public.has_permission('procurement','approve_historical_invoice'))
     FROM private.historical_invoice_reconciliations h WHERE h.expense_id=expense.id ORDER BY h.requested_at DESC,h.id LIMIT 1),
   'calculation',CASE WHEN expense.status IN ('submitted','approved') THEN
      COALESCE(approved.calculation,variance.calculation,submitted.calculation) ELSE NULL END,
   'variance_reference',variance.decision_reference,
   'variance_reason',variance.decision_reason,
   'remaining',COALESCE((SELECT jsonb_agg(to_jsonb(x) ORDER BY x.received_on,x.position,x.receipt_id)
     FROM (SELECT r.id receipt_id,l.id order_line_id,r.reference AS receipt_reference,r.received_on,
           l.position,l.description,l.unit,l.quantity::text AS ordered_quantity,
           rl.quantity::text AS accepted_quantity,
           (rl.quantity-COALESCE((SELECT sum(a.quantity)
             FROM private.procurement_invoice_allocations a JOIN public.expense_records e ON e.id=a.expense_id
             WHERE a.receipt_id=r.id AND a.order_line_id=l.id AND e.status='approved' AND e.id<>expense.id),0))::text AS available_quantity
       FROM private.purchase_receipts r JOIN private.purchase_receipt_lines rl ON rl.receipt_id=r.id
       JOIN private.purchase_order_lines l ON l.id=rl.order_line_id AND l.order_id=r.order_id
       WHERE r.order_id=po.id AND r.received_on<=CURRENT_DATE
       ORDER BY r.received_on DESC,l.position,r.id LIMIT 500) x),'[]'::jsonb),
   'allocations',COALESCE((SELECT jsonb_agg(to_jsonb(a) ORDER BY a.position)
     FROM (SELECT position,supplier_line,receipt_id,order_line_id,quantity::text,gross_amount::text
        FROM private.procurement_invoice_allocations WHERE expense_id=expense.id) a),'[]'::jsonb)
 ) INTO result;
 RETURN result;
END
$$;
