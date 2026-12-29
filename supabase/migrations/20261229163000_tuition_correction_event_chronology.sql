-- Correction execution is factual historical evidence. Preserve already recorded
-- events and allow a legitimate earlier execution to be recorded later; reject
-- future executions and decisions dated before the referenced attempt.
CREATE FUNCTION private.tuition_correction_event_chronology_valid(
 p_event_at timestamptz,p_execution_at timestamptz,p_current_at timestamptz
) RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT p_event_at IS NOT NULL AND p_current_at IS NOT NULL
   AND pg_catalog.isfinite(p_event_at) AND p_event_at<=p_current_at
   AND (p_execution_at IS NULL OR p_event_at>=p_execution_at)
$$;
ALTER FUNCTION private.tuition_correction_event_chronology_valid(timestamptz,timestamptz,timestamptz) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.tuition_correction_event_chronology_valid(timestamptz,timestamptz,timestamptz)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.guard_tuition_correction_event_chronology()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE execution_at timestamptz;
BEGIN
 IF NEW.action IN ('settlement_confirmed','settlement_failed') THEN
   SELECT e.event_at INTO execution_at
   FROM public.tuition_payment_correction_settlement_events e
   WHERE e.id=NEW.parent_event_id AND e.action='execution_recorded'
     AND e.correction_event_id=NEW.correction_event_id;
   -- The existing settlement-event guard validates missing or mismatched parents.
 END IF;
 IF NOT private.tuition_correction_event_chronology_valid(
     NEW.event_at,execution_at,pg_catalog.clock_timestamp()) THEN
   RAISE EXCEPTION 'Tuition correction execution must not be in the future, and settlement cannot precede its execution.'
     USING ERRCODE='22023';
 END IF;
 RETURN NEW;
END
$$;
ALTER FUNCTION private.guard_tuition_correction_event_chronology() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.guard_tuition_correction_event_chronology()
 FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER tuition_correction_event_chronology_guard BEFORE INSERT
 ON public.tuition_payment_correction_settlement_events
 FOR EACH ROW EXECUTE FUNCTION private.guard_tuition_correction_event_chronology();
