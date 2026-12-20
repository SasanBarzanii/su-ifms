-- Connect Expenses to approved, effective-dated Institutional Configuration.
-- No expense records or institutional values are seeded or rewritten.

CREATE OR REPLACE FUNCTION private.expense_policy_options(p_on_date date)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $function$
 SELECT COALESCE((
  SELECT CASE WHEN s.value_type='json' AND jsonb_typeof(s.value_text::jsonb)='object'
    THEN s.value_text::jsonb ELSE '{}'::jsonb END
  FROM public.institutional_policy_settings s
  WHERE s.setting_key='expenses.options'
   AND s.status IN('active','superseded')
   AND s.effective_from<=p_on_date
   AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
 ),'{}'::jsonb);
$function$;
ALTER FUNCTION private.expense_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.expense_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.expense_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT public.has_permission('expenses','view') THEN
  RAISE EXCEPTION 'Expense policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 RETURN private.expense_policy_options(p_on_date);
END;
$function$;
ALTER FUNCTION public.expense_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.expense_policy_options(date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.expense_policy_options(date) TO authenticated;

CREATE OR REPLACE FUNCTION private.expense_policy_option_allowed(p_group text,p_value text,p_on_date date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $function$
 SELECT p_value IS NOT NULL AND p_on_date IS NOT NULL AND EXISTS(
  SELECT 1 FROM jsonb_array_elements(
   CASE WHEN jsonb_typeof(private.expense_policy_options(p_on_date)->p_group)='array'
    THEN private.expense_policy_options(p_on_date)->p_group ELSE '[]'::jsonb END
  ) AS option(item)
  WHERE jsonb_typeof(item)='object' AND item->>'value'=p_value
 );
$function$;
ALTER FUNCTION private.expense_policy_option_allowed(text,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.expense_policy_option_allowed(text,text,date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.enforce_expense_institutional_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_options jsonb;
BEGIN
 IF TG_TABLE_NAME='expense_records' THEN
  v_options:=private.expense_policy_options(NEW.expense_date);
  IF NOT private.expense_policy_option_allowed('categories',NEW.category,NEW.expense_date)
   OR NOT private.expense_policy_option_allowed('currencies',NEW.currency_code,NEW.expense_date) THEN
   RAISE EXCEPTION 'EXPENSE_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
  END IF;
  IF COALESCE((v_options->>'require_supporting_document')::boolean,false)
   AND NULLIF(btrim(NEW.supporting_reference),'') IS NULL THEN
   RAISE EXCEPTION 'EXPENSE_SUPPORTING_DOCUMENT_REQUIRED' USING ERRCODE='P0001';
  END IF;
 ELSIF TG_TABLE_NAME='expense_payments' THEN
  IF NOT private.expense_policy_option_allowed('payment_methods',NEW.payment_method,NEW.payment_date) THEN
   RAISE EXCEPTION 'EXPENSE_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
  END IF;
 END IF;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION private.enforce_expense_institutional_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.enforce_expense_institutional_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER expense_records_institutional_policy
 BEFORE INSERT ON public.expense_records FOR EACH ROW
 EXECUTE FUNCTION private.enforce_expense_institutional_policy();
CREATE TRIGGER expense_payments_institutional_policy
 BEFORE INSERT ON public.expense_payments FOR EACH ROW
 EXECUTE FUNCTION private.enforce_expense_institutional_policy();
