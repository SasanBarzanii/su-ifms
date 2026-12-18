-- Harden direct authenticated RPC calls as well as API-mediated General Ledger requests.
-- NULL pagination values must not bypass PL/pgSQL IF validation (NULL comparisons are UNKNOWN).

CREATE OR REPLACE FUNCTION public.get_general_ledger_activity_page(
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
  IF p_account_id IS NULL
     OR p_limit IS NULL
     OR p_offset IS NULL
     OR p_limit NOT BETWEEN 1 AND 101
     OR p_offset NOT BETWEEN 0 AND 1000000
     OR (p_start_date IS NOT NULL AND p_end_date IS NOT NULL AND p_start_date > p_end_date) THEN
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
