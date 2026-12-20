-- Expenses & Suppliers: controlled expenditure, supplier invoice, reimbursement and payment records.
-- Additive only. No role assignments, tax rates, approval limits or automatic journal postings.

INSERT INTO public.permissions (module, action, description) VALUES
('expenses','view','View expense records and registers.'),
('expenses','create','Create expense, supplier invoice and reimbursement drafts.'),
('expenses','submit','Submit expense records for approval.'),
('expenses','approve','Approve expense records created by another user.'),
('expenses','reject','Reject submitted expense records with a reason.'),
('expenses','cancel','Cancel eligible expense records.'),
('expenses','pay','Record payments against approved expense records.'),
('expenses','view_audit','View expense audit history.')
ON CONFLICT (module,action) DO UPDATE SET description=EXCLUDED.description;

CREATE TABLE public.expense_records (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 reference_number varchar(50) NOT NULL UNIQUE,
 expense_type text NOT NULL CHECK(expense_type IN ('direct','supplier_invoice','reimbursement')),
 category text NOT NULL CHECK(length(btrim(category)) BETWEEN 1 AND 100),
 description text NOT NULL CHECK(length(btrim(description)) BETWEEN 1 AND 2000),
 expense_date date NOT NULL,
 due_date date NULL CHECK(due_date IS NULL OR due_date>=expense_date),
 amount numeric(20,2) NOT NULL CHECK(amount>0 AND amount<>'NaN'::numeric),
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 supplier_id uuid NULL REFERENCES public.suppliers(id) ON DELETE RESTRICT,
 purchase_order_id uuid NULL REFERENCES public.purchase_orders(id) ON DELETE RESTRICT,
 supplier_invoice_number varchar(100) NULL,
 claimant_user_id uuid NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 supporting_reference varchar(200) NULL,
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','submitted','approved','rejected','cancelled')),
 rejection_reason text NULL,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 submitted_by uuid NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 submitted_at timestamptz NULL,
 approved_by uuid NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 approved_at timestamptz NULL,
 CHECK (
  (expense_type='supplier_invoice' AND supplier_id IS NOT NULL AND supplier_invoice_number IS NOT NULL AND length(btrim(supplier_invoice_number))>0 AND claimant_user_id IS NULL)
  OR (expense_type='reimbursement' AND supplier_id IS NULL AND purchase_order_id IS NULL AND supplier_invoice_number IS NULL AND claimant_user_id IS NOT NULL)
  OR (expense_type='direct' AND claimant_user_id IS NULL AND supplier_invoice_number IS NULL)
 ),
 CHECK(status<>'approved' OR (approved_by IS NOT NULL AND approved_at IS NOT NULL))
);
CREATE INDEX expense_records_date_idx ON public.expense_records(expense_date DESC,id);
CREATE INDEX expense_records_status_idx ON public.expense_records(status,expense_date DESC);
CREATE INDEX expense_records_supplier_idx ON public.expense_records(supplier_id,expense_date DESC);
CREATE UNIQUE INDEX expense_supplier_invoice_unique ON public.expense_records(supplier_id,supplier_invoice_number) WHERE expense_type='supplier_invoice';

CREATE TABLE public.expense_payments (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 expense_record_id uuid NOT NULL REFERENCES public.expense_records(id) ON DELETE RESTRICT,
 amount numeric(20,2) NOT NULL CHECK(amount>0 AND amount<>'NaN'::numeric),
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 payment_date date NOT NULL,
 payment_method text NOT NULL CHECK(payment_method IN ('cash','bank_transfer','cheque','other')),
 payment_reference varchar(100) NOT NULL CHECK(length(btrim(payment_reference)) BETWEEN 1 AND 100),
 notes varchar(500) NULL,
 recorded_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 recorded_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX expense_payments_record_idx ON public.expense_payments(expense_record_id,payment_date,id);

CREATE FUNCTION public.set_expense_record_updated_at() RETURNS trigger
LANGUAGE plpgsql SET search_path=''
AS $f$ BEGIN NEW.updated_at:=pg_catalog.now(); RETURN NEW; END; $f$;
REVOKE ALL ON FUNCTION public.set_expense_record_updated_at() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER expense_records_set_updated_at BEFORE UPDATE ON public.expense_records
FOR EACH ROW EXECUTE FUNCTION public.set_expense_record_updated_at();

CREATE FUNCTION public.record_expense_audit() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $f$
BEGIN
 IF TG_TABLE_NAME='expense_payments' THEN
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES(auth.uid(),'PAYMENT_RECORDED','expenses',TG_TABLE_NAME,NEW.id,'Expense payment recorded',
   jsonb_build_object('expense_record_id',NEW.expense_record_id,'amount',NEW.amount::text,'currency_code',NEW.currency_code,'payment_date',NEW.payment_date,'payment_method',NEW.payment_method,'payment_reference',NEW.payment_reference));
  RETURN NEW;
 END IF;
 IF TG_OP='INSERT' THEN
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES(auth.uid(),'CREATED','expenses',TG_TABLE_NAME,NEW.id,'Expense record created',
   jsonb_build_object('reference_number',NEW.reference_number,'expense_type',NEW.expense_type,'category',NEW.category,'amount',NEW.amount::text,'currency_code',NEW.currency_code,'status',NEW.status));
 ELSE
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,old_values,new_values)
  VALUES(auth.uid(),'STATUS_CHANGED','expenses',TG_TABLE_NAME,NEW.id,'Expense record status changed',
   jsonb_build_object('status',OLD.status),jsonb_build_object('status',NEW.status,'rejection_reason',NEW.rejection_reason,'submitted_by',NEW.submitted_by,'approved_by',NEW.approved_by));
 END IF;
 RETURN NEW;
END;
$f$;
ALTER FUNCTION public.record_expense_audit() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.record_expense_audit() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER expense_records_audit_insert AFTER INSERT ON public.expense_records FOR EACH ROW EXECUTE FUNCTION public.record_expense_audit();
CREATE TRIGGER expense_records_audit_update AFTER UPDATE OF status,rejection_reason,submitted_by,submitted_at,approved_by,approved_at ON public.expense_records FOR EACH ROW EXECUTE FUNCTION public.record_expense_audit();
CREATE TRIGGER expense_payments_audit_insert AFTER INSERT ON public.expense_payments FOR EACH ROW EXECUTE FUNCTION public.record_expense_audit();

ALTER TABLE public.expense_records ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_records FORCE ROW LEVEL SECURITY;
ALTER TABLE public.expense_payments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expense_payments FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.expense_records,public.expense_payments FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON TABLE public.expense_records,public.expense_payments TO authenticated;
CREATE POLICY expense_records_select_permission ON public.expense_records FOR SELECT TO authenticated USING(public.has_permission('expenses','view'));
CREATE POLICY expense_payments_select_permission ON public.expense_payments FOR SELECT TO authenticated USING(public.has_permission('expenses','view'));

CREATE FUNCTION public.create_expense_record(
 p_reference_number text,p_expense_type text,p_category text,p_description text,p_expense_date date,p_due_date date,
 p_amount numeric,p_currency_code text,p_supplier_id uuid,p_purchase_order_id uuid,p_supplier_invoice_number text,p_supporting_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $f$
DECLARE v_id uuid; v_claimant uuid; v_po_supplier uuid;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required.' USING ERRCODE='42501'; END IF;
 IF NOT public.has_permission('expenses','create') THEN RAISE EXCEPTION 'Expense creation permission denied.' USING ERRCODE='42501'; END IF;
 IF p_reference_number IS NULL OR length(btrim(p_reference_number)) NOT BETWEEN 1 AND 50 OR p_expense_type NOT IN('direct','supplier_invoice','reimbursement')
 OR p_category IS NULL OR length(btrim(p_category)) NOT BETWEEN 1 AND 100 OR p_description IS NULL OR length(btrim(p_description)) NOT BETWEEN 1 AND 2000
 OR p_expense_date IS NULL OR p_amount IS NULL OR p_amount<=0 OR p_amount<>round(p_amount,2) OR p_amount>=1000000000000000000 OR p_currency_code IS NULL OR (p_due_date IS NOT NULL AND p_due_date<p_expense_date)
 THEN RAISE EXCEPTION 'Invalid expense record.' USING ERRCODE='22023'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.currencies WHERE currency_code=p_currency_code) THEN RAISE EXCEPTION 'Unsupported currency.' USING ERRCODE='22023'; END IF;
 IF p_expense_type='supplier_invoice' THEN
  IF p_supplier_id IS NULL OR p_supplier_invoice_number IS NULL OR length(btrim(p_supplier_invoice_number)) NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'Supplier and invoice number are required.' USING ERRCODE='22023'; END IF;
 ELSIF p_expense_type='reimbursement' THEN
  IF p_supplier_id IS NOT NULL OR p_purchase_order_id IS NOT NULL OR p_supplier_invoice_number IS NOT NULL THEN RAISE EXCEPTION 'Reimbursements cannot be linked to suppliers or purchase orders.' USING ERRCODE='22023'; END IF;
  v_claimant:=auth.uid();
 ELSIF p_supplier_invoice_number IS NOT NULL THEN RAISE EXCEPTION 'Invoice number is only valid for supplier invoices.' USING ERRCODE='22023';
 END IF;
 IF p_supplier_id IS NOT NULL AND NOT public.has_permission('procurement','view') THEN RAISE EXCEPTION 'Supplier access permission required.' USING ERRCODE='42501'; END IF;
 IF p_supplier_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.suppliers WHERE id=p_supplier_id AND is_active) THEN RAISE EXCEPTION 'Selected supplier is unavailable.' USING ERRCODE='22023'; END IF;
 IF p_purchase_order_id IS NOT NULL THEN
  SELECT supplier_id INTO v_po_supplier FROM public.purchase_orders WHERE id=p_purchase_order_id;
  IF NOT FOUND OR p_supplier_id IS DISTINCT FROM v_po_supplier THEN RAISE EXCEPTION 'Purchase order is unavailable or its supplier does not match.' USING ERRCODE='22023'; END IF;
 END IF;
 INSERT INTO public.expense_records(reference_number,expense_type,category,description,expense_date,due_date,amount,currency_code,supplier_id,purchase_order_id,supplier_invoice_number,claimant_user_id,supporting_reference,created_by)
 VALUES(btrim(p_reference_number),p_expense_type,btrim(p_category),btrim(p_description),p_expense_date,p_due_date,p_amount,p_currency_code,p_supplier_id,p_purchase_order_id,NULLIF(btrim(p_supplier_invoice_number),''),v_claimant,NULLIF(btrim(p_supporting_reference),''),auth.uid())
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$f$;

CREATE FUNCTION public.transition_expense_record(p_expense_record_id uuid,p_action text,p_reason text DEFAULT NULL)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $f$
DECLARE v public.expense_records%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required.' USING ERRCODE='42501'; END IF;
 SELECT * INTO v FROM public.expense_records WHERE id=p_expense_record_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Expense record not found.' USING ERRCODE='P0002'; END IF;
 IF p_action='submit' THEN
  IF NOT public.has_permission('expenses','submit') THEN RAISE EXCEPTION 'Submission permission denied.' USING ERRCODE='42501'; END IF;
  IF v.status NOT IN('draft','rejected') THEN RAISE EXCEPTION 'Only draft or rejected records can be submitted.' USING ERRCODE='22023'; END IF;
  UPDATE public.expense_records SET status='submitted',submitted_by=auth.uid(),submitted_at=now(),rejection_reason=NULL,approved_by=NULL,approved_at=NULL WHERE id=p_expense_record_id;
 ELSIF p_action='approve' THEN
  IF NOT public.has_permission('expenses','approve') THEN RAISE EXCEPTION 'Approval permission denied.' USING ERRCODE='42501'; END IF;
  IF v.status<>'submitted' THEN RAISE EXCEPTION 'Only submitted records can be approved.' USING ERRCODE='22023'; END IF;
  IF v.created_by=auth.uid() THEN RAISE EXCEPTION 'Creator cannot approve their own expense.' USING ERRCODE='42501'; END IF;
  UPDATE public.expense_records SET status='approved',approved_by=auth.uid(),approved_at=now() WHERE id=p_expense_record_id;
 ELSIF p_action='reject' THEN
  IF NOT public.has_permission('expenses','reject') THEN RAISE EXCEPTION 'Rejection permission denied.' USING ERRCODE='42501'; END IF;
  IF v.status<>'submitted' OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 1000 THEN RAISE EXCEPTION 'A submitted record and rejection reason are required.' USING ERRCODE='22023'; END IF;
  UPDATE public.expense_records SET status='rejected',rejection_reason=btrim(p_reason) WHERE id=p_expense_record_id;
 ELSIF p_action='cancel' THEN
  IF NOT public.has_permission('expenses','cancel') THEN RAISE EXCEPTION 'Cancellation permission denied.' USING ERRCODE='42501'; END IF;
  IF v.status NOT IN('draft','submitted','rejected') THEN RAISE EXCEPTION 'This expense cannot be cancelled.' USING ERRCODE='22023'; END IF;
  UPDATE public.expense_records SET status='cancelled' WHERE id=p_expense_record_id;
 ELSE RAISE EXCEPTION 'Unsupported expense action.' USING ERRCODE='22023';
 END IF;
 RETURN p_action;
END;
$f$;

CREATE FUNCTION public.record_expense_payment(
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
 OR p_payment_method NOT IN('cash','bank_transfer','cheque','other') OR p_payment_reference IS NULL OR length(btrim(p_payment_reference)) NOT BETWEEN 1 AND 100
 OR (p_notes IS NOT NULL AND length(p_notes)>500) THEN RAISE EXCEPTION 'Invalid payment details.' USING ERRCODE='22023'; END IF;
 SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.expense_payments WHERE expense_record_id=p_expense_record_id;
 IF v_paid+p_amount>v.amount THEN RAISE EXCEPTION 'Payment exceeds outstanding balance.' USING ERRCODE='22023'; END IF;
 INSERT INTO public.expense_payments(expense_record_id,amount,currency_code,payment_date,payment_method,payment_reference,notes,recorded_by)
 VALUES(p_expense_record_id,p_amount,p_currency_code,p_payment_date,p_payment_method,btrim(p_payment_reference),NULLIF(btrim(p_notes),''),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$f$;

ALTER FUNCTION public.create_expense_record(text,text,text,text,date,date,numeric,text,uuid,uuid,text,text) OWNER TO postgres;
ALTER FUNCTION public.transition_expense_record(uuid,text,text) OWNER TO postgres;
ALTER FUNCTION public.record_expense_payment(uuid,numeric,text,date,text,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_expense_record(text,text,text,text,date,date,numeric,text,uuid,uuid,text,text) FROM PUBLIC,anon,postgres,service_role;
REVOKE ALL ON FUNCTION public.transition_expense_record(uuid,text,text) FROM PUBLIC,anon,postgres,service_role;
REVOKE ALL ON FUNCTION public.record_expense_payment(uuid,numeric,text,date,text,text,text) FROM PUBLIC,anon,postgres,service_role;
GRANT EXECUTE ON FUNCTION public.create_expense_record(text,text,text,text,date,date,numeric,text,uuid,uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.transition_expense_record(uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_expense_payment(uuid,numeric,text,date,text,text,text) TO authenticated;
