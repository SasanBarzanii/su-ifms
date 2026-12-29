-- Disposable database only; neither institutional policies nor event data are seeded.
BEGIN;
DO $chronology$
DECLARE current_at timestamptz:='2026-12-29T12:00:00Z';
BEGIN
 IF private.tuition_correction_event_chronology_valid(current_at+interval '1 second',NULL,current_at)
    OR private.tuition_correction_event_chronology_valid(current_at-interval '2 days',current_at-interval '1 day',current_at)
    OR private.tuition_correction_event_chronology_valid('infinity'::timestamptz,NULL,current_at)
    OR private.tuition_correction_event_chronology_valid('-infinity'::timestamptz,NULL,current_at)
    OR private.tuition_correction_event_chronology_valid(NULL,NULL,current_at) THEN
   RAISE EXCEPTION 'Invalid factual correction chronology was accepted';
 END IF;
 IF NOT private.tuition_correction_event_chronology_valid(current_at,NULL,current_at)
    OR NOT private.tuition_correction_event_chronology_valid(current_at-interval '1 month',NULL,current_at)
    OR NOT private.tuition_correction_event_chronology_valid(current_at,current_at,current_at)
    OR NOT private.tuition_correction_event_chronology_valid(current_at,current_at-interval '1 day',current_at) THEN
   RAISE EXCEPTION 'Valid factual correction chronology was rejected';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM pg_catalog.pg_trigger t
   WHERE t.tgrelid='public.tuition_payment_correction_settlement_events'::regclass
     AND t.tgname='tuition_correction_event_chronology_guard' AND t.tgenabled='O'
     AND t.tgfoid='private.guard_tuition_correction_event_chronology()'::regprocedure) THEN
   RAISE EXCEPTION 'Correction chronology guard is not installed';
 END IF;
END
$chronology$;
ROLLBACK;
