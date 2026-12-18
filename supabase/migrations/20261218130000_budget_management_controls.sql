-- Budget Management: controlled account-level annual planned allocations.
-- This deliberately does not invent departments, currency, commitments, or actual expenditure.

INSERT INTO public.permissions (module, action, description)
VALUES
  ('budget', 'view', 'View annual planned budget allocations'),
  ('budget', 'edit', 'Create and revise annual planned budget allocations')
ON CONFLICT (module, action) DO NOTHING;

CREATE OR REPLACE FUNCTION public.list_budget_account_options()
RETURNS TABLE (account_id uuid, account_code text, account_name text, account_type text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('budget', 'edit') THEN
    RAISE EXCEPTION 'Permission denied: budget.edit is required' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  SELECT coa.id, coa.account_code::text, coa.account_name::text, coa.account_type::text
  FROM public.chart_of_accounts AS coa
  WHERE coa.is_active AND coa.is_postable
  ORDER BY coa.account_code, coa.id;
END;
$function$;
ALTER FUNCTION public.list_budget_account_options() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.list_budget_account_options() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_budget_account_options() TO authenticated;

CREATE OR REPLACE FUNCTION public.validate_budget_line_account()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.chart_of_accounts AS coa
    WHERE coa.id = NEW.account_id AND coa.is_active AND coa.is_postable
  ) THEN
    RAISE EXCEPTION 'Budget allocations require an active, postable account.' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.validate_budget_line_account() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.validate_budget_line_account() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER budget_lines_validate_account
BEFORE INSERT OR UPDATE OF account_id ON public.budget_lines
FOR EACH ROW EXECUTE FUNCTION public.validate_budget_line_account();

CREATE OR REPLACE FUNCTION public.audit_budget_line_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF TG_OP = 'INSERT' THEN
    INSERT INTO public.audit_logs (user_id, action, module, table_name, record_id, description, new_values)
    VALUES (auth.uid(), 'CREATE', 'budget', 'budget_lines', NEW.id,
      'Created annual planned budget allocation',
      jsonb_build_object('financial_year', NEW.financial_year, 'account_id', NEW.account_id,
        'planned_amount', NEW.planned_amount::text));
    RETURN NEW;
  END IF;
  INSERT INTO public.audit_logs (user_id, action, module, table_name, record_id, description, old_values, new_values)
  VALUES (auth.uid(), 'UPDATE', 'budget', 'budget_lines', NEW.id,
    'Updated annual planned budget allocation',
    jsonb_build_object('financial_year', OLD.financial_year, 'account_id', OLD.account_id,
      'planned_amount', OLD.planned_amount::text),
    jsonb_build_object('financial_year', NEW.financial_year, 'account_id', NEW.account_id,
      'planned_amount', NEW.planned_amount::text));
  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.audit_budget_line_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.audit_budget_line_change() FROM PUBLIC, anon, authenticated, service_role;
CREATE TRIGGER budget_lines_audit_change
AFTER INSERT OR UPDATE ON public.budget_lines
FOR EACH ROW EXECUTE FUNCTION public.audit_budget_line_change();
