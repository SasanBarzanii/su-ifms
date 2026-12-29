-- Only the private pure formatter and installed definitions are inspected.
-- Do not advance or reset real/public financial sequences.
BEGIN;

DO $reference_width$
DECLARE
  v_signatures text[] := ARRAY[
    'public.create_journal_entry(date,text,text,uuid,jsonb,uuid)',
    'public.create_journal_reversal(uuid,date,uuid,text,uuid)',
    'public.record_tuition_payment(uuid,numeric,date,text,text,uuid)'
  ];
  v_signature text;
  v_expected text;
  v_definition text;
BEGIN
  IF private.format_financial_reference_sequence(1,6) IS DISTINCT FROM '000001'
     OR private.format_financial_reference_sequence(999999,6) IS DISTINCT FROM '999999'
     OR private.format_financial_reference_sequence(1000000,6) IS DISTINCT FROM '1000000'
     OR private.format_financial_reference_sequence(1000001,6) IS DISTINCT FROM '1000001'
     OR private.format_financial_reference_sequence(1,8) IS DISTINCT FROM '00000001'
     OR private.format_financial_reference_sequence(99999999,8) IS DISTINCT FROM '99999999'
     OR private.format_financial_reference_sequence(100000000,8) IS DISTINCT FROM '100000000'
     OR private.format_financial_reference_sequence(100000001,8) IS DISTINCT FROM '100000001'
     OR private.format_financial_reference_sequence(9223372036854775807,6) IS DISTINCT FROM '9223372036854775807' THEN
    RAISE EXCEPTION 'Financial reference sequence formatting must preserve all digits and the historical minimum width.';
  END IF;

  FOREACH v_signature IN ARRAY v_signatures LOOP
    v_definition := pg_get_functiondef(v_signature::regprocedure);
    v_expected := CASE WHEN v_signature LIKE '%tuition_payment%'
      THEN 'private.format_financial_reference_sequence(nextval(''public.tuition_receipt_number_seq''), 8)'
      WHEN v_signature LIKE '%create_journal_reversal%'
      THEN 'private.format_financial_reference_sequence(pg_catalog.nextval(''public.journal_entry_number_seq''), 6)'
      ELSE 'private.format_financial_reference_sequence(nextval(''public.journal_entry_number_seq''), 6)'
      END;
    IF position(v_expected IN v_definition)=0 THEN
      RAISE EXCEPTION 'Current financial reference writer does not use the nontruncating formatter: %',v_signature;
    END IF;
    IF NOT has_function_privilege('authenticated',v_signature,'EXECUTE')
       OR has_function_privilege('anon',v_signature,'EXECUTE') THEN
      RAISE EXCEPTION 'Existing writer privilege changed: %',v_signature;
    END IF;
  END LOOP;
  IF has_function_privilege('authenticated','private.format_financial_reference_sequence(bigint,integer)','EXECUTE')
     OR has_function_privilege('anon','private.format_financial_reference_sequence(bigint,integer)','EXECUTE') THEN
    RAISE EXCEPTION 'Financial reference formatter must remain private.';
  END IF;
END;
$reference_width$;

ROLLBACK;
