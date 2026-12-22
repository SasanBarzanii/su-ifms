
-- Three-way supplier invoice matching. The existing expense approval, budget and
-- accounting controls still run. No tolerance or role assignment is seeded.
INSERT INTO public.permissions(module,action,description) VALUES
 ('procurement','approve_invoice_variance','Independently authorize a supplier invoice price variance within approved policy')
ON CONFLICT (module,action) DO NOTHING;

CREATE TABLE private.procurement_invoice_allocations (
 expense_id uuid NOT NULL REFERENCES public.expense_records(id),
 position int NOT NULL CHECK (position BETWEEN 1 AND 100),
 supplier_line text NOT NULL CHECK (length(btrim(supplier_line)) BETWEEN 1 AND 100),
 receipt_id uuid NOT NULL,
 order_line_id uuid NOT NULL,
 quantity numeric(20,6) NOT NULL CHECK (quantity > 0 AND quantity <> 'NaN'::numeric),
 gross_amount numeric(20,2) NOT NULL CHECK (gross_amount >= 0 AND gross_amount <> 'NaN'::numeric),
 PRIMARY KEY(expense_id, position),
 FOREIGN KEY(receipt_id, order_line_id) REFERENCES private.purchase_receipt_lines(receipt_id, order_line_id),
 UNIQUE(expense_id,supplier_line,receipt_id,order_line_id)
);
CREATE INDEX procurement_invoice_allocations_receipt_idx
 ON private.procurement_invoice_allocations(receipt_id,order_line_id,expense_id);
CREATE INDEX procurement_invoice_allocations_order_line_idx
 ON private.procurement_invoice_allocations(order_line_id,expense_id);

CREATE TABLE private.procurement_invoice_match_evidence (
 expense_id uuid NOT NULL REFERENCES public.expense_records(id),
 revision int NOT NULL CHECK (revision > 0),
 stage text NOT NULL CHECK (stage IN ('submitted','variance_authorized','approved')),
 actor uuid NOT NULL REFERENCES auth.users(id),
 policy_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id),
 calculation jsonb NOT NULL,
 decision_reference text CHECK (decision_reference IS NULL OR length(btrim(decision_reference)) BETWEEN 1 AND 160),
 decision_reason text CHECK (decision_reason IS NULL OR length(btrim(decision_reason)) BETWEEN 1 AND 1000),
 recorded_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 CHECK ((stage='variance_authorized' AND decision_reference IS NOT NULL AND decision_reason IS NOT NULL)
   OR (stage<>'variance_authorized' AND decision_reference IS NULL AND decision_reason IS NULL)),
 PRIMARY KEY(expense_id,revision,stage)
);
ALTER TABLE private.procurement_invoice_allocations ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.procurement_invoice_allocations FORCE ROW LEVEL SECURITY;
ALTER TABLE private.procurement_invoice_match_evidence ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.procurement_invoice_match_evidence FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.procurement_invoice_allocations,private.procurement_invoice_match_evidence
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.valid_invoice_matching_policy(p_config jsonb)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE item record;
BEGIN
 IF jsonb_typeof(p_config->'currencies') IS DISTINCT FROM 'object'
    OR p_config->'currencies'='{}'::jsonb THEN RETURN false; END IF;
 FOR item IN SELECT key,value FROM jsonb_each(p_config->'currencies') LOOP
   IF item.key !~ '^[A-Z]{3}$'
      OR jsonb_typeof(item.value->'require_variance_evidence') IS DISTINCT FROM 'boolean'
      OR COALESCE(item.value->>'max_line_variance_amount','') !~ '^[0-9]{1,18}([.][0-9]{1,2})?$'
      OR COALESCE(item.value->>'max_line_variance_percent','') !~ '^[0-9]{1,3}([.][0-9]{1,6})?$'
      OR COALESCE(item.value->>'max_invoice_variance_amount','') !~ '^[0-9]{1,18}([.][0-9]{1,2})?$'
   THEN RETURN false; END IF;
   IF (item.value->>'max_line_variance_percent')::numeric>100 THEN RETURN false; END IF;
 END LOOP;
 RETURN true;
END
$$;

CREATE FUNCTION private.validate_invoice_matching_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF NEW.value_type<>'json' OR NOT private.valid_invoice_matching_policy(NEW.value_text::jsonb)
    OR EXISTS (SELECT 1 FROM jsonb_object_keys(NEW.value_text::jsonb->'currencies') c(code)
       WHERE NOT EXISTS (SELECT 1 FROM public.currencies cur WHERE cur.currency_code=c.code))
 THEN RAISE EXCEPTION 'expense_invoice_policy_required' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END
$$;
CREATE TRIGGER validate_invoice_matching_policy BEFORE INSERT OR UPDATE OF status
ON public.institutional_policy_settings FOR EACH ROW
WHEN (NEW.setting_key='procurement.invoice_matching' AND NEW.status='active')
EXECUTE FUNCTION private.validate_invoice_matching_policy();

-- Caller already owns the expense lock; the PO lock serializes receipt changes
-- and competing expense approvals, using the order of the existing expense workflow.
CREATE FUNCTION private.calculate_procurement_invoice_match(p_expense public.expense_records,p_policy uuid)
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

CREATE FUNCTION private.mutate_procurement_invoice_match(p_expense uuid,p_action text,p_data jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 expense public.expense_records%ROWTYPE;
 submitted private.procurement_invoice_match_evidence%ROWTYPE;
 prior_decision private.procurement_invoice_match_evidence%ROWTYPE;
 calculation jsonb;
 item record;
 quantity_value numeric;
 gross numeric;
 supplier_line text;
 decision_reference text;
 decision_reason text;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('expenses','view')
    OR (p_action='save_lines' AND NOT public.has_permission('expenses','create'))
    OR (p_action='authorize_variance' AND NOT public.has_permission('procurement','approve_invoice_variance'))
    OR p_action IS NULL OR p_action NOT IN ('save_lines','authorize_variance')
 THEN RAISE EXCEPTION 'expense_invoice_forbidden' USING ERRCODE='42501'; END IF;
 SELECT * INTO expense FROM public.expense_records WHERE id=p_expense FOR UPDATE;
 IF expense.id IS NULL OR expense.expense_type<>'supplier_invoice' OR expense.purchase_order_id IS NULL
 THEN RAISE EXCEPTION 'expense_invoice_missing' USING ERRCODE='P0002'; END IF;
 IF p_action='save_lines' THEN
   IF expense.created_by<>actor OR expense.status NOT IN ('draft','rejected')
   THEN RAISE EXCEPTION 'expense_invoice_forbidden' USING ERRCODE='42501'; END IF;
   IF jsonb_typeof(p_data->'lines') IS DISTINCT FROM 'array'
   THEN RAISE EXCEPTION 'expense_invoice_invalid' USING ERRCODE='22023'; END IF;
   IF jsonb_array_length(p_data->'lines') NOT BETWEEN 1 AND 100
   THEN RAISE EXCEPTION 'expense_invoice_invalid' USING ERRCODE='22023'; END IF;
   PERFORM 1 FROM public.purchase_orders p WHERE p.id=expense.purchase_order_id
     AND p.status IN ('approved','completed') AND p.supplier_id=expense.supplier_id
     AND p.currency_code=expense.currency_code FOR UPDATE;
   IF NOT FOUND THEN RAISE EXCEPTION 'expense_receipt_match' USING ERRCODE='23514'; END IF;
   DELETE FROM private.procurement_invoice_allocations WHERE expense_id=expense.id;
   FOR item IN SELECT value,ordinality FROM jsonb_array_elements(p_data->'lines') WITH ORDINALITY LOOP
     supplier_line:=NULLIF(btrim(item.value->>'supplier_line'),'');
     IF supplier_line IS NULL OR length(supplier_line)>100
        OR COALESCE(item.value->>'quantity','') !~ '^[0-9]{1,14}([.][0-9]{1,6})?$'
        OR COALESCE(item.value->>'gross_amount','') !~ '^[0-9]{1,18}([.][0-9]{1,2})?$'
     THEN RAISE EXCEPTION 'expense_invoice_invalid' USING ERRCODE='22023'; END IF;
     quantity_value:=(item.value->>'quantity')::numeric;
     gross:=(item.value->>'gross_amount')::numeric;
     IF quantity_value<=0 OR NOT EXISTS (
       SELECT 1 FROM private.purchase_receipt_lines rl
       JOIN private.purchase_receipts r ON r.id=rl.receipt_id
       JOIN private.purchase_order_lines l ON l.id=rl.order_line_id
       WHERE rl.receipt_id=(item.value->>'receipt_id')::uuid
         AND rl.order_line_id=(item.value->>'order_line_id')::uuid
         AND r.order_id=expense.purchase_order_id AND l.order_id=expense.purchase_order_id
         AND r.received_on<=CURRENT_DATE AND rl.quantity>=quantity_value
     ) THEN RAISE EXCEPTION 'expense_invoice_receipt_quantity' USING ERRCODE='23514'; END IF;
     INSERT INTO private.procurement_invoice_allocations(expense_id,position,supplier_line,receipt_id,order_line_id,quantity,gross_amount)
     VALUES(expense.id,item.ordinality,supplier_line,(item.value->>'receipt_id')::uuid,(item.value->>'order_line_id')::uuid,quantity_value,gross);
   END LOOP;
   IF EXISTS (SELECT 1 FROM private.procurement_invoice_allocations a
     WHERE a.expense_id=expense.id GROUP BY a.supplier_line HAVING count(DISTINCT a.order_line_id)>1)
   THEN RAISE EXCEPTION 'expense_invoice_supplier_line_conflict' USING ERRCODE='23514'; END IF;
   INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
   VALUES(actor,'invoice_match_lines_saved','expenses','expense_records',expense.id,'Saved supplier invoice line allocations.',
      jsonb_build_object('line_count',jsonb_array_length(p_data->'lines')));
   RETURN jsonb_build_object('id',expense.id);
 END IF;

 IF expense.status<>'submitted' OR actor IN (expense.created_by,expense.submitted_by)
 THEN RAISE EXCEPTION 'expense_invoice_independent' USING ERRCODE='42501'; END IF;
 SELECT * INTO submitted FROM private.procurement_invoice_match_evidence
 WHERE expense_id=expense.id AND stage='submitted' ORDER BY revision DESC LIMIT 1;
 IF submitted.expense_id IS NULL THEN RAISE EXCEPTION 'expense_invoice_lines_required' USING ERRCODE='23514'; END IF;
 calculation:=private.calculate_procurement_invoice_match(expense,submitted.policy_id);
 IF (calculation->>'absolute_variance')::numeric=0
 THEN RAISE EXCEPTION 'expense_invoice_variance_not_required' USING ERRCODE='23514'; END IF;
 decision_reference:=NULLIF(btrim(p_data->>'reference'),'');
 decision_reason:=NULLIF(btrim(p_data->>'reason'),'');
 IF decision_reference IS NULL OR decision_reason IS NULL OR length(decision_reference)>160 OR length(decision_reason)>1000
    OR ((calculation->>'evidence_required')::boolean AND NULLIF(btrim(expense.supporting_reference),'') IS NULL)
 THEN RAISE EXCEPTION 'expense_invoice_variance_evidence' USING ERRCODE='23514'; END IF;
 SELECT * INTO prior_decision FROM private.procurement_invoice_match_evidence
 WHERE expense_id=expense.id AND revision=submitted.revision AND stage='variance_authorized';
 IF FOUND THEN
   IF prior_decision.actor=actor AND prior_decision.calculation=calculation
      AND prior_decision.decision_reference=decision_reference AND prior_decision.decision_reason=decision_reason
   THEN RETURN jsonb_build_object('id',expense.id,'calculation',calculation); END IF;
   RAISE EXCEPTION 'expense_invoice_variance_already_recorded' USING ERRCODE='23505';
 END IF;
 INSERT INTO private.procurement_invoice_match_evidence(expense_id,revision,stage,actor,policy_id,calculation,decision_reference,decision_reason)
 VALUES(expense.id,submitted.revision,'variance_authorized',actor,submitted.policy_id,calculation,decision_reference,decision_reason);
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,'invoice_variance_authorized','expenses','expense_records',expense.id,'Independently authorized a supplier invoice variance.',
   jsonb_build_object('revision',submitted.revision,'policy_id',submitted.policy_id,'reference',decision_reference));
 RETURN jsonb_build_object('id',expense.id,'calculation',calculation);
END
$$;

CREATE FUNCTION private.enforce_procurement_invoice_match()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 submitted private.procurement_invoice_match_evidence%ROWTYPE;
 verified_calculation jsonb;
 next_revision int;
 identity_key text;
BEGIN
 IF NEW.expense_type<>'supplier_invoice' OR NEW.status=OLD.status OR NEW.status NOT IN ('submitted','approved') THEN RETURN NEW; END IF;
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'expense_invoice_forbidden' USING ERRCODE='42501'; END IF;
 -- Always lock order before the normalized supplier identity to make the lock
 -- order consistent with the preceding expense approval transition.
 PERFORM 1 FROM public.purchase_orders WHERE id=NEW.purchase_order_id FOR UPDATE;
 identity_key:=lower(btrim(NEW.supplier_invoice_number));
 PERFORM pg_advisory_xact_lock(hashtextextended('supplier_invoice:'||NEW.supplier_id::text||':'||identity_key,0));
 IF EXISTS (SELECT 1 FROM public.expense_records e WHERE e.supplier_id=NEW.supplier_id
   AND lower(btrim(e.supplier_invoice_number))=identity_key AND e.id<>NEW.id
   AND e.expense_type='supplier_invoice' AND e.status IN ('submitted','approved'))
 THEN RAISE EXCEPTION 'expense_invoice_duplicate' USING ERRCODE='23505'; END IF;
 IF NEW.purchase_order_id IS NULL THEN RETURN NEW; END IF;
 IF NEW.status='submitted' THEN
   verified_calculation:=private.calculate_procurement_invoice_match(NEW,NULL);
   SELECT COALESCE(max(revision),0)+1 INTO next_revision FROM private.procurement_invoice_match_evidence WHERE expense_id=NEW.id;
   INSERT INTO private.procurement_invoice_match_evidence(expense_id,revision,stage,actor,policy_id,calculation)
   VALUES(NEW.id,next_revision,'submitted',auth.uid(),(verified_calculation->>'policy_id')::uuid,verified_calculation);
 ELSE
   SELECT * INTO submitted FROM private.procurement_invoice_match_evidence
   WHERE expense_id=NEW.id AND stage='submitted' ORDER BY revision DESC LIMIT 1;
   IF submitted.expense_id IS NULL THEN RAISE EXCEPTION 'expense_invoice_lines_required' USING ERRCODE='23514'; END IF;
   verified_calculation:=private.calculate_procurement_invoice_match(NEW,submitted.policy_id);
   IF (verified_calculation->>'absolute_variance')::numeric<>0 AND NOT EXISTS (
      SELECT 1 FROM private.procurement_invoice_match_evidence
      WHERE expense_id=NEW.id AND revision=submitted.revision AND stage='variance_authorized'
       AND policy_id=submitted.policy_id AND calculation=verified_calculation
   ) THEN RAISE EXCEPTION 'expense_invoice_variance_review_required' USING ERRCODE='23514'; END IF;
   INSERT INTO private.procurement_invoice_match_evidence(expense_id,revision,stage,actor,policy_id,calculation)
   VALUES(NEW.id,submitted.revision,'approved',auth.uid(),submitted.policy_id,verified_calculation);
 END IF;
 RETURN NEW;
END
$$;
-- Runs after enforce_expense_workflow, including recalculation of the gross.
CREATE TRIGGER zz_enforce_procurement_invoice_match BEFORE UPDATE OF status ON public.expense_records
FOR EACH ROW EXECUTE FUNCTION private.enforce_procurement_invoice_match();


CREATE FUNCTION private.read_procurement_invoice_match(p_expense uuid)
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
   OR public.has_permission('procurement','approve_invoice_variance'))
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
   'legacy',expense.status IN ('submitted','approved') AND submitted.expense_id IS NULL,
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
CREATE FUNCTION public.read_procurement_invoice_match(p_expense uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT private.read_procurement_invoice_match(p_expense)
$$;
CREATE FUNCTION public.mutate_procurement_invoice_match(p_expense uuid,p_action text,p_data jsonb)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.mutate_procurement_invoice_match(p_expense,p_action,p_data)
$$;
REVOKE ALL ON FUNCTION private.valid_invoice_matching_policy(jsonb),private.validate_invoice_matching_policy(),
 private.calculate_procurement_invoice_match(public.expense_records,uuid),private.enforce_procurement_invoice_match()
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.read_procurement_invoice_match(uuid),private.mutate_procurement_invoice_match(uuid,text,jsonb),
 public.read_procurement_invoice_match(uuid),public.mutate_procurement_invoice_match(uuid,text,jsonb)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.read_procurement_invoice_match(uuid),private.mutate_procurement_invoice_match(uuid,text,jsonb),
 public.read_procurement_invoice_match(uuid),public.mutate_procurement_invoice_match(uuid,text,jsonb) TO authenticated;
