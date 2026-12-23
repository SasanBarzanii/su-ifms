-- Serialize expense-related child mutations even when a transaction uses a
-- fixed snapshot. Locking an unchanged parent alone does not invalidate an
-- older snapshot. A private revision write has no monetary or audit meaning.
CREATE TABLE private.expense_payment_fences (
 expense_id uuid PRIMARY KEY REFERENCES public.expense_records(id),
 revision bigint NOT NULL DEFAULT 1 CHECK(revision>=1)
);
ALTER TABLE private.expense_payment_fences ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.expense_payment_fences FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.expense_payment_fences FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.bump_expense_payment_fence(p_expense uuid)
RETURNS void LANGUAGE sql SET search_path='' AS $$
 INSERT INTO private.expense_payment_fences AS fence(expense_id) VALUES(p_expense)
 ON CONFLICT(expense_id) DO UPDATE SET revision=fence.revision+1;
$$;
REVOKE ALL ON FUNCTION private.bump_expense_payment_fence(uuid) FROM PUBLIC,anon,authenticated,service_role;

-- Always acquire the existing parent row lock FIRST, then advance its private
-- version fence, before querying any balances, receipts or correction stages.
-- Procurement shares its existing order/invoice/closure fence. All existing
-- actor, workflow, idempotency, exact amount/quantity and audit checks remain.
DO $finance_fences$
DECLARE patch record; before_sql text; after_sql text;
BEGIN
 FOR patch IN SELECT * FROM (VALUES
   ('private.record_expense_payment_scoped(uuid,numeric,text,date,text,text,text,uuid)',
    $a$SELECT * INTO job FROM public.expense_records WHERE id=p_expense_record_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_missing' USING ERRCODE='P0002'; END IF;$a$,
    $b$SELECT * INTO job FROM public.expense_records WHERE id=p_expense_record_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_missing' USING ERRCODE='P0002'; END IF;
 PERFORM private.bump_expense_payment_fence(job.id);$b$),
   ('private.change_expense_correction(uuid,uuid,text,jsonb)',
    $a$SELECT * INTO expense FROM public.expense_records WHERE id=p_expense AND status='approved' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_missing' USING ERRCODE='P0002'; END IF;$a$,
    $b$SELECT * INTO expense FROM public.expense_records WHERE id=p_expense AND status='approved' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_missing' USING ERRCODE='P0002'; END IF;
 PERFORM private.bump_expense_payment_fence(expense.id);$b$),
   ('private.decide_expense_payment(uuid,uuid,text,text)',
    $a$PERFORM 1 FROM public.expense_records WHERE id=p_expense AND status='approved' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_missing' USING ERRCODE='P0002'; END IF;$a$,
    $b$PERFORM 1 FROM public.expense_records WHERE id=p_expense AND status='approved' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_missing' USING ERRCODE='P0002'; END IF;
 PERFORM private.bump_expense_payment_fence(p_expense);$b$),
   ('private.generate_expense_correction_journals(uuid,uuid,uuid,date)',
    $a$SELECT * INTO expense FROM public.expense_records WHERE id=p_expense FOR UPDATE;
 SELECT * INTO request FROM private.expense_payment_corrections$a$,
    $b$SELECT * INTO expense FROM public.expense_records WHERE id=p_expense FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'expense_correction_missing' USING ERRCODE='P0002'; END IF;
 PERFORM private.bump_expense_payment_fence(expense.id);
 SELECT * INTO request FROM private.expense_payment_corrections$b$),
   ('private.purchase_order_operation(uuid,text,jsonb)',
    $a$SELECT * INTO job FROM public.purchase_orders WHERE id=p_order FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'procurement_missing' USING ERRCODE='P0002'; END IF;$a$,
    $b$SELECT * INTO job FROM public.purchase_orders WHERE id=p_order FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'procurement_missing' USING ERRCODE='P0002'; END IF;
 PERFORM private.bump_purchase_order_invoice_fence(job.id);$b$),
   ('private.purchase_order_close_operation(uuid,text,jsonb)',
    $a$SELECT * INTO job FROM public.purchase_orders WHERE id=p_order FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'procurement_missing' USING ERRCODE='P0002'; END IF;$a$,
    $b$SELECT * INTO job FROM public.purchase_orders WHERE id=p_order FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'procurement_missing' USING ERRCODE='P0002'; END IF;
 PERFORM private.bump_purchase_order_invoice_fence(job.id);$b$),
   ('private.purchase_order_close_operation(uuid,text,jsonb)',
    $a$     PERFORM private.bump_purchase_order_invoice_fence(p_order);
     snapshot:=private.purchase_order_close_summary(job);$a$,
    $b$     snapshot:=private.purchase_order_close_summary(job);$b$)
 ) v(signature,old_fragment,new_fragment)
 LOOP
   before_sql:=pg_get_functiondef(patch.signature::regprocedure);
   IF (length(before_sql)-length(replace(before_sql,patch.old_fragment,'')))<>length(patch.old_fragment)
   THEN RAISE EXCEPTION 'Expected single financial workflow fragment missing or ambiguous in %',patch.signature; END IF;
   after_sql:=replace(before_sql,patch.old_fragment,patch.new_fragment);
   EXECUTE after_sql;
 END LOOP;
END
$finance_fences$;
