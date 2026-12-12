-- R1: bound journal-line transfer to the application and aggregate totals in
-- PostgreSQL so large posted histories do not accumulate in route memory.

CREATE FUNCTION public.get_general_ledger_summary(
  p_start_date date,
  p_end_date date
)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path TO ''
AS $function$
  WITH account_totals AS (
    SELECT
      c.id,
      c.account_code,
      c.account_name,
      c.account_name_ku,
      c.account_name_ar,
      c.account_type,
      c.normal_balance,
      c.parent_id,
      count(*)::bigint AS transaction_count,
      sum(l.debit)::numeric(40, 2) AS debit_total,
      sum(l.credit)::numeric(40, 2) AS credit_total
    FROM public.journal_entries AS j
    JOIN public.journal_entry_lines AS l ON l.journal_entry_id = j.id
    JOIN public.chart_of_accounts AS c ON c.id = l.account_id
    WHERE j.status = 'posted'
      AND (p_start_date IS NULL OR j.entry_date >= p_start_date)
      AND (p_end_date IS NULL OR j.entry_date <= p_end_date)
    GROUP BY c.id, c.account_code, c.account_name, c.account_name_ku,
      c.account_name_ar, c.account_type, c.normal_balance, c.parent_id
  ),
  totals AS (
    SELECT
      COALESCE(sum(l.debit), 0)::numeric(40, 2) AS debit_total,
      COALESCE(sum(l.credit), 0)::numeric(40, 2) AS credit_total,
      count(*)::bigint AS transaction_count
    FROM public.journal_entries AS j
    JOIN public.journal_entry_lines AS l ON l.journal_entry_id = j.id
    WHERE j.status = 'posted'
      AND (p_start_date IS NULL OR j.entry_date >= p_start_date)
      AND (p_end_date IS NULL OR j.entry_date <= p_end_date)
  )
  SELECT jsonb_build_object(
    'scope', 'posted_journal_lines',
    'opening_balance', NULL,
    'opening_balance_available', false,
    'opening_balance_note', 'Unavailable because historical completeness has not been established.',
    'debit_total', totals.debit_total::text,
    'credit_total', totals.credit_total::text,
    'transaction_count', totals.transaction_count,
    'accounts', COALESCE((
      SELECT jsonb_agg(jsonb_build_object(
        'id', a.id,
        'account_code', a.account_code,
        'account_name', a.account_name,
        'account_name_ku', a.account_name_ku,
        'account_name_ar', a.account_name_ar,
        'account_type', a.account_type,
        'normal_balance', a.normal_balance,
        'parent_id', a.parent_id,
        'debit_total', a.debit_total::text,
        'credit_total', a.credit_total::text,
        'parent_account', NULL,
        'transactions', '[]'::jsonb
      ) ORDER BY a.account_code, a.id)
      FROM account_totals AS a
    ), '[]'::jsonb)
  )
  FROM totals;
$function$;

CREATE FUNCTION public.get_general_ledger_activity_page(
  p_account_id uuid,
  p_start_date date,
  p_end_date date,
  p_limit integer,
  p_offset integer
)
RETURNS TABLE (
  line_id uuid,
  date date,
  journal_entry_id uuid,
  journal_number text,
  journal_description text,
  reference_number text,
  line_description text,
  debit text,
  credit text
)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path TO ''
AS $function$
BEGIN
  IF p_account_id IS NULL OR p_limit < 1 OR p_limit > 101
     OR p_offset < 0 OR p_offset > 1000000 THEN
    RAISE EXCEPTION 'Invalid General Ledger page request.';
  END IF;

  RETURN QUERY
  SELECT
    l.id,
    j.entry_date,
    j.id,
    j.entry_number::text,
    j.description::text,
    j.reference_number::text,
    l.description,
    l.debit::text,
    l.credit::text
  FROM public.journal_entries AS j
  JOIN public.journal_entry_lines AS l ON l.journal_entry_id = j.id
  WHERE j.status = 'posted'
    AND l.account_id = p_account_id
    AND (p_start_date IS NULL OR j.entry_date >= p_start_date)
    AND (p_end_date IS NULL OR j.entry_date <= p_end_date)
  ORDER BY j.entry_date ASC, j.created_at ASC, j.id ASC, l.line_number ASC
  LIMIT p_limit OFFSET p_offset;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_general_ledger_summary(date, date)
  FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.get_general_ledger_activity_page(uuid, date, date, integer, integer)
  FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.get_general_ledger_summary(date, date)
  TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_general_ledger_activity_page(uuid, date, date, integer, integer)
  TO authenticated;
