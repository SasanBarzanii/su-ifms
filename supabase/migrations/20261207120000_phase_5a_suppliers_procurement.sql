-- Phase 5A: Suppliers and Purchase Orders Foundation
-- Scope-resolved: no total_amount on purchase_orders, no update/delete policies, no supplier invoices, no audit triggers.

CREATE TABLE public.suppliers (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  supplier_code varchar(50) NOT NULL,
  supplier_name varchar(200) NOT NULL,
  contact_person varchar(150) NULL,
  email varchar(255) NULL,
  phone varchar(50) NULL,
  address text NULL,
  tax_id varchar(100) NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT suppliers_pkey PRIMARY KEY (id),
  CONSTRAINT suppliers_supplier_code_key UNIQUE (supplier_code),
  CONSTRAINT suppliers_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id)
);

CREATE TABLE public.purchase_orders (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  po_number varchar(50) NOT NULL,
  supplier_id uuid NOT NULL,
  order_date date NOT NULL,
  status varchar(20) NOT NULL DEFAULT 'draft',
  description text NULL,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT purchase_orders_pkey PRIMARY KEY (id),
  CONSTRAINT purchase_orders_po_number_key UNIQUE (po_number),
  CONSTRAINT purchase_orders_status_check CHECK (status::text = ANY (ARRAY['draft'::character varying, 'submitted'::character varying, 'approved'::character varying, 'completed'::character varying, 'cancelled'::character varying]::text[])),
  CONSTRAINT purchase_orders_supplier_id_fkey FOREIGN KEY (supplier_id) REFERENCES public.suppliers(id) ON DELETE RESTRICT,
  CONSTRAINT purchase_orders_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id)
);

-- Updated_at triggers matching budget_lines pattern
CREATE FUNCTION public.set_suppliers_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$function$;

CREATE TRIGGER suppliers_set_updated_at
BEFORE UPDATE ON public.suppliers
FOR EACH ROW
EXECUTE FUNCTION public.set_suppliers_updated_at();

CREATE FUNCTION public.set_purchase_orders_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$function$;

CREATE TRIGGER purchase_orders_set_updated_at
BEFORE UPDATE ON public.purchase_orders
FOR EACH ROW
EXECUTE FUNCTION public.set_purchase_orders_updated_at();

REVOKE ALL ON FUNCTION public.set_suppliers_updated_at() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.set_purchase_orders_updated_at() FROM PUBLIC, anon, authenticated, service_role;

-- RLS & Grants for suppliers
ALTER TABLE public.suppliers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.suppliers FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.suppliers FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.suppliers TO authenticated;
GRANT INSERT (supplier_code, supplier_name, contact_person, email, phone, address, tax_id, is_active)
  ON TABLE public.suppliers TO authenticated;

CREATE POLICY suppliers_select
ON public.suppliers
FOR SELECT
TO authenticated
USING (public.has_permission('procurement', 'view'));

CREATE POLICY suppliers_insert
ON public.suppliers
FOR INSERT
TO authenticated
WITH CHECK (
  public.has_permission('procurement', 'create')
  AND created_by = auth.uid()
);

-- RLS & Grants for purchase_orders
ALTER TABLE public.purchase_orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.purchase_orders FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.purchase_orders FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.purchase_orders TO authenticated;
GRANT INSERT (po_number, supplier_id, order_date, status, description)
  ON TABLE public.purchase_orders TO authenticated;

CREATE POLICY purchase_orders_select
ON public.purchase_orders
FOR SELECT
TO authenticated
USING (public.has_permission('procurement', 'view'));

CREATE POLICY purchase_orders_insert
ON public.purchase_orders
FOR INSERT
TO authenticated
WITH CHECK (
  public.has_permission('procurement', 'create')
  AND created_by = auth.uid()
);
