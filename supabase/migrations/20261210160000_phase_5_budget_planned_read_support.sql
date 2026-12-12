-- Expose only account labels needed to render existing planned budget lines.
-- Direct chart-of-accounts access remains protected by accounting.view.

CREATE FUNCTION public.list_planned_budget_account_labels()
RETURNS TABLE (
  account_id uuid,
  account_code text,
  account_name text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF NOT public.has_permission('budget', 'view') THEN
    RAISE EXCEPTION 'Permission denied: budget.view is required'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT DISTINCT
    coa.id,
    coa.account_code::text,
    coa.account_name::text
  FROM public.chart_of_accounts AS coa
  WHERE EXISTS (
    SELECT 1
    FROM public.budget_lines AS budget_line
    WHERE budget_line.account_id = coa.id
  )
  ORDER BY coa.account_code::text, coa.id;
END;
$function$;

ALTER FUNCTION public.list_planned_budget_account_labels() OWNER TO postgres;

REVOKE ALL ON FUNCTION public.list_planned_budget_account_labels()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.list_planned_budget_account_labels()
  TO authenticated;
