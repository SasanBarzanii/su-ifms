-- Allow institutionally configured payment method identifiers in Expenses.
-- This is additive because the original workflow migration is already part of main.

ALTER TABLE public.expense_payments
 DROP CONSTRAINT IF EXISTS expense_payments_payment_method_check;

CREATE OR REPLACE FUNCTION public.record_expense_payment(
 p_expense_record_id uuid,p_amount numeric,p_currency_code text,p_payment_date date,p_payment_method text,p_payment_reference text,p_notes text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $f$
DECLARE v public.expense_records%ROWTYPE; v_paid numeric(20,2); v_id uuid;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required.' USING ERRCODE='42501'; END IF;
 IF NOT public.has_permission('expenses','pay') THEN RAISE EXCEPTION 'Payment permission denied.' USING ERRCODE='42501'; END IF;
 SELECT * INTO v FROM public.expense_records WHERE id=p_expense_record_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Expense record not found.' USING ERRCODE='P0002'; END IF;
 IF v.status<>'approved' THEN RAISE EXCEPTION 'Only approved expenses can receive payments.' USING ERRCODE='22023'; END IF;
 IF p_amount IS NULL OR p_amount<=0 OR p_amount<>round(p_amount,2) OR p_amount>=1000000000000000000 OR p_currency_code IS DISTINCT FROM v.currency_code OR p_payment_date IS NULL
 OR p_payment_method IS NULL OR length(btrim(p_payment_method)) NOT BETWEEN 1 AND 80
 OR p_payment_reference IS NULL OR length(btrim(p_payment_reference)) NOT BETWEEN 1 AND 100
 OR (p_notes IS NOT NULL AND length(p_notes)>500) THEN RAISE EXCEPTION 'Invalid payment details.' USING ERRCODE='22023'; END IF;
 SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.expense_payments WHERE expense_record_id=p_expense_record_id;
 IF v_paid+p_amount>v.amount THEN RAISE EXCEPTION 'Payment exceeds outstanding balance.' USING ERRCODE='22023'; END IF;
 INSERT INTO public.expense_payments(expense_record_id,amount,currency_code,payment_date,payment_method,payment_reference,notes,recorded_by)
 VALUES(p_expense_record_id,p_amount,p_currency_code,p_payment_date,p_payment_method,btrim(p_payment_reference),NULLIF(btrim(p_notes),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$f$;
ALTER FUNCTION public.record_expense_payment(uuid,numeric,text,date,text,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_expense_payment(uuid,numeric,text,date,text,text,text) FROM PUBLIC,anon,postgres,service_role;
GRANT EXECUTE ON FUNCTION public.record_expense_payment(uuid,numeric,text,date,text,text,text) TO authenticated;
