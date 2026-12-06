CREATE TABLE public.budget_lines (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  financial_year integer NOT NULL,
  account_id uuid NOT NULL,
  planned_amount numeric(20, 2) NOT NULL,
  created_by uuid NOT NULL DEFAULT auth.uid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT budget_lines_pkey PRIMARY KEY (id),
  CONSTRAINT budget_lines_financial_year_range_check
    CHECK (financial_year BETWEEN 1 AND 9999),
  -- Active/postable account eligibility remains unresolved and is not enforced.
  CONSTRAINT budget_lines_account_id_fkey
    FOREIGN KEY (account_id)
    REFERENCES public.chart_of_accounts (id)
    ON DELETE RESTRICT,
  CONSTRAINT budget_lines_planned_amount_nonnegative_check
    CHECK (planned_amount >= 0 AND planned_amount <> 'NaN'::numeric),
  CONSTRAINT budget_lines_financial_year_account_id_key
    UNIQUE (financial_year, account_id)
);

CREATE FUNCTION public.set_budget_lines_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  NEW.updated_at := pg_catalog.now();
  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.set_budget_lines_updated_at()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER budget_lines_set_updated_at
BEFORE UPDATE ON public.budget_lines
FOR EACH ROW
EXECUTE FUNCTION public.set_budget_lines_updated_at();

ALTER TABLE public.budget_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.budget_lines FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.budget_lines
  FROM PUBLIC, anon, authenticated, service_role;

GRANT SELECT ON TABLE public.budget_lines TO authenticated;
GRANT INSERT (financial_year, account_id, planned_amount)
  ON TABLE public.budget_lines TO authenticated;
GRANT UPDATE (financial_year, account_id, planned_amount)
  ON TABLE public.budget_lines TO authenticated;

CREATE POLICY budget_lines_select
ON public.budget_lines
FOR SELECT
TO authenticated
USING (public.has_permission('budget', 'view'));

CREATE POLICY budget_lines_insert
ON public.budget_lines
FOR INSERT
TO authenticated
WITH CHECK (
  public.has_permission('budget', 'edit')
  AND created_by = auth.uid()
);

CREATE POLICY budget_lines_update
ON public.budget_lines
FOR UPDATE
TO authenticated
USING (public.has_permission('budget', 'edit'))
WITH CHECK (public.has_permission('budget', 'edit'));

-- Budget audit integration is deferred; record_accounting_audit() hard-codes module = 'accounting'.
