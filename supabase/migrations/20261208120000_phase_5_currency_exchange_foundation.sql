-- Phase 5 currency and exchange-rate foundation.
-- No role assignments or rate-source policy are established here.

CREATE TABLE public.currencies (
  currency_code varchar(3) NOT NULL,
  currency_name text NOT NULL,
  CONSTRAINT currencies_pkey PRIMARY KEY (currency_code),
  CONSTRAINT currencies_iso_code_check
    CHECK (currency_code ~ '^[A-Z]{3}$')
);

INSERT INTO public.currencies (currency_code, currency_name)
VALUES
  ('IQD', 'Iraqi Dinar'),
  ('USD', 'US Dollar')
ON CONFLICT (currency_code) DO NOTHING;

ALTER TABLE public.currencies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.currencies FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.currencies
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.currencies TO authenticated;

CREATE POLICY currencies_select_authenticated
ON public.currencies
FOR SELECT
TO authenticated
USING (true);

CREATE TABLE public.exchange_rates (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  currency_code varchar(3) NOT NULL,
  rate_to_iqd numeric(24, 12) NOT NULL,
  rate_type text NOT NULL,
  source text NOT NULL,
  effective_date date NOT NULL,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT exchange_rates_pkey PRIMARY KEY (id),
  CONSTRAINT exchange_rates_currency_code_fkey
    FOREIGN KEY (currency_code)
    REFERENCES public.currencies (currency_code)
    ON DELETE RESTRICT,
  CONSTRAINT exchange_rates_non_base_currency_check
    CHECK (currency_code <> 'IQD'),
  CONSTRAINT exchange_rates_positive_rate_check
    CHECK (rate_to_iqd > 0 AND rate_to_iqd <> 'NaN'::numeric),
  CONSTRAINT exchange_rates_created_by_fkey
    FOREIGN KEY (created_by) REFERENCES auth.users (id)
);

CREATE INDEX exchange_rates_currency_effective_date_idx
  ON public.exchange_rates (currency_code, effective_date DESC);

CREATE FUNCTION public.audit_exchange_rate_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  INSERT INTO public.audit_logs (
    user_id,
    action,
    module,
    table_name,
    record_id,
    description,
    new_values
  )
  VALUES (
    (SELECT auth.uid()),
    'INSERT',
    'exchange_rates',
    'exchange_rates',
    NEW.id,
    'INSERT operation on exchange_rates',
    to_jsonb(NEW)
  );

  RETURN NEW;
END;
$function$;

ALTER FUNCTION public.audit_exchange_rate_insert() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.audit_exchange_rate_insert()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER exchange_rates_audit_insert
AFTER INSERT ON public.exchange_rates
FOR EACH ROW
EXECUTE FUNCTION public.audit_exchange_rate_insert();

CREATE FUNCTION public.prevent_exchange_rate_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Exchange-rate records are append-only.';
  RETURN NULL;
END;
$function$;

REVOKE ALL ON FUNCTION public.prevent_exchange_rate_mutation()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER exchange_rates_append_only
BEFORE UPDATE OR DELETE ON public.exchange_rates
FOR EACH ROW
EXECUTE FUNCTION public.prevent_exchange_rate_mutation();

ALTER TABLE public.exchange_rates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.exchange_rates FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.exchange_rates
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.exchange_rates TO authenticated;
GRANT INSERT (
  currency_code,
  rate_to_iqd,
  rate_type,
  source,
  effective_date
)
  ON TABLE public.exchange_rates TO authenticated;

CREATE POLICY exchange_rates_select_permission
ON public.exchange_rates
FOR SELECT
TO authenticated
USING (
  public.has_permission('exchange_rates', 'view')
  OR public.has_permission('exchange_rates', 'manage')
);

CREATE POLICY exchange_rates_insert_permission
ON public.exchange_rates
FOR INSERT
TO authenticated
WITH CHECK (
  public.has_permission('exchange_rates', 'manage')
  AND created_by = (SELECT auth.uid())
);

INSERT INTO public.permissions (module, action, description)
VALUES
  ('exchange_rates', 'view', 'View recorded exchange-rate source entries.'),
  ('exchange_rates', 'manage', 'Append exchange-rate source entries.')
ON CONFLICT (module, action) DO NOTHING;

ALTER TABLE public.purchase_orders
  ADD COLUMN currency_code varchar(3) NOT NULL DEFAULT 'IQD';

GRANT INSERT (currency_code)
  ON TABLE public.purchase_orders TO authenticated;

ALTER TABLE public.purchase_orders
  ADD CONSTRAINT purchase_orders_currency_code_fkey
  FOREIGN KEY (currency_code)
  REFERENCES public.currencies (currency_code)
  ON DELETE RESTRICT;
