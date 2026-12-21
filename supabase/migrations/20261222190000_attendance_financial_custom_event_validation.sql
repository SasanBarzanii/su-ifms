-- Validate policy custom event identifiers before the policy version can be approved.
CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_item jsonb; k text; v_next integer; v_value public.attendance_financial_classification_values%ROWTYPE; v_duplicates integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_policies') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial policy management permission is required.' USING ERRCODE='42501';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(NEW.policy_code,0));
 SELECT COALESCE(max(version),0)+1 INTO v_next FROM public.attendance_financial_policy_versions WHERE policy_code=NEW.policy_code;
 NEW.version:=v_next;
 SELECT v.* INTO v_value FROM public.attendance_financial_classification_values v
 JOIN public.attendance_financial_classification_value_decisions d ON d.classification_value_id=v.id AND d.decision='approved'
 WHERE v.id=NEW.classification_value_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial policy must reference an approved employee classification value.'; END IF;
 IF jsonb_typeof(NEW.rules)<>'object' THEN RAISE EXCEPTION 'Financial policy rules must be a JSON object.'; END IF;
 FOREACH k IN ARRAY ARRAY['full_day_absence','partial_absence','lateness','early_departure'] LOOP
  IF jsonb_typeof(NEW.rules->k) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Financial policy requires a % rule object.',k; END IF;
  PERFORM private.validate_attendance_financial_rule(NEW.rules->k);
 END LOOP;
 IF jsonb_typeof(NEW.rules->'other_events') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Financial policy requires an other_events array.'; END IF;
 FOR v_item IN SELECT value FROM jsonb_array_elements(NEW.rules->'other_events') LOOP
  IF jsonb_typeof(v_item) IS DISTINCT FROM 'object'
   OR NULLIF(btrim(v_item->>'event_code'),'') IS NULL
   OR (v_item->>'event_code') !~ '^[a-z][a-z0-9_]{1,79}$'
   OR v_item->>'event_code' IN('full_day_absence','partial_absence','lateness','early_departure')
   OR jsonb_typeof(v_item->'rule') IS DISTINCT FROM 'object' THEN
   RAISE EXCEPTION 'Each additional event requires a unique lower-case event code and a rule object.';
  END IF;
  SELECT count(*) INTO v_duplicates FROM jsonb_array_elements(NEW.rules->'other_events') x(value)
  WHERE x.value->>'event_code'=v_item->>'event_code';
  IF v_duplicates>1 THEN RAISE EXCEPTION 'A financial policy cannot define the same additional event more than once.'; END IF;
  PERFORM private.validate_attendance_financial_rule(v_item->'rule');
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy() FROM PUBLIC,anon,authenticated,service_role;
