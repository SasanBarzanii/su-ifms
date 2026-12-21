-- Add explicit, optional, effective-dated rounding configuration to Attendance financial rules.
-- No rounding scale or method is seeded; both remain unset until authorized policy configuration.
CREATE OR REPLACE FUNCTION private.validate_attendance_financial_rule_rounding(p_rule jsonb)
RETURNS void LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_scale text; v_method text;
BEGIN
 IF (p_rule ? 'rounding_scale') IS DISTINCT FROM (p_rule ? 'rounding_method') THEN
  RAISE EXCEPTION 'Rounding scale and rounding method must be configured together.';
 END IF;
 IF NOT(p_rule ? 'rounding_scale') THEN RETURN; END IF;
 IF jsonb_typeof(p_rule->'rounding_scale') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'rounding_method') NOT IN('string','null') THEN
  RAISE EXCEPTION 'Rounding scale and method have invalid types.';
 END IF;
 v_scale:=p_rule->>'rounding_scale';v_method:=p_rule->>'rounding_method';
 IF v_scale IS NULL AND v_method IS NULL THEN RETURN; END IF;
 IF v_scale IS NULL OR v_method IS NULL OR v_scale !~ '^(0|[1-6])$'
  OR v_method NOT IN('half_up','truncate','ceiling','floor') THEN
  RAISE EXCEPTION 'Configure a rounding scale from zero to six and a supported rounding method.';
 END IF;
END $$;
ALTER FUNCTION private.validate_attendance_financial_rule_rounding(jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_rule_rounding(jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy_rounding()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_item jsonb; v_rule jsonb;
BEGIN
 FOREACH v_rule IN ARRAY ARRAY[
  NEW.rules->'full_day_absence',NEW.rules->'partial_absence',
  NEW.rules->'lateness',NEW.rules->'early_departure'
 ] LOOP
  PERFORM private.validate_attendance_financial_rule_rounding(v_rule);
 END LOOP;
 FOR v_item IN SELECT value FROM jsonb_array_elements(NEW.rules->'other_events') LOOP
  PERFORM private.validate_attendance_financial_rule_rounding(v_item->'rule');
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy_rounding() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy_rounding() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_rounding_validate
 BEFORE INSERT ON public.attendance_financial_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy_rounding();

CREATE OR REPLACE FUNCTION private.apply_attendance_financial_rounding()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_scale integer; v_method text; v_unrounded numeric;
BEGIN
 IF NEW.proposed_amount IS NULL THEN RETURN NEW; END IF;
 IF NOT(NEW.rule_snapshot ? 'rounding_scale') OR NOT(NEW.rule_snapshot ? 'rounding_method')
  OR NEW.rule_snapshot->>'rounding_scale' IS NULL OR NEW.rule_snapshot->>'rounding_method' IS NULL THEN
  RETURN NEW;
 END IF;
 v_scale:=(NEW.rule_snapshot->>'rounding_scale')::integer;
 v_method:=NEW.rule_snapshot->>'rounding_method';
 v_unrounded:=NEW.proposed_amount;
 CASE v_method
  WHEN 'half_up' THEN NEW.proposed_amount:=round(v_unrounded,v_scale);
  WHEN 'truncate' THEN NEW.proposed_amount:=trunc(v_unrounded,v_scale);
  WHEN 'ceiling' THEN NEW.proposed_amount:=ceil(v_unrounded*power(10::numeric,v_scale))/power(10::numeric,v_scale);
  WHEN 'floor' THEN NEW.proposed_amount:=floor(v_unrounded*power(10::numeric,v_scale))/power(10::numeric,v_scale);
  ELSE RAISE EXCEPTION 'The approved financial policy has an unsupported rounding method.';
 END CASE;
 NEW.breakdown:=COALESCE(NEW.breakdown,'{}'::jsonb)||jsonb_build_object(
  'unrounded_amount',v_unrounded,
  'rounding',jsonb_build_object('scale',v_scale,'method',v_method,'rounded_amount',NEW.proposed_amount)
 );
 RETURN NEW;
END $$;
ALTER FUNCTION private.apply_attendance_financial_rounding() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.apply_attendance_financial_rounding() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_impact_rounding
 BEFORE INSERT ON public.attendance_financial_impacts
 FOR EACH ROW EXECUTE FUNCTION private.apply_attendance_financial_rounding();

