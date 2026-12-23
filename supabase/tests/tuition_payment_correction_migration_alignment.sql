BEGIN;
DO $$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef('private.tuition_policy_options(date)'::regprocedure)
    INTO v_definition;
  IF position('payment_correction_options' IN v_definition)=0 THEN
    RAISE EXCEPTION 'Tuition policy options no longer expose the payment-correction policy.';
  END IF;

  SELECT pg_get_functiondef('public.record_tuition_payment(uuid,numeric,date,text,text,uuid)'::regprocedure)
    INTO v_definition;
  IF position('tuition_calculate_net_paid_for_installment' IN v_definition)=0 THEN
    RAISE EXCEPTION 'Tuition payment recording does not account for approved refunds and reversals.';
  END IF;

  SELECT pg_get_functiondef('private.tuition_calculate_net_paid_for_installment(uuid)'::regprocedure) INTO v_definition;
  IF position('private.tuition_journal_events' IN v_definition)=0 OR position('ELSE -e.amount' IN v_definition)=0
      OR has_function_privilege('authenticated','private.tuition_calculate_net_paid_for_installment(uuid)','EXECUTE')
      OR has_function_privilege('authenticated','private.tuition_payment_correction_effective_amount(uuid,text)','EXECUTE') THEN
    RAISE EXCEPTION 'Payment balance must consume recognized net financial effects without exposing unrestricted helpers.';
  END IF;

  IF has_function_privilege('anon','public.record_tuition_payment(uuid,numeric,date,text,text,uuid)','EXECUTE')
      OR has_function_privilege('authenticated','public.record_tuition_payment(uuid,numeric,date,text,text)','EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous users must not execute Tuition payment recording.';
  END IF;
END;
$$;
ROLLBACK;
