\set ON_ERROR_STOP on
BEGIN;
DO $attendance_financial_rounding$
DECLARE def text;
BEGIN
 IF NOT EXISTS(
  SELECT 1 FROM pg_trigger
  WHERE tgrelid='public.attendance_financial_policy_versions'::regclass
   AND tgname='attendance_financial_policy_rounding_validate' AND tgenabled='O'
 ) THEN RAISE EXCEPTION 'Financial policy rounding validation trigger is required'; END IF;
 IF NOT EXISTS(
  SELECT 1 FROM pg_trigger
  WHERE tgrelid='public.attendance_financial_impacts'::regclass
   AND tgname='attendance_financial_impact_rounding' AND tgenabled='O'
 ) THEN RAISE EXCEPTION 'Financial impact rounding trigger is required'; END IF;
 SELECT pg_get_functiondef('private.validate_attendance_financial_rule_rounding(jsonb)'::regprocedure) INTO def;
 IF position('rounding_scale' in def)=0 OR position('rounding_method' in def)=0
  OR position('half_up' in def)=0 OR position('truncate' in def)=0
  OR position('ceiling' in def)=0 OR position('floor' in def)=0
  OR position('0|[1-6]' in def)=0 THEN
  RAISE EXCEPTION 'Rounding configuration must be paired, bounded and allowlisted';
 END IF;
 SELECT pg_get_functiondef('private.apply_attendance_financial_rounding()'::regprocedure) INTO def;
 IF position('round(' in def)=0 OR position('trunc(' in def)=0
  OR position('ceil(' in def)=0 OR position('floor(' in def)=0
  OR position('unrounded_amount' in def)=0 OR position('rule_snapshot' in def)=0 THEN
  RAISE EXCEPTION 'Financial impacts must retain the unrounded amount and apply the selected rounding method';
 END IF;
 IF has_function_privilege('authenticated','private.apply_attendance_financial_rounding()','EXECUTE')
  OR has_function_privilege('anon','private.apply_attendance_financial_rounding()','EXECUTE') THEN
  RAISE EXCEPTION 'Financial rounding trigger helper must remain private';
 END IF;
END
$attendance_financial_rounding$;
ROLLBACK;
