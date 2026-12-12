-- Keep the existing PO register insert contract, but make its draft-only
-- boundary hold for direct authenticated database clients as well as the API.
-- Do not revoke service_role privileges or alter existing PO rows.

REVOKE INSERT ON TABLE public.purchase_orders FROM PUBLIC, anon, authenticated;
-- Clear prior column-level grants too, including the original status grant and
-- any system-field grants, before restoring the five supported business fields.
REVOKE INSERT (
  id, po_number, supplier_id, order_date, status, description, created_by,
  created_at, updated_at, currency_code
) ON TABLE public.purchase_orders FROM PUBLIC, anon, authenticated;

GRANT INSERT (po_number, supplier_id, order_date, description, currency_code)
  ON TABLE public.purchase_orders TO authenticated;

-- Preserve the existing procurement capability and creator checks, adding the
-- required initial state to the original permissive insert policy.
DROP POLICY purchase_orders_insert ON public.purchase_orders;
CREATE POLICY purchase_orders_insert
ON public.purchase_orders
FOR INSERT
TO authenticated
WITH CHECK (
  public.has_permission('procurement', 'create')
  AND created_by = auth.uid()
  AND status = 'draft'
);

-- Restrictive policies combine with permissive policies using AND. This second
-- guard prevents a later permissive INSERT policy from reopening initial state.
DROP POLICY IF EXISTS purchase_orders_insert_draft_only ON public.purchase_orders;
CREATE POLICY purchase_orders_insert_draft_only
ON public.purchase_orders
AS RESTRICTIVE
FOR INSERT
TO authenticated
WITH CHECK (status = 'draft');
