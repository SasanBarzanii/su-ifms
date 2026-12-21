-- Board-controlled, effective-dated Attendance financial policies.
-- Classification values and all monetary rules are user-defined; no financial values are seeded.
INSERT INTO public.permissions(module,action,description) VALUES
 ('attendance','manage_financial_classifications','Create employee financial classification values and assignments'),
 ('attendance','approve_financial_classifications','Approve employee financial classification values and assignments'),
 ('attendance','manage_financial_policies','Create Board-controlled Attendance financial policy versions'),
 ('attendance','approve_financial_policies','Approve Board-controlled Attendance financial policy versions'),
 ('attendance','calculate_financial_impacts','Calculate proposed Attendance financial impacts from approved calculations'),
 ('attendance','approve_financial_impacts','Approve or reject proposed Attendance financial impacts'),
 ('attendance','use_payroll_base','Use an explicitly supplied Payroll base in Attendance financial calculations'),
 ('attendance','manage_financial_events','Record additional approved Attendance financial events'),
 ('attendance','approve_financial_events','Approve or reject additional Attendance financial events')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.attendance_financial_classification_values(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 classification_type text NOT NULL CHECK(length(btrim(classification_type)) BETWEEN 1 AND 100),
 classification_code text NOT NULL CHECK(length(btrim(classification_code)) BETWEEN 1 AND 80),
 label text NOT NULL CHECK(length(btrim(label)) BETWEEN 1 AND 200),
 label_ku text CHECK(label_ku IS NULL OR length(label_ku)<=200),
 label_ar text CHECK(label_ar IS NULL OR length(label_ar)<=200),
 description text CHECK(description IS NULL OR length(description)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(classification_type,classification_code)
);
CREATE TABLE public.attendance_financial_classification_value_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 classification_value_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_classification_values(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE public.attendance_employee_financial_classifications(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 classification_value_id uuid NOT NULL REFERENCES public.attendance_financial_classification_values(id) ON DELETE RESTRICT,
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 assignment_reason text CHECK(assignment_reason IS NULL OR length(assignment_reason)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX attendance_employee_financial_classifications_lookup_idx
 ON public.attendance_employee_financial_classifications(employee_id,effective_from,effective_to);
CREATE TABLE public.attendance_employee_financial_classification_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 assignment_id uuid NOT NULL UNIQUE REFERENCES public.attendance_employee_financial_classifications(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.attendance_financial_policy_versions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 policy_code text NOT NULL CHECK(length(btrim(policy_code)) BETWEEN 1 AND 80),
 version integer NOT NULL CHECK(version>0),
 classification_value_id uuid NOT NULL REFERENCES public.attendance_financial_classification_values(id) ON DELETE RESTRICT,
 name text NOT NULL CHECK(length(btrim(name)) BETWEEN 1 AND 200),
 name_ku text CHECK(name_ku IS NULL OR length(name_ku)<=200),
 name_ar text CHECK(name_ar IS NULL OR length(name_ar)<=200),
 description text CHECK(description IS NULL OR length(description)<=2000),
 effective_from date NOT NULL,
 effective_to date CHECK(effective_to IS NULL OR effective_to>=effective_from),
 policy_priority integer CHECK(policy_priority IS NULL OR policy_priority>=0),
 rules jsonb NOT NULL CHECK(jsonb_typeof(rules)='object'),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(policy_code,version)
);
CREATE INDEX attendance_financial_policy_value_period_idx ON public.attendance_financial_policy_versions(classification_value_id,effective_from,effective_to);
CREATE TABLE public.attendance_financial_policy_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 policy_version_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_policy_versions(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.attendance_financial_other_events(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 calculation_run_id uuid NOT NULL REFERENCES public.attendance_calculation_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 attendance_date date NOT NULL,
 event_code text NOT NULL CHECK(event_code ~ '^[a-z][a-z0-9_]{1,79}
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 calculation_run_id uuid NOT NULL REFERENCES public.attendance_calculation_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 attendance_date date NOT NULL,
 event_type text NOT NULL CHECK(length(btrim(event_type)) BETWEEN 1 AND 100),
 classification_value_id uuid REFERENCES public.attendance_financial_classification_values(id) ON DELETE RESTRICT,
 policy_version_id uuid REFERENCES public.attendance_financial_policy_versions(id) ON DELETE RESTRICT,
 rule_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(rule_snapshot)='object'),
 quantity numeric(18,6) CHECK(quantity IS NULL OR quantity>=0),
 quantity_unit text,
 base_reference text,
 base_amount numeric(24,6),
 proposed_amount numeric(24,6),
 currency_code varchar(3) REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 impact_status text NOT NULL CHECK(impact_status IN('calculated','needs_configuration','ambiguous_policy','awaiting_payroll_base','needs_review','no_impact')),
 breakdown jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(breakdown)='object'),
 reason text CHECK(reason IS NULL OR length(reason)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(calculation_run_id,event_type)
);
CREATE INDEX attendance_financial_impacts_employee_date_idx ON public.attendance_financial_impacts(employee_id,attendance_date DESC);
CREATE TABLE public.attendance_financial_impact_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 impact_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_impacts(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY[
  'attendance_financial_classification_values','attendance_financial_classification_value_decisions',
  'attendance_employee_financial_classifications','attendance_employee_financial_classification_decisions',
  'attendance_financial_policy_versions','attendance_financial_policy_decisions',
  'attendance_financial_impacts','attendance_financial_impact_decisions'
 ] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated,service_role',t);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON public.attendance_financial_classification_values,public.attendance_financial_classification_value_decisions,
 public.attendance_employee_financial_classifications,public.attendance_employee_financial_classification_decisions,
 public.attendance_financial_policy_versions,public.attendance_financial_policy_decisions,
 public.attendance_financial_impact_decisions TO authenticated;
GRANT SELECT ON public.attendance_financial_impacts TO authenticated;

CREATE POLICY attendance_financial_classification_values_select ON public.attendance_financial_classification_values
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_classification_values_insert ON public.attendance_financial_classification_values
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_classifications') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_financial_classification_value_decisions_select ON public.attendance_financial_classification_value_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_classification_value_decisions_insert ON public.attendance_financial_classification_value_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_classifications') AND decided_by=auth.uid());
CREATE POLICY attendance_employee_financial_classifications_select ON public.attendance_employee_financial_classifications
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_employee_financial_classifications_insert ON public.attendance_employee_financial_classifications
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_classifications') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_employee_financial_classification_decisions_select ON public.attendance_employee_financial_classification_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_employee_financial_classification_decisions_insert ON public.attendance_employee_financial_classification_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_classifications') AND decided_by=auth.uid());
CREATE POLICY attendance_financial_policy_versions_select ON public.attendance_financial_policy_versions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_policy_versions_insert ON public.attendance_financial_policy_versions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_policies') AND created_by=auth.uid());
CREATE POLICY attendance_financial_policy_decisions_select ON public.attendance_financial_policy_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_policy_decisions_insert ON public.attendance_financial_policy_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_policies') AND decided_by=auth.uid());
CREATE POLICY attendance_financial_impacts_select ON public.attendance_financial_impacts
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_impact_decisions_select ON public.attendance_financial_impact_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_impact_decisions_insert ON public.attendance_financial_impact_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_impacts') AND public.has_permission('hr','view') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_formula_node(p_node jsonb,p_depth integer DEFAULT 0)
RETURNS void LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_op text; v_child jsonb; v_args jsonb;
BEGIN
 IF p_depth>10 OR jsonb_typeof(p_node) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Formula nodes must be JSON objects with a maximum nesting depth of ten.'; END IF;
 IF p_node ? 'const' THEN
  IF (SELECT count(*) FROM jsonb_object_keys(p_node))<>1 OR jsonb_typeof(p_node->'const')<>'number' THEN RAISE EXCEPTION 'Formula constants must contain one numeric const field.'; END IF;
  RETURN;
 END IF;
 IF p_node ? 'var' THEN
  IF (SELECT count(*) FROM jsonb_object_keys(p_node))<>1 OR jsonb_typeof(p_node->'var') IS DISTINCT FROM 'string' OR p_node->>'var' NOT IN('quantity','base_amount','rate','percentage','fixed_amount') THEN RAISE EXCEPTION 'Formula variable is not supported.'; END IF;
  RETURN;
 END IF;
 v_op:=p_node->>'op';v_args:=p_node->'args';
 IF jsonb_typeof(p_node->'op') IS DISTINCT FROM 'string' OR (SELECT count(*) FROM jsonb_object_keys(p_node))<>2 OR v_op NOT IN('add','subtract','multiply','divide','min','max')
  OR jsonb_typeof(v_args)<>'array' OR jsonb_array_length(v_args)<2 OR jsonb_array_length(v_args)>8 THEN
  RAISE EXCEPTION 'Formula operation or argument list is invalid.';
 END IF;
 IF v_op IN('subtract','divide') AND jsonb_array_length(v_args)<>2 THEN RAISE EXCEPTION 'Subtract and divide formulas require exactly two arguments.'; END IF;
 FOR v_child IN SELECT value FROM jsonb_array_elements(v_args) LOOP
  PERFORM private.validate_attendance_formula_node(v_child,p_depth+1);
 END LOOP;
END $$;
ALTER FUNCTION private.validate_attendance_formula_node(jsonb,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_formula_node(jsonb,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.attendance_formula_uses_variable(p_node jsonb,p_variable text)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_child jsonb;
BEGIN
 IF p_node ? 'var' THEN RETURN p_node->>'var'=p_variable; END IF;
 IF p_node ? 'args' THEN
  FOR v_child IN SELECT value FROM jsonb_array_elements(p_node->'args') LOOP
   IF private.attendance_formula_uses_variable(v_child,p_variable) THEN RETURN true; END IF;
  END LOOP;
 END IF;
 RETURN false;
END $$;
ALTER FUNCTION private.attendance_formula_uses_variable(jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.attendance_formula_uses_variable(jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.evaluate_attendance_formula_node(p_node jsonb,p_variables jsonb,p_depth integer DEFAULT 0)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_op text; v_args jsonb; v_values numeric[]:=ARRAY[]::numeric[]; v_child jsonb; v_value numeric; i integer;
BEGIN
 IF p_depth>10 THEN RAISE EXCEPTION 'Formula nesting limit exceeded.'; END IF;
 IF p_node ? 'const' THEN RETURN (p_node->>'const')::numeric; END IF;
 IF p_node ? 'var' THEN
  IF p_variables->>(p_node->>'var') IS NULL THEN RAISE EXCEPTION 'Formula variable % is unavailable.',p_node->>'var'; END IF;
  RETURN (p_variables->>(p_node->>'var'))::numeric;
 END IF;
 v_op:=p_node->>'op';v_args:=p_node->'args';
 FOR v_child IN SELECT value FROM jsonb_array_elements(v_args) LOOP
  v_values:=array_append(v_values,private.evaluate_attendance_formula_node(v_child,p_variables,p_depth+1));
 END LOOP;
 IF v_op='add' THEN SELECT sum(x) INTO v_value FROM unnest(v_values) x; RETURN v_value; END IF;
 IF v_op='multiply' THEN v_value:=1; FOR i IN 1..array_length(v_values,1) LOOP v_value:=v_value*v_values[i]; END LOOP; RETURN v_value; END IF;
 IF v_op='subtract' THEN RETURN v_values[1]-v_values[2]; END IF;
 IF v_op='divide' THEN IF v_values[2]=0 THEN RAISE EXCEPTION 'Formula division by zero is not permitted.'; END IF; RETURN v_values[1]/v_values[2]; END IF;
 IF v_op='min' THEN SELECT min(x) INTO v_value FROM unnest(v_values) x; RETURN v_value; END IF;
 IF v_op='max' THEN SELECT max(x) INTO v_value FROM unnest(v_values) x; RETURN v_value; END IF;
 RAISE EXCEPTION 'Formula operation is unsupported.';
END $$;
ALTER FUNCTION private.evaluate_attendance_formula_node(jsonb,jsonb,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.evaluate_attendance_formula_node(jsonb,jsonb,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_rule(p_rule jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE k text; v_method text; v_currency text;
BEGIN
 IF jsonb_typeof(p_rule) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Each financial event rule must be an object.'; END IF;
 FOREACH k IN ARRAY ARRAY['method','fixed_amount','currency_code','percentage','base_reference','rate','rate_unit','formula'] LOOP
  IF NOT(p_rule ? k) THEN RAISE EXCEPTION 'Financial event rule requires an explicit % field; use null until configured.',k; END IF;
 END LOOP;
 IF jsonb_typeof(p_rule->'method') NOT IN('string','null') OR jsonb_typeof(p_rule->'fixed_amount') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'currency_code') NOT IN('string','null') OR jsonb_typeof(p_rule->'percentage') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'base_reference') NOT IN('string','null') OR jsonb_typeof(p_rule->'rate') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'rate_unit') NOT IN('string','null') OR jsonb_typeof(p_rule->'formula') NOT IN('object','null') THEN
  RAISE EXCEPTION 'Financial event rule fields have invalid types.';
 END IF;
 v_method:=p_rule->>'method';v_currency:=p_rule->>'currency_code';
 IF v_method IS NULL THEN RETURN; END IF;
 IF v_method NOT IN('fixed_amount','percentage','rate_based','formula_based') THEN RAISE EXCEPTION 'Financial calculation method is unsupported.'; END IF;
 IF v_currency IS NULL OR NOT EXISTS(SELECT 1 FROM public.currencies WHERE currency_code=v_currency) THEN RAISE EXCEPTION 'Select a registered currency for the financial rule.'; END IF;
 IF v_method='fixed_amount' AND (jsonb_typeof(p_rule->'fixed_amount')<>'number' OR (p_rule->>'fixed_amount')::numeric<0
  OR NULLIF(btrim(p_rule->>'rate_unit'),'') IS NULL) THEN RAISE EXCEPTION 'Fixed amount rules require a nonnegative amount and an explicit quantity unit.'; END IF;
 IF v_method='percentage' AND (jsonb_typeof(p_rule->'percentage')<>'number' OR (p_rule->>'percentage')::numeric<0
  OR NULLIF(btrim(p_rule->>'base_reference'),'') IS NULL) THEN RAISE EXCEPTION 'Percentage rules require a nonnegative percentage and a configured base reference.'; END IF;
 IF v_method='rate_based' AND (jsonb_typeof(p_rule->'rate')<>'number' OR (p_rule->>'rate')::numeric<0
  OR NULLIF(btrim(p_rule->>'rate_unit'),'') IS NULL) THEN RAISE EXCEPTION 'Rate-based rules require a nonnegative rate and an explicit quantity unit.'; END IF;
 IF v_method='formula_based' THEN
  IF jsonb_typeof(p_rule->'formula') IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Formula-based rules require a structured formula.'; END IF;
  PERFORM private.validate_attendance_formula_node(p_rule->'formula',0);
  IF private.attendance_formula_uses_variable(p_rule->'formula','base_amount') AND NULLIF(btrim(p_rule->>'base_reference'),'') IS NULL THEN
   RAISE EXCEPTION 'A formula using base_amount requires an explicit base reference.';
  END IF;
 END IF;
END $$;
ALTER FUNCTION private.validate_attendance_financial_rule(jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_rule(jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_item jsonb; k text; v_next integer; v_value public.attendance_financial_classification_values%ROWTYPE; v_code text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_policies') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial policy management permission is required.' USING ERRCODE='42501';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(NEW.policy_code,0));
 SELECT COALESCE(max(version),0)+1 INTO v_next FROM public.attendance_financial_policy_versions WHERE policy_code=NEW.policy_code;
 NEW.version:=v_next;
 SELECT v.* INTO v_value FROM public.attendance_financial_classification_values v JOIN public.attendance_financial_classification_value_decisions d ON d.classification_value_id=v.id AND d.decision='approved' WHERE v.id=NEW.classification_value_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial policy must reference an approved employee classification value.'; END IF;
 IF jsonb_typeof(NEW.rules)<>'object' THEN RAISE EXCEPTION 'Financial policy rules must be a JSON object.'; END IF;
 FOREACH k IN ARRAY ARRAY['full_day_absence','partial_absence','lateness','early_departure'] LOOP
  IF jsonb_typeof(NEW.rules->k) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Financial policy requires a % rule object.',k; END IF;
  PERFORM private.validate_attendance_financial_rule(NEW.rules->k);
 END LOOP;
 IF jsonb_typeof(NEW.rules->'other_events') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'Financial policy requires an other_events array.'; END IF;
 FOR v_item IN SELECT value FROM jsonb_array_elements(NEW.rules->'other_events') LOOP
  v_code:=COALESCE(v_item->>'event_code','');
  IF jsonb_typeof(v_item) IS DISTINCT FROM 'object' OR length(v_code) NOT BETWEEN 2 AND 80 OR substring(v_code,1,1)<'a' OR substring(v_code,1,1)>'z' OR v_code<>lower(v_code) OR v_code ~ '[^a-z0-9_]' OR v_code IN('full_day_absence','partial_absence','lateness','early_departure') OR NULLIF(btrim(v_item->>'event_label'),'') IS NULL OR jsonb_typeof(v_item->'rule') IS DISTINCT FROM 'object' THEN
   RAISE EXCEPTION 'Each additional event requires a valid event code, label and rule object.';
  END IF;
  PERFORM private.validate_attendance_financial_rule(v_item->'rule');
 END LOOP;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(NEW.rules->'other_events') x(value) GROUP BY x.value->>'event_code' HAVING count(*)>1) THEN RAISE EXCEPTION 'Additional financial event codes must be unique within a policy version.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy() FROM PUBLIC,anon,authenticated,service_role;

REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_validate BEFORE INSERT ON public.attendance_financial_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_classification_value()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_classifications') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Financial classification management and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_classification_value() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_classification_value() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_value_validate BEFORE INSERT ON public.attendance_financial_classification_values
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_classification_value();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_classification_value_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_value public.attendance_financial_classification_values%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_classifications') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Financial classification approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_value FROM public.attendance_financial_classification_values WHERE id=NEW.classification_value_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial classification value was not found.'; END IF;
 IF v_value.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A classification value creator cannot approve their own value.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_classification_value_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_classification_value_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_value_decision_validate BEFORE INSERT ON public.attendance_financial_classification_value_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_classification_value_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_employee_financial_classification()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE; v_value public.attendance_financial_classification_values%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_classifications') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Employee financial classification management and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Classification dates must fall within the employee employment period.';
 END IF;
 SELECT v.* INTO v_value FROM public.attendance_financial_classification_values v
 JOIN public.attendance_financial_classification_value_decisions d ON d.classification_value_id=v.id AND d.decision='approved'
 WHERE v.id=NEW.classification_value_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only approved financial classification values can be assigned.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_employee_financial_classification() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_employee_financial_classification() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_employee_financial_classification_validate BEFORE INSERT ON public.attendance_employee_financial_classifications
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_employee_financial_classification();

CREATE OR REPLACE FUNCTION private.validate_attendance_employee_financial_classification_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_employee_financial_classifications%ROWTYPE; v_type text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_classifications') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Employee classification approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_assignment FROM public.attendance_employee_financial_classifications WHERE id=NEW.assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Employee classification assignment was not found.'; END IF;
 IF v_assignment.created_by=NEW.decided_by THEN RAISE EXCEPTION 'An assignment creator cannot approve their own employee classification.'; END IF;
 IF NEW.decision='approved' THEN
  SELECT classification_type INTO v_type FROM public.attendance_financial_classification_values WHERE id=v_assignment.classification_value_id;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_assignment.employee_id::text||':'||v_type,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_employee_financial_classifications a
   JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   JOIN public.attendance_financial_classification_values v ON v.id=a.classification_value_id
   WHERE a.id<>v_assignment.id AND a.employee_id=v_assignment.employee_id AND v.classification_type=v_type
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'An employee cannot have overlapping approved values for the same classification type.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_employee_financial_classification_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_employee_financial_classification_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_employee_financial_classification_decision_validate BEFORE INSERT ON public.attendance_employee_financial_classification_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_employee_financial_classification_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy public.attendance_financial_policy_versions%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_policies') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial policy approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_policy FROM public.attendance_financial_policy_versions WHERE id=NEW.policy_version_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial policy version was not found.'; END IF;
 IF v_policy.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial policy creator cannot approve their own policy.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_policy.classification_value_id::text,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_financial_policy_versions p
   JOIN public.attendance_financial_policy_decisions d ON d.policy_version_id=p.id AND d.decision='approved'
   WHERE p.id<>v_policy.id AND p.classification_value_id=v_policy.classification_value_id
    AND p.effective_from<=COALESCE(v_policy.effective_to,'infinity'::date)
    AND COALESCE(p.effective_to,'infinity'::date)>=v_policy.effective_from
  ) THEN RAISE EXCEPTION 'An approved financial policy already covers this classification value and effective period.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_decision_validate BEFORE INSERT ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_other_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $
DECLARE v_run public.attendance_calculation_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_events') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Additional Attendance financial event management and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT r.* INTO v_run FROM public.attendance_calculation_runs r
 JOIN public.attendance_calculation_decisions d ON d.calculation_run_id=r.id AND d.decision='approved'
 WHERE r.id=NEW.calculation_run_id;
 IF NOT FOUND OR v_run.employee_id<>NEW.employee_id OR v_run.attendance_date<>NEW.attendance_date THEN
  RAISE EXCEPTION 'Additional financial events must reference the same employee and date as an approved Attendance calculation.';
 END IF;
 RETURN NEW;
END $;
ALTER FUNCTION private.validate_attendance_financial_other_event() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_other_event() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_other_event_validate BEFORE INSERT ON public.attendance_financial_other_events
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_other_event();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_other_event_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $
DECLARE v_event public.attendance_financial_other_events%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_events') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Additional Attendance financial event approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_event FROM public.attendance_financial_other_events WHERE id=NEW.other_event_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Additional financial event was not found.'; END IF;
 IF v_event.created_by=NEW.decided_by THEN RAISE EXCEPTION 'An additional financial event creator cannot approve their own event.'; END IF;
 RETURN NEW;
END $;
ALTER FUNCTION private.validate_attendance_financial_other_event_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_other_event_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_other_event_decision_validate BEFORE INSERT ON public.attendance_financial_other_event_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_other_event_decision();
CREATE TRIGGER attendance_financial_other_events_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_other_events
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_other_event_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_other_event_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_other_events_audit AFTER INSERT ON public.attendance_financial_other_events
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_other_event_decisions_audit AFTER INSERT ON public.attendance_financial_other_event_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_impact_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_impact public.attendance_financial_impacts%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_impacts') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial impact approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_impact FROM public.attendance_financial_impacts WHERE id=NEW.impact_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial impact was not found.'; END IF;
 IF v_impact.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial impact creator cannot approve their own impact.'; END IF;
 IF NEW.decision='approved' AND v_impact.impact_status<>'calculated' THEN RAISE EXCEPTION 'Only a fully calculated financial impact can be approved.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_impact_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_impact_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_impact_decision_validate BEFORE INSERT ON public.attendance_financial_impact_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_impact_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_financial_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance financial policy and impact history is append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_financial_history_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_financial_history_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_values_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_classification_values
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_classification_value_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_classification_value_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_employee_financial_classifications_append_only BEFORE UPDATE OR DELETE ON public.attendance_employee_financial_classifications
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_employee_financial_classification_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_employee_financial_classification_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_policy_versions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_policy_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_impacts_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_impacts
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_impact_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_impact_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();

CREATE TRIGGER attendance_financial_classification_values_audit AFTER INSERT ON public.attendance_financial_classification_values FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_classification_value_decisions_audit AFTER INSERT ON public.attendance_financial_classification_value_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_employee_financial_classifications_audit AFTER INSERT ON public.attendance_employee_financial_classifications FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_employee_financial_classification_decisions_audit AFTER INSERT ON public.attendance_employee_financial_classification_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_policy_versions_audit AFTER INSERT ON public.attendance_financial_policy_versions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_policy_decisions_audit AFTER INSERT ON public.attendance_financial_policy_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_impacts_audit AFTER INSERT ON public.attendance_financial_impacts FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_impact_decisions_audit AFTER INSERT ON public.attendance_financial_impact_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE OR REPLACE FUNCTION public.attendance_calculate_financial_impacts(
 p_calculation_run_id uuid,p_base_amount numeric DEFAULT NULL,p_base_reference text DEFAULT NULL,p_base_currency_code varchar(3) DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_run public.attendance_calculation_runs%ROWTYPE; v_event_types text[]:=ARRAY[]::text[]; v_custom_events text[]:=ARRAY[]::text[]; v_event text;
 v_quantity numeric; v_unit text; v_class_count integer; v_policy_count integer; v_class_id uuid; v_policy public.attendance_financial_policy_versions%ROWTYPE;
 v_rule jsonb; v_rules jsonb; v_method text; v_status text; v_reason text; v_amount numeric; v_currency varchar(3);
 v_vars jsonb; v_result jsonb:='[]'::jsonb; v_existing public.attendance_financial_impacts%ROWTYPE; v_impact_id uuid;
 v_policy_candidates uuid[]; v_event_index integer; v_expected integer; v_observed integer; v_scope text;
 v_top_priority integer; v_null_priority_count integer; v_top_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate_financial_impacts') OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial impact calculation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_calculation_run_id IS NULL THEN RAISE EXCEPTION 'An approved Attendance calculation run is required.'; END IF;
 IF p_base_amount IS NOT NULL AND (p_base_amount<0 OR NOT public.has_permission('attendance','use_payroll_base')) THEN
  RAISE EXCEPTION 'A Payroll base can only be supplied by an explicitly permissioned integration.' USING ERRCODE='42501';
 END IF;
 SELECT r.* INTO v_run FROM public.attendance_calculation_runs r
 JOIN public.attendance_calculation_decisions d ON d.calculation_run_id=r.id AND d.decision='approved'
 WHERE r.id=p_calculation_run_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an independently approved Attendance calculation can generate financial impacts.'; END IF;
 IF v_run.classification='full_day_absence' THEN v_event_types:=ARRAY['full_day_absence'];
 ELSIF v_run.classification='partial_absence' THEN v_event_types:=ARRAY['partial_absence'];
 ELSIF v_run.classification='late' THEN v_event_types:=ARRAY['lateness'];
 ELSIF v_run.classification='early_departure' THEN v_event_types:=ARRAY['early_departure'];
 ELSIF v_run.classification='late_and_early_departure' THEN v_event_types:=ARRAY['lateness','early_departure'];
 ELSE v_event_types:=ARRAY[]::text[]; END IF;
 SELECT COALESCE(array_agg(e.event_code ORDER BY e.created_at),'{}'::text[]) INTO v_custom_events
 FROM public.attendance_financial_other_events e
 JOIN public.attendance_financial_other_event_decisions ed ON ed.other_event_id=e.id AND ed.decision='approved'
 WHERE e.calculation_run_id=p_calculation_run_id;
 v_event_types:=v_event_types||v_custom_events;
 IF cardinality(v_event_types)=0 THEN RETURN jsonb_build_array(jsonb_build_object('status','no_impact','reason','No approved financial event is associated with this attendance calculation.')); END IF;
 SELECT count(*) INTO v_class_count FROM public.attendance_employee_financial_classifications a
 JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
 WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date);
 FOR v_event_index IN 1..cardinality(v_event_types) LOOP
  v_event:=v_event_types[v_event_index];v_method:=NULL;v_status:='needs_configuration';v_reason:='No approved employee financial classification or matching policy is configured.';v_amount:=NULL;v_currency:=NULL;v_policy.id:=NULL;v_class_id:=NULL;v_rule:='{}'::jsonb;v_quantity:=NULL;v_unit:=NULL;
  IF v_class_count=0 THEN
   v_status:='needs_configuration';
  ELSE
   SELECT count(*),(array_agg(a.classification_value_id))[1],max(p.policy_priority),count(*) FILTER(WHERE p.policy_priority IS NULL)
   INTO v_policy_count,v_class_id,v_top_priority,v_null_priority_count
   FROM public.attendance_employee_financial_classifications a
   JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
   JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
   WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
    AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date);
   IF v_policy_count>1 THEN
    SELECT count(*) INTO v_top_count FROM public.attendance_employee_financial_classifications a
    JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
    JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
    JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
    WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
     AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date)
     AND p.policy_priority=v_top_priority;
   END IF;
   IF v_policy_count>1 AND (v_null_priority_count>0 OR v_top_count<>1) THEN v_class_id:=NULL;v_status:='ambiguous_policy';v_reason:='More than one policy matches; set a unique explicit priority to resolve the overlap.';
   ELSIF v_policy_count=0 THEN v_status:='needs_configuration';
   ELSE
    SELECT p.* INTO v_policy FROM public.attendance_employee_financial_classifications a
    JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
    JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
    JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
    WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
     AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date)
     AND (v_policy_count=1 OR p.policy_priority=v_top_priority) LIMIT 1;
    v_class_id:=v_policy.classification_value_id;
    IF v_event IN('full_day_absence','partial_absence','lateness','early_departure') THEN v_rule:=v_policy.rules->v_event;
    ELSE SELECT x.value->'rule' INTO v_rule FROM jsonb_array_elements(v_policy.rules->'other_events') x(value) WHERE x.value->>'event_code'=v_event LIMIT 1; END IF;
    v_rule:=COALESCE(v_rule,'{}'::jsonb);v_method:=v_rule->>'method';v_currency:=v_rule->>'currency_code';
    IF v_method IS NULL THEN v_status:='needs_configuration';v_reason:='The matching approved financial policy has no configured rule for this event.';
    ELSE
     IF v_event NOT IN('full_day_absence','partial_absence','lateness','early_departure') THEN
      SELECT e.quantity,e.quantity_unit INTO v_quantity,v_unit FROM public.attendance_financial_other_events e
      JOIN public.attendance_financial_other_event_decisions ed ON ed.other_event_id=e.id AND ed.decision='approved'
      WHERE e.calculation_run_id=p_calculation_run_id AND e.event_code=v_event;
     ELSIF v_event='full_day_absence' THEN v_quantity:=1;v_unit:='day';
     ELSIF v_event='partial_absence' THEN
      IF v_run.schedule_id IS NOT NULL THEN
       SELECT count(*) INTO v_expected FROM public.attendance_work_schedules s
       CROSS JOIN LATERAL jsonb_array_elements(s.weekly_pattern) wd(value)
       CROSS JOIN LATERAL jsonb_array_elements(wd.value->'shifts') sh(value)
       WHERE s.id=v_run.schedule_id AND (wd.value->>'weekday')::integer=extract(isodow FROM v_run.attendance_date)::integer;
       v_observed:=jsonb_array_length(v_run.source_sessions);v_quantity:=greatest(0,v_expected-v_observed);v_unit:='session';
      END IF;
     ELSIF v_event='lateness' THEN v_quantity:=COALESCE((v_run.metrics->>'lateness_minutes')::numeric,0);v_unit:='minute';
     ELSIF v_event='early_departure' THEN v_quantity:=COALESCE((v_run.metrics->>'early_departure_minutes')::numeric,0);v_unit:='minute'; END IF;
     IF v_quantity IS NULL THEN v_status:='needs_review';v_reason:='The attendance calculation does not contain a complete quantity for this financial event.';
     ELSIF v_method IN('fixed_amount','rate_based') AND v_rule->>'rate_unit' IS DISTINCT FROM v_unit THEN
      v_status:='needs_configuration';v_reason:='The configured financial rule unit does not match the attendance event quantity.';
     ELSIF v_method='fixed_amount' THEN
      v_amount:=(v_rule->>'fixed_amount')::numeric*v_quantity;v_status:='calculated';v_reason:='Fixed amount multiplied by the approved attendance event quantity.';
     ELSIF v_method='rate_based' THEN
      v_amount:=(v_rule->>'rate')::numeric*v_quantity;v_status:='calculated';v_reason:='Configured rate multiplied by the approved attendance event quantity.';
     ELSIF v_method='percentage' THEN
      IF p_base_amount IS NULL THEN v_status:='awaiting_payroll_base';v_reason:='The configured percentage requires a matching Payroll base reference and amount.';
      ELSIF p_base_reference IS DISTINCT FROM v_rule->>'base_reference' OR p_base_currency_code IS DISTINCT FROM v_currency THEN
       v_status:='needs_review';v_reason:='The supplied Payroll base reference or currency does not match the approved policy.';
      ELSE v_amount:=p_base_amount*(v_rule->>'percentage')::numeric/100;v_status:='calculated';v_reason:='Configured percentage applied to the matching externally supplied Payroll base.'; END IF;
     ELSIF v_method='formula_based' THEN
      IF private.attendance_formula_uses_variable(v_rule->'formula','base_amount') AND p_base_amount IS NULL THEN
       v_status:='awaiting_payroll_base';v_reason:='The configured formula requires an external Payroll base.';
      ELSIF (private.attendance_formula_uses_variable(v_rule->'formula','rate') AND jsonb_typeof(v_rule->'rate') IS DISTINCT FROM 'number')
       OR (private.attendance_formula_uses_variable(v_rule->'formula','percentage') AND jsonb_typeof(v_rule->'percentage') IS DISTINCT FROM 'number')
       OR (private.attendance_formula_uses_variable(v_rule->'formula','fixed_amount') AND jsonb_typeof(v_rule->'fixed_amount') IS DISTINCT FROM 'number') THEN
       v_status:='needs_configuration';v_reason:='The configured formula references a rule input that has not been set.';
      ELSIF private.attendance_formula_uses_variable(v_rule->'formula','base_amount') AND (p_base_reference IS DISTINCT FROM v_rule->>'base_reference' OR p_base_currency_code IS DISTINCT FROM v_currency) THEN
       v_status:='needs_review';v_reason:='The supplied Payroll base does not match the approved formula reference or currency.';
      ELSE
       v_vars:=jsonb_build_object('quantity',v_quantity,'base_amount',p_base_amount,'rate',v_rule->'rate','percentage',v_rule->'percentage','fixed_amount',v_rule->'fixed_amount');
       BEGIN v_amount:=private.evaluate_attendance_formula_node(v_rule->'formula',v_vars,0);
       EXCEPTION WHEN others THEN v_amount:=NULL;v_status:='needs_review';v_reason:='The approved formula could not be evaluated with the available inputs.'; END;
       IF v_status='needs_review' THEN NULL;
       ELSIF v_amount<0 THEN v_status:='needs_review';v_reason:='Formula result is negative and requires policy review.';
       ELSE v_status:='calculated';v_reason:='The approved structured formula was evaluated using the recorded event inputs.'; END IF;
      END IF;
     END IF;
    END IF;
   END IF;
  END IF;
  SELECT * INTO v_existing FROM public.attendance_financial_impacts WHERE calculation_run_id=p_calculation_run_id AND event_type=v_event;
  IF FOUND THEN v_impact_id:=v_existing.id;v_status:=v_existing.impact_status;v_amount:=v_existing.proposed_amount;v_currency:=v_existing.currency_code;v_reason:=v_existing.reason;
  ELSE
   INSERT INTO public.attendance_financial_impacts(calculation_run_id,employee_id,attendance_date,event_type,classification_value_id,policy_version_id,rule_snapshot,quantity,quantity_unit,base_reference,base_amount,proposed_amount,currency_code,impact_status,breakdown,reason,created_by)
   VALUES(p_calculation_run_id,v_run.employee_id,v_run.attendance_date,v_event,v_class_id,v_policy.id,v_rule,v_quantity,v_unit,
    CASE WHEN v_rule ? 'base_reference' THEN v_rule->>'base_reference' ELSE NULL END,
    CASE WHEN p_base_amount IS NOT NULL THEN p_base_amount ELSE NULL END,
    v_amount,v_currency,v_status,jsonb_build_object('method',v_method,'quantity',v_quantity,'quantity_unit',v_unit,'rule',v_rule),v_reason,auth.uid())
   RETURNING id INTO v_impact_id;
  END IF;
  v_result:=v_result||jsonb_build_array(jsonb_build_object('id',v_impact_id,'event_type',v_event,'status',v_status,'amount',v_amount,'currency_code',v_currency,'reason',v_reason));
 END LOOP;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) TO authenticated;
 AND event_code NOT IN('full_day_absence','partial_absence','lateness','early_departure')),
 quantity numeric(18,6) NOT NULL CHECK(quantity>=0),
 quantity_unit text NOT NULL CHECK(length(btrim(quantity_unit)) BETWEEN 1 AND 50),
 event_reason text NOT NULL CHECK(length(btrim(event_reason)) BETWEEN 1 AND 2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(calculation_run_id,event_code)
);
CREATE TABLE public.attendance_financial_other_event_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 other_event_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_other_events(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.attendance_financial_other_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_financial_other_events FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_financial_other_event_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_financial_other_event_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.attendance_financial_other_events,public.attendance_financial_other_event_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.attendance_financial_other_events,public.attendance_financial_other_event_decisions TO authenticated;
CREATE POLICY attendance_financial_other_events_select ON public.attendance_financial_other_events
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_other_events_insert ON public.attendance_financial_other_events
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_events') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_financial_other_event_decisions_select ON public.attendance_financial_other_event_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_other_event_decisions_insert ON public.attendance_financial_other_event_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_events') AND decided_by=auth.uid());

CREATE TABLE public.attendance_financial_impacts(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 calculation_run_id uuid NOT NULL REFERENCES public.attendance_calculation_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 attendance_date date NOT NULL,
 event_type text NOT NULL CHECK(length(btrim(event_type)) BETWEEN 1 AND 100),
 classification_value_id uuid REFERENCES public.attendance_financial_classification_values(id) ON DELETE RESTRICT,
 policy_version_id uuid REFERENCES public.attendance_financial_policy_versions(id) ON DELETE RESTRICT,
 rule_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(rule_snapshot)='object'),
 quantity numeric(18,6) CHECK(quantity IS NULL OR quantity>=0),
 quantity_unit text,
 base_reference text,
 base_amount numeric(24,6),
 proposed_amount numeric(24,6),
 currency_code varchar(3) REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 impact_status text NOT NULL CHECK(impact_status IN('calculated','needs_configuration','ambiguous_policy','awaiting_payroll_base','needs_review','no_impact')),
 breakdown jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(breakdown)='object'),
 reason text CHECK(reason IS NULL OR length(reason)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(calculation_run_id,event_type)
);
CREATE INDEX attendance_financial_impacts_employee_date_idx ON public.attendance_financial_impacts(employee_id,attendance_date DESC);
CREATE TABLE public.attendance_financial_impact_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 impact_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_impacts(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY[
  'attendance_financial_classification_values','attendance_financial_classification_value_decisions',
  'attendance_employee_financial_classifications','attendance_employee_financial_classification_decisions',
  'attendance_financial_policy_versions','attendance_financial_policy_decisions',
  'attendance_financial_impacts','attendance_financial_impact_decisions'
 ] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated,service_role',t);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON public.attendance_financial_classification_values,public.attendance_financial_classification_value_decisions,
 public.attendance_employee_financial_classifications,public.attendance_employee_financial_classification_decisions,
 public.attendance_financial_policy_versions,public.attendance_financial_policy_decisions,
 public.attendance_financial_impact_decisions TO authenticated;
GRANT SELECT ON public.attendance_financial_impacts TO authenticated;

CREATE POLICY attendance_financial_classification_values_select ON public.attendance_financial_classification_values
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_classification_values_insert ON public.attendance_financial_classification_values
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_classifications') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_financial_classification_value_decisions_select ON public.attendance_financial_classification_value_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_classification_value_decisions_insert ON public.attendance_financial_classification_value_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_classifications') AND decided_by=auth.uid());
CREATE POLICY attendance_employee_financial_classifications_select ON public.attendance_employee_financial_classifications
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_employee_financial_classifications_insert ON public.attendance_employee_financial_classifications
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_classifications') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_employee_financial_classification_decisions_select ON public.attendance_employee_financial_classification_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_employee_financial_classification_decisions_insert ON public.attendance_employee_financial_classification_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_classifications') AND decided_by=auth.uid());
CREATE POLICY attendance_financial_policy_versions_select ON public.attendance_financial_policy_versions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_policy_versions_insert ON public.attendance_financial_policy_versions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_policies') AND created_by=auth.uid());
CREATE POLICY attendance_financial_policy_decisions_select ON public.attendance_financial_policy_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_policy_decisions_insert ON public.attendance_financial_policy_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_policies') AND decided_by=auth.uid());
CREATE POLICY attendance_financial_impacts_select ON public.attendance_financial_impacts
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_impact_decisions_select ON public.attendance_financial_impact_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_impact_decisions_insert ON public.attendance_financial_impact_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_impacts') AND public.has_permission('hr','view') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_formula_node(p_node jsonb,p_depth integer DEFAULT 0)
RETURNS void LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_op text; v_child jsonb; v_args jsonb;
BEGIN
 IF p_depth>10 OR jsonb_typeof(p_node) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Formula nodes must be JSON objects with a maximum nesting depth of ten.'; END IF;
 IF p_node ? 'const' THEN
  IF (SELECT count(*) FROM jsonb_object_keys(p_node))<>1 OR jsonb_typeof(p_node->'const')<>'number' THEN RAISE EXCEPTION 'Formula constants must contain one numeric const field.'; END IF;
  RETURN;
 END IF;
 IF p_node ? 'var' THEN
  IF (SELECT count(*) FROM jsonb_object_keys(p_node))<>1 OR jsonb_typeof(p_node->'var') IS DISTINCT FROM 'string' OR p_node->>'var' NOT IN('quantity','base_amount','rate','percentage','fixed_amount') THEN RAISE EXCEPTION 'Formula variable is not supported.'; END IF;
  RETURN;
 END IF;
 v_op:=p_node->>'op';v_args:=p_node->'args';
 IF jsonb_typeof(p_node->'op') IS DISTINCT FROM 'string' OR (SELECT count(*) FROM jsonb_object_keys(p_node))<>2 OR v_op NOT IN('add','subtract','multiply','divide','min','max')
  OR jsonb_typeof(v_args)<>'array' OR jsonb_array_length(v_args)<2 OR jsonb_array_length(v_args)>8 THEN
  RAISE EXCEPTION 'Formula operation or argument list is invalid.';
 END IF;
 IF v_op IN('subtract','divide') AND jsonb_array_length(v_args)<>2 THEN RAISE EXCEPTION 'Subtract and divide formulas require exactly two arguments.'; END IF;
 FOR v_child IN SELECT value FROM jsonb_array_elements(v_args) LOOP
  PERFORM private.validate_attendance_formula_node(v_child,p_depth+1);
 END LOOP;
END $$;
ALTER FUNCTION private.validate_attendance_formula_node(jsonb,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_formula_node(jsonb,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.attendance_formula_uses_variable(p_node jsonb,p_variable text)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_child jsonb;
BEGIN
 IF p_node ? 'var' THEN RETURN p_node->>'var'=p_variable; END IF;
 IF p_node ? 'args' THEN
  FOR v_child IN SELECT value FROM jsonb_array_elements(p_node->'args') LOOP
   IF private.attendance_formula_uses_variable(v_child,p_variable) THEN RETURN true; END IF;
  END LOOP;
 END IF;
 RETURN false;
END $$;
ALTER FUNCTION private.attendance_formula_uses_variable(jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.attendance_formula_uses_variable(jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.evaluate_attendance_formula_node(p_node jsonb,p_variables jsonb,p_depth integer DEFAULT 0)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_op text; v_args jsonb; v_values numeric[]:=ARRAY[]::numeric[]; v_child jsonb; v_value numeric; i integer;
BEGIN
 IF p_depth>10 THEN RAISE EXCEPTION 'Formula nesting limit exceeded.'; END IF;
 IF p_node ? 'const' THEN RETURN (p_node->>'const')::numeric; END IF;
 IF p_node ? 'var' THEN
  IF p_variables->>(p_node->>'var') IS NULL THEN RAISE EXCEPTION 'Formula variable % is unavailable.',p_node->>'var'; END IF;
  RETURN (p_variables->>(p_node->>'var'))::numeric;
 END IF;
 v_op:=p_node->>'op';v_args:=p_node->'args';
 FOR v_child IN SELECT value FROM jsonb_array_elements(v_args) LOOP
  v_values:=array_append(v_values,private.evaluate_attendance_formula_node(v_child,p_variables,p_depth+1));
 END LOOP;
 IF v_op='add' THEN SELECT sum(x) INTO v_value FROM unnest(v_values) x; RETURN v_value; END IF;
 IF v_op='multiply' THEN v_value:=1; FOR i IN 1..array_length(v_values,1) LOOP v_value:=v_value*v_values[i]; END LOOP; RETURN v_value; END IF;
 IF v_op='subtract' THEN RETURN v_values[1]-v_values[2]; END IF;
 IF v_op='divide' THEN IF v_values[2]=0 THEN RAISE EXCEPTION 'Formula division by zero is not permitted.'; END IF; RETURN v_values[1]/v_values[2]; END IF;
 IF v_op='min' THEN SELECT min(x) INTO v_value FROM unnest(v_values) x; RETURN v_value; END IF;
 IF v_op='max' THEN SELECT max(x) INTO v_value FROM unnest(v_values) x; RETURN v_value; END IF;
 RAISE EXCEPTION 'Formula operation is unsupported.';
END $$;
ALTER FUNCTION private.evaluate_attendance_formula_node(jsonb,jsonb,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.evaluate_attendance_formula_node(jsonb,jsonb,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_rule(p_rule jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE k text; v_method text; v_currency text;
BEGIN
 IF jsonb_typeof(p_rule) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Each financial event rule must be an object.'; END IF;
 FOREACH k IN ARRAY ARRAY['method','fixed_amount','currency_code','percentage','base_reference','rate','rate_unit','formula'] LOOP
  IF NOT(p_rule ? k) THEN RAISE EXCEPTION 'Financial event rule requires an explicit % field; use null until configured.',k; END IF;
 END LOOP;
 IF jsonb_typeof(p_rule->'method') NOT IN('string','null') OR jsonb_typeof(p_rule->'fixed_amount') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'currency_code') NOT IN('string','null') OR jsonb_typeof(p_rule->'percentage') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'base_reference') NOT IN('string','null') OR jsonb_typeof(p_rule->'rate') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'rate_unit') NOT IN('string','null') OR jsonb_typeof(p_rule->'formula') NOT IN('object','null') THEN
  RAISE EXCEPTION 'Financial event rule fields have invalid types.';
 END IF;
 v_method:=p_rule->>'method';v_currency:=p_rule->>'currency_code';
 IF v_method IS NULL THEN RETURN; END IF;
 IF v_method NOT IN('fixed_amount','percentage','rate_based','formula_based') THEN RAISE EXCEPTION 'Financial calculation method is unsupported.'; END IF;
 IF v_currency IS NULL OR NOT EXISTS(SELECT 1 FROM public.currencies WHERE currency_code=v_currency) THEN RAISE EXCEPTION 'Select a registered currency for the financial rule.'; END IF;
 IF v_method='fixed_amount' AND (jsonb_typeof(p_rule->'fixed_amount')<>'number' OR (p_rule->>'fixed_amount')::numeric<0
  OR NULLIF(btrim(p_rule->>'rate_unit'),'') IS NULL) THEN RAISE EXCEPTION 'Fixed amount rules require a nonnegative amount and an explicit quantity unit.'; END IF;
 IF v_method='percentage' AND (jsonb_typeof(p_rule->'percentage')<>'number' OR (p_rule->>'percentage')::numeric<0
  OR NULLIF(btrim(p_rule->>'base_reference'),'') IS NULL) THEN RAISE EXCEPTION 'Percentage rules require a nonnegative percentage and a configured base reference.'; END IF;
 IF v_method='rate_based' AND (jsonb_typeof(p_rule->'rate')<>'number' OR (p_rule->>'rate')::numeric<0
  OR NULLIF(btrim(p_rule->>'rate_unit'),'') IS NULL) THEN RAISE EXCEPTION 'Rate-based rules require a nonnegative rate and an explicit quantity unit.'; END IF;
 IF v_method='formula_based' THEN
  IF jsonb_typeof(p_rule->'formula') IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Formula-based rules require a structured formula.'; END IF;
  PERFORM private.validate_attendance_formula_node(p_rule->'formula',0);
  IF private.attendance_formula_uses_variable(p_rule->'formula','base_amount') AND NULLIF(btrim(p_rule->>'base_reference'),'') IS NULL THEN
   RAISE EXCEPTION 'A formula using base_amount requires an explicit base reference.';
  END IF;
 END IF;
END $$;
ALTER FUNCTION private.validate_attendance_financial_rule(jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_rule(jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_item jsonb; k text; v_next integer; v_value public.attendance_financial_classification_values%ROWTYPE;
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
  IF jsonb_typeof(v_item) IS DISTINCT FROM 'object' OR NULLIF(btrim(v_item->>'event_code'),'') IS NULL OR jsonb_typeof(v_item->'rule') IS DISTINCT FROM 'object' THEN
   RAISE EXCEPTION 'Each additional event requires an event_code and rule object.';
  END IF;
  PERFORM private.validate_attendance_financial_rule(v_item->'rule');
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_validate BEFORE INSERT ON public.attendance_financial_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_classification_value()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_classifications') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Financial classification management and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_classification_value() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_classification_value() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_value_validate BEFORE INSERT ON public.attendance_financial_classification_values
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_classification_value();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_classification_value_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_value public.attendance_financial_classification_values%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_classifications') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Financial classification approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_value FROM public.attendance_financial_classification_values WHERE id=NEW.classification_value_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial classification value was not found.'; END IF;
 IF v_value.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A classification value creator cannot approve their own value.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_classification_value_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_classification_value_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_value_decision_validate BEFORE INSERT ON public.attendance_financial_classification_value_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_classification_value_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_employee_financial_classification()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE; v_value public.attendance_financial_classification_values%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_classifications') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Employee financial classification management and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Classification dates must fall within the employee employment period.';
 END IF;
 SELECT v.* INTO v_value FROM public.attendance_financial_classification_values v
 JOIN public.attendance_financial_classification_value_decisions d ON d.classification_value_id=v.id AND d.decision='approved'
 WHERE v.id=NEW.classification_value_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only approved financial classification values can be assigned.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_employee_financial_classification() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_employee_financial_classification() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_employee_financial_classification_validate BEFORE INSERT ON public.attendance_employee_financial_classifications
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_employee_financial_classification();

CREATE OR REPLACE FUNCTION private.validate_attendance_employee_financial_classification_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_employee_financial_classifications%ROWTYPE; v_type text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_classifications') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Employee classification approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_assignment FROM public.attendance_employee_financial_classifications WHERE id=NEW.assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Employee classification assignment was not found.'; END IF;
 IF v_assignment.created_by=NEW.decided_by THEN RAISE EXCEPTION 'An assignment creator cannot approve their own employee classification.'; END IF;
 IF NEW.decision='approved' THEN
  SELECT classification_type INTO v_type FROM public.attendance_financial_classification_values WHERE id=v_assignment.classification_value_id;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_assignment.employee_id::text||':'||v_type,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_employee_financial_classifications a
   JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   JOIN public.attendance_financial_classification_values v ON v.id=a.classification_value_id
   WHERE a.id<>v_assignment.id AND a.employee_id=v_assignment.employee_id AND v.classification_type=v_type
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'An employee cannot have overlapping approved values for the same classification type.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_employee_financial_classification_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_employee_financial_classification_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_employee_financial_classification_decision_validate BEFORE INSERT ON public.attendance_employee_financial_classification_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_employee_financial_classification_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy public.attendance_financial_policy_versions%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_policies') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial policy approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_policy FROM public.attendance_financial_policy_versions WHERE id=NEW.policy_version_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial policy version was not found.'; END IF;
 IF v_policy.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial policy creator cannot approve their own policy.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_policy.classification_value_id::text,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_financial_policy_versions p
   JOIN public.attendance_financial_policy_decisions d ON d.policy_version_id=p.id AND d.decision='approved'
   WHERE p.id<>v_policy.id AND p.classification_value_id=v_policy.classification_value_id
    AND p.effective_from<=COALESCE(v_policy.effective_to,'infinity'::date)
    AND COALESCE(p.effective_to,'infinity'::date)>=v_policy.effective_from
  ) THEN RAISE EXCEPTION 'An approved financial policy already covers this classification value and effective period.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_decision_validate BEFORE INSERT ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_impact_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_impact public.attendance_financial_impacts%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_impacts') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial impact approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_impact FROM public.attendance_financial_impacts WHERE id=NEW.impact_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial impact was not found.'; END IF;
 IF v_impact.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial impact creator cannot approve their own impact.'; END IF;
 IF NEW.decision='approved' AND v_impact.impact_status<>'calculated' THEN RAISE EXCEPTION 'Only a fully calculated financial impact can be approved.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_impact_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_impact_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_impact_decision_validate BEFORE INSERT ON public.attendance_financial_impact_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_impact_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_financial_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance financial policy and impact history is append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_financial_history_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_financial_history_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_values_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_classification_values
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_classification_value_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_classification_value_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_employee_financial_classifications_append_only BEFORE UPDATE OR DELETE ON public.attendance_employee_financial_classifications
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_employee_financial_classification_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_employee_financial_classification_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_policy_versions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_policy_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_impacts_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_impacts
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_impact_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_impact_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();

CREATE TRIGGER attendance_financial_classification_values_audit AFTER INSERT ON public.attendance_financial_classification_values FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_classification_value_decisions_audit AFTER INSERT ON public.attendance_financial_classification_value_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_employee_financial_classifications_audit AFTER INSERT ON public.attendance_employee_financial_classifications FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_employee_financial_classification_decisions_audit AFTER INSERT ON public.attendance_employee_financial_classification_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_policy_versions_audit AFTER INSERT ON public.attendance_financial_policy_versions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_policy_decisions_audit AFTER INSERT ON public.attendance_financial_policy_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_impacts_audit AFTER INSERT ON public.attendance_financial_impacts FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_impact_decisions_audit AFTER INSERT ON public.attendance_financial_impact_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE OR REPLACE FUNCTION public.attendance_calculate_financial_impacts(
 p_calculation_run_id uuid,p_base_amount numeric DEFAULT NULL,p_base_reference text DEFAULT NULL,p_base_currency_code varchar(3) DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_run public.attendance_calculation_runs%ROWTYPE; v_event_types text[]:=ARRAY[]::text[]; v_event text;
 v_quantity numeric; v_unit text; v_class_count integer; v_policy_count integer; v_class_id uuid; v_policy public.attendance_financial_policy_versions%ROWTYPE;
 v_rule jsonb; v_rules jsonb; v_method text; v_status text; v_reason text; v_amount numeric; v_currency varchar(3);
 v_vars jsonb; v_result jsonb:='[]'::jsonb; v_existing public.attendance_financial_impacts%ROWTYPE; v_impact_id uuid;
 v_policy_candidates uuid[]; v_event_index integer; v_expected integer; v_observed integer; v_scope text;
 v_top_priority integer; v_null_priority_count integer; v_top_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate_financial_impacts') OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial impact calculation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_calculation_run_id IS NULL THEN RAISE EXCEPTION 'An approved Attendance calculation run is required.'; END IF;
 IF p_base_amount IS NOT NULL AND (p_base_amount<0 OR NOT public.has_permission('attendance','use_payroll_base')) THEN
  RAISE EXCEPTION 'A Payroll base can only be supplied by an explicitly permissioned integration.' USING ERRCODE='42501';
 END IF;
 SELECT r.* INTO v_run FROM public.attendance_calculation_runs r
 JOIN public.attendance_calculation_decisions d ON d.calculation_run_id=r.id AND d.decision='approved'
 WHERE r.id=p_calculation_run_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an independently approved Attendance calculation can generate financial impacts.'; END IF;
 IF v_run.classification='full_day_absence' THEN v_event_types:=ARRAY['full_day_absence'];
 ELSIF v_run.classification='partial_absence' THEN v_event_types:=ARRAY['partial_absence'];
 ELSIF v_run.classification='late' THEN v_event_types:=ARRAY['lateness'];
 ELSIF v_run.classification='early_departure' THEN v_event_types:=ARRAY['early_departure'];
 ELSIF v_run.classification='late_and_early_departure' THEN v_event_types:=ARRAY['lateness','early_departure'];
 ELSE RETURN jsonb_build_array(jsonb_build_object('status','no_impact','reason','The approved attendance classification does not create a financial event.')); END IF;
 SELECT count(*) INTO v_class_count FROM public.attendance_employee_financial_classifications a
 JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
 WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date);
 FOR v_event_index IN 1..cardinality(v_event_types) LOOP
  v_event:=v_event_types[v_event_index];v_method:=NULL;v_status:='needs_configuration';v_reason:='No approved employee financial classification or matching policy is configured.';v_amount:=NULL;v_currency:=NULL;v_policy.id:=NULL;v_class_id:=NULL;v_rule:='{}'::jsonb;v_quantity:=NULL;v_unit:=NULL;
  IF v_class_count=0 THEN
   v_status:='needs_configuration';
  ELSE
   SELECT count(*),(array_agg(a.classification_value_id))[1],max(p.policy_priority),count(*) FILTER(WHERE p.policy_priority IS NULL)
   INTO v_policy_count,v_class_id,v_top_priority,v_null_priority_count
   FROM public.attendance_employee_financial_classifications a
   JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
   JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
   WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
    AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date);
   IF v_policy_count>1 THEN
    SELECT count(*) INTO v_top_count FROM public.attendance_employee_financial_classifications a
    JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
    JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
    JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
    WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
     AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date)
     AND p.policy_priority=v_top_priority;
   END IF;
   IF v_policy_count>1 AND (v_null_priority_count>0 OR v_top_count<>1) THEN v_class_id:=NULL;v_status:='ambiguous_policy';v_reason:='More than one policy matches; set a unique explicit priority to resolve the overlap.';
   ELSIF v_policy_count=0 THEN v_status:='needs_configuration';
   ELSE
    SELECT p.* INTO v_policy FROM public.attendance_employee_financial_classifications a
    JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
    JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
    JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
    WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
     AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date)
     AND (v_policy_count=1 OR p.policy_priority=v_top_priority) LIMIT 1;
    v_class_id:=v_policy.classification_value_id;
    v_rule:=v_policy.rules->v_event;v_method:=v_rule->>'method';v_currency:=v_rule->>'currency_code';
    IF v_method IS NULL THEN v_status:='needs_configuration';v_reason:='The matching approved financial policy has no configured rule for this event.';
    ELSE
     IF v_event='full_day_absence' THEN v_quantity:=1;v_unit:='day';
     ELSIF v_event='partial_absence' THEN
      IF v_run.schedule_id IS NOT NULL THEN
       SELECT count(*) INTO v_expected FROM public.attendance_work_schedules s
       CROSS JOIN LATERAL jsonb_array_elements(s.weekly_pattern) wd(value)
       CROSS JOIN LATERAL jsonb_array_elements(wd.value->'shifts') sh(value)
       WHERE s.id=v_run.schedule_id AND (wd.value->>'weekday')::integer=extract(isodow FROM v_run.attendance_date)::integer;
       v_observed:=jsonb_array_length(v_run.source_sessions);v_quantity:=greatest(0,v_expected-v_observed);v_unit:='session';
      END IF;
     ELSIF v_event='lateness' THEN v_quantity:=COALESCE((v_run.metrics->>'lateness_minutes')::numeric,0);v_unit:='minute';
     ELSIF v_event='early_departure' THEN v_quantity:=COALESCE((v_run.metrics->>'early_departure_minutes')::numeric,0);v_unit:='minute'; END IF;
     IF v_quantity IS NULL THEN v_status:='needs_review';v_reason:='The attendance calculation does not contain a complete quantity for this financial event.';
     ELSIF v_method IN('fixed_amount','rate_based') AND v_rule->>'rate_unit' IS DISTINCT FROM v_unit THEN
      v_status:='needs_configuration';v_reason:='The configured financial rule unit does not match the attendance event quantity.';
     ELSIF v_method='fixed_amount' THEN
      v_amount:=(v_rule->>'fixed_amount')::numeric*v_quantity;v_status:='calculated';v_reason:='Fixed amount multiplied by the approved attendance event quantity.';
     ELSIF v_method='rate_based' THEN
      v_amount:=(v_rule->>'rate')::numeric*v_quantity;v_status:='calculated';v_reason:='Configured rate multiplied by the approved attendance event quantity.';
     ELSIF v_method='percentage' THEN
      IF p_base_amount IS NULL THEN v_status:='awaiting_payroll_base';v_reason:='The configured percentage requires a matching Payroll base reference and amount.';
      ELSIF p_base_reference IS DISTINCT FROM v_rule->>'base_reference' OR p_base_currency_code IS DISTINCT FROM v_currency THEN
       v_status:='needs_review';v_reason:='The supplied Payroll base reference or currency does not match the approved policy.';
      ELSE v_amount:=p_base_amount*(v_rule->>'percentage')::numeric/100;v_status:='calculated';v_reason:='Configured percentage applied to the matching externally supplied Payroll base.'; END IF;
     ELSIF v_method='formula_based' THEN
      IF private.attendance_formula_uses_variable(v_rule->'formula','base_amount') AND p_base_amount IS NULL THEN
       v_status:='awaiting_payroll_base';v_reason:='The configured formula requires an external Payroll base.';
      ELSIF (private.attendance_formula_uses_variable(v_rule->'formula','rate') AND jsonb_typeof(v_rule->'rate') IS DISTINCT FROM 'number')
       OR (private.attendance_formula_uses_variable(v_rule->'formula','percentage') AND jsonb_typeof(v_rule->'percentage') IS DISTINCT FROM 'number')
       OR (private.attendance_formula_uses_variable(v_rule->'formula','fixed_amount') AND jsonb_typeof(v_rule->'fixed_amount') IS DISTINCT FROM 'number') THEN
       v_status:='needs_configuration';v_reason:='The configured formula references a rule input that has not been set.';
      ELSIF private.attendance_formula_uses_variable(v_rule->'formula','base_amount') AND (p_base_reference IS DISTINCT FROM v_rule->>'base_reference' OR p_base_currency_code IS DISTINCT FROM v_currency) THEN
       v_status:='needs_review';v_reason:='The supplied Payroll base does not match the approved formula reference or currency.';
      ELSE
       v_vars:=jsonb_build_object('quantity',v_quantity,'base_amount',p_base_amount,'rate',v_rule->'rate','percentage',v_rule->'percentage','fixed_amount',v_rule->'fixed_amount');
       BEGIN v_amount:=private.evaluate_attendance_formula_node(v_rule->'formula',v_vars,0);
       EXCEPTION WHEN others THEN v_amount:=NULL;v_status:='needs_review';v_reason:='The approved formula could not be evaluated with the available inputs.'; END;
       IF v_status='needs_review' THEN NULL;
       ELSIF v_amount<0 THEN v_status:='needs_review';v_reason:='Formula result is negative and requires policy review.';
       ELSE v_status:='calculated';v_reason:='The approved structured formula was evaluated using the recorded event inputs.'; END IF;
      END IF;
     END IF;
    END IF;
   END IF;
  END IF;
  SELECT * INTO v_existing FROM public.attendance_financial_impacts WHERE calculation_run_id=p_calculation_run_id AND event_type=v_event;
  IF FOUND THEN v_impact_id:=v_existing.id;v_status:=v_existing.impact_status;v_amount:=v_existing.proposed_amount;v_currency:=v_existing.currency_code;v_reason:=v_existing.reason;
  ELSE
   INSERT INTO public.attendance_financial_impacts(calculation_run_id,employee_id,attendance_date,event_type,classification_value_id,policy_version_id,rule_snapshot,quantity,quantity_unit,base_reference,base_amount,proposed_amount,currency_code,impact_status,breakdown,reason,created_by)
   VALUES(p_calculation_run_id,v_run.employee_id,v_run.attendance_date,v_event,v_class_id,v_policy.id,v_rule,v_quantity,v_unit,
    CASE WHEN v_rule ? 'base_reference' THEN v_rule->>'base_reference' ELSE NULL END,
    CASE WHEN p_base_amount IS NOT NULL THEN p_base_amount ELSE NULL END,
    v_amount,v_currency,v_status,jsonb_build_object('method',v_method,'quantity',v_quantity,'quantity_unit',v_unit,'rule',v_rule),v_reason,auth.uid())
   RETURNING id INTO v_impact_id;
  END IF;
  v_result:=v_result||jsonb_build_array(jsonb_build_object('id',v_impact_id,'event_type',v_event,'status',v_status,'amount',v_amount,'currency_code',v_currency,'reason',v_reason));
 END LOOP;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) TO authenticated;
 OR v_item->>'event_code' IN('full_day_absence','partial_absence','lateness','early_departure') OR NULLIF(btrim(v_item->>'event_label'),'') IS NULL OR jsonb_typeof(v_item->'rule') IS DISTINCT FROM 'object' THEN
   RAISE EXCEPTION 'Each additional event requires an event_code and rule object.';
  END IF;
  PERFORM private.validate_attendance_financial_rule(v_item->'rule');
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_validate BEFORE INSERT ON public.attendance_financial_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_classification_value()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_classifications') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Financial classification management and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_classification_value() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_classification_value() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_value_validate BEFORE INSERT ON public.attendance_financial_classification_values
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_classification_value();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_classification_value_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_value public.attendance_financial_classification_values%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_classifications') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Financial classification approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_value FROM public.attendance_financial_classification_values WHERE id=NEW.classification_value_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial classification value was not found.'; END IF;
 IF v_value.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A classification value creator cannot approve their own value.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_classification_value_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_classification_value_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_value_decision_validate BEFORE INSERT ON public.attendance_financial_classification_value_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_classification_value_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_employee_financial_classification()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE; v_value public.attendance_financial_classification_values%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_classifications') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Employee financial classification management and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Classification dates must fall within the employee employment period.';
 END IF;
 SELECT v.* INTO v_value FROM public.attendance_financial_classification_values v
 JOIN public.attendance_financial_classification_value_decisions d ON d.classification_value_id=v.id AND d.decision='approved'
 WHERE v.id=NEW.classification_value_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only approved financial classification values can be assigned.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_employee_financial_classification() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_employee_financial_classification() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_employee_financial_classification_validate BEFORE INSERT ON public.attendance_employee_financial_classifications
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_employee_financial_classification();

CREATE OR REPLACE FUNCTION private.validate_attendance_employee_financial_classification_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_employee_financial_classifications%ROWTYPE; v_type text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_classifications') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Employee classification approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_assignment FROM public.attendance_employee_financial_classifications WHERE id=NEW.assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Employee classification assignment was not found.'; END IF;
 IF v_assignment.created_by=NEW.decided_by THEN RAISE EXCEPTION 'An assignment creator cannot approve their own employee classification.'; END IF;
 IF NEW.decision='approved' THEN
  SELECT classification_type INTO v_type FROM public.attendance_financial_classification_values WHERE id=v_assignment.classification_value_id;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_assignment.employee_id::text||':'||v_type,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_employee_financial_classifications a
   JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   JOIN public.attendance_financial_classification_values v ON v.id=a.classification_value_id
   WHERE a.id<>v_assignment.id AND a.employee_id=v_assignment.employee_id AND v.classification_type=v_type
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'An employee cannot have overlapping approved values for the same classification type.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_employee_financial_classification_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_employee_financial_classification_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_employee_financial_classification_decision_validate BEFORE INSERT ON public.attendance_employee_financial_classification_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_employee_financial_classification_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy public.attendance_financial_policy_versions%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_policies') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial policy approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_policy FROM public.attendance_financial_policy_versions WHERE id=NEW.policy_version_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial policy version was not found.'; END IF;
 IF v_policy.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial policy creator cannot approve their own policy.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_policy.classification_value_id::text,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_financial_policy_versions p
   JOIN public.attendance_financial_policy_decisions d ON d.policy_version_id=p.id AND d.decision='approved'
   WHERE p.id<>v_policy.id AND p.classification_value_id=v_policy.classification_value_id
    AND p.effective_from<=COALESCE(v_policy.effective_to,'infinity'::date)
    AND COALESCE(p.effective_to,'infinity'::date)>=v_policy.effective_from
  ) THEN RAISE EXCEPTION 'An approved financial policy already covers this classification value and effective period.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_decision_validate BEFORE INSERT ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_other_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $
DECLARE v_run public.attendance_calculation_runs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_events') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Additional Attendance financial event management and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT r.* INTO v_run FROM public.attendance_calculation_runs r
 JOIN public.attendance_calculation_decisions d ON d.calculation_run_id=r.id AND d.decision='approved'
 WHERE r.id=NEW.calculation_run_id;
 IF NOT FOUND OR v_run.employee_id<>NEW.employee_id OR v_run.attendance_date<>NEW.attendance_date THEN
  RAISE EXCEPTION 'Additional financial events must reference the same employee and date as an approved Attendance calculation.';
 END IF;
 RETURN NEW;
END $;
ALTER FUNCTION private.validate_attendance_financial_other_event() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_other_event() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_other_event_validate BEFORE INSERT ON public.attendance_financial_other_events
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_other_event();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_other_event_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $
DECLARE v_event public.attendance_financial_other_events%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_events') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Additional Attendance financial event approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_event FROM public.attendance_financial_other_events WHERE id=NEW.other_event_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Additional financial event was not found.'; END IF;
 IF v_event.created_by=NEW.decided_by THEN RAISE EXCEPTION 'An additional financial event creator cannot approve their own event.'; END IF;
 RETURN NEW;
END $;
ALTER FUNCTION private.validate_attendance_financial_other_event_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_other_event_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_other_event_decision_validate BEFORE INSERT ON public.attendance_financial_other_event_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_other_event_decision();
CREATE TRIGGER attendance_financial_other_events_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_other_events
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_other_event_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_other_event_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_other_events_audit AFTER INSERT ON public.attendance_financial_other_events
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_other_event_decisions_audit AFTER INSERT ON public.attendance_financial_other_event_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_impact_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_impact public.attendance_financial_impacts%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_impacts') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial impact approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_impact FROM public.attendance_financial_impacts WHERE id=NEW.impact_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial impact was not found.'; END IF;
 IF v_impact.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial impact creator cannot approve their own impact.'; END IF;
 IF NEW.decision='approved' AND v_impact.impact_status<>'calculated' THEN RAISE EXCEPTION 'Only a fully calculated financial impact can be approved.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_impact_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_impact_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_impact_decision_validate BEFORE INSERT ON public.attendance_financial_impact_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_impact_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_financial_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance financial policy and impact history is append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_financial_history_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_financial_history_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_values_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_classification_values
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_classification_value_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_classification_value_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_employee_financial_classifications_append_only BEFORE UPDATE OR DELETE ON public.attendance_employee_financial_classifications
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_employee_financial_classification_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_employee_financial_classification_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_policy_versions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_policy_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_impacts_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_impacts
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_impact_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_impact_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();

CREATE TRIGGER attendance_financial_classification_values_audit AFTER INSERT ON public.attendance_financial_classification_values FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_classification_value_decisions_audit AFTER INSERT ON public.attendance_financial_classification_value_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_employee_financial_classifications_audit AFTER INSERT ON public.attendance_employee_financial_classifications FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_employee_financial_classification_decisions_audit AFTER INSERT ON public.attendance_employee_financial_classification_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_policy_versions_audit AFTER INSERT ON public.attendance_financial_policy_versions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_policy_decisions_audit AFTER INSERT ON public.attendance_financial_policy_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_impacts_audit AFTER INSERT ON public.attendance_financial_impacts FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_impact_decisions_audit AFTER INSERT ON public.attendance_financial_impact_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE OR REPLACE FUNCTION public.attendance_calculate_financial_impacts(
 p_calculation_run_id uuid,p_base_amount numeric DEFAULT NULL,p_base_reference text DEFAULT NULL,p_base_currency_code varchar(3) DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_run public.attendance_calculation_runs%ROWTYPE; v_event_types text[]:=ARRAY[]::text[]; v_custom_events text[]:=ARRAY[]::text[]; v_event text;
 v_quantity numeric; v_unit text; v_class_count integer; v_policy_count integer; v_class_id uuid; v_policy public.attendance_financial_policy_versions%ROWTYPE;
 v_rule jsonb; v_rules jsonb; v_method text; v_status text; v_reason text; v_amount numeric; v_currency varchar(3);
 v_vars jsonb; v_result jsonb:='[]'::jsonb; v_existing public.attendance_financial_impacts%ROWTYPE; v_impact_id uuid;
 v_policy_candidates uuid[]; v_event_index integer; v_expected integer; v_observed integer; v_scope text;
 v_top_priority integer; v_null_priority_count integer; v_top_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate_financial_impacts') OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial impact calculation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_calculation_run_id IS NULL THEN RAISE EXCEPTION 'An approved Attendance calculation run is required.'; END IF;
 IF p_base_amount IS NOT NULL AND (p_base_amount<0 OR NOT public.has_permission('attendance','use_payroll_base')) THEN
  RAISE EXCEPTION 'A Payroll base can only be supplied by an explicitly permissioned integration.' USING ERRCODE='42501';
 END IF;
 SELECT r.* INTO v_run FROM public.attendance_calculation_runs r
 JOIN public.attendance_calculation_decisions d ON d.calculation_run_id=r.id AND d.decision='approved'
 WHERE r.id=p_calculation_run_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an independently approved Attendance calculation can generate financial impacts.'; END IF;
 IF v_run.classification='full_day_absence' THEN v_event_types:=ARRAY['full_day_absence'];
 ELSIF v_run.classification='partial_absence' THEN v_event_types:=ARRAY['partial_absence'];
 ELSIF v_run.classification='late' THEN v_event_types:=ARRAY['lateness'];
 ELSIF v_run.classification='early_departure' THEN v_event_types:=ARRAY['early_departure'];
 ELSIF v_run.classification='late_and_early_departure' THEN v_event_types:=ARRAY['lateness','early_departure'];
 ELSE v_event_types:=ARRAY[]::text[]; END IF;
 SELECT COALESCE(array_agg(e.event_code ORDER BY e.created_at),'{}'::text[]) INTO v_custom_events
 FROM public.attendance_financial_other_events e
 JOIN public.attendance_financial_other_event_decisions ed ON ed.other_event_id=e.id AND ed.decision='approved'
 WHERE e.calculation_run_id=p_calculation_run_id;
 v_event_types:=v_event_types||v_custom_events;
 IF cardinality(v_event_types)=0 THEN RETURN jsonb_build_array(jsonb_build_object('status','no_impact','reason','No approved financial event is associated with this attendance calculation.')); END IF;
 SELECT count(*) INTO v_class_count FROM public.attendance_employee_financial_classifications a
 JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
 WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date);
 FOR v_event_index IN 1..cardinality(v_event_types) LOOP
  v_event:=v_event_types[v_event_index];v_method:=NULL;v_status:='needs_configuration';v_reason:='No approved employee financial classification or matching policy is configured.';v_amount:=NULL;v_currency:=NULL;v_policy.id:=NULL;v_class_id:=NULL;v_rule:='{}'::jsonb;v_quantity:=NULL;v_unit:=NULL;
  IF v_class_count=0 THEN
   v_status:='needs_configuration';
  ELSE
   SELECT count(*),(array_agg(a.classification_value_id))[1],max(p.policy_priority),count(*) FILTER(WHERE p.policy_priority IS NULL)
   INTO v_policy_count,v_class_id,v_top_priority,v_null_priority_count
   FROM public.attendance_employee_financial_classifications a
   JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
   JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
   WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
    AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date);
   IF v_policy_count>1 THEN
    SELECT count(*) INTO v_top_count FROM public.attendance_employee_financial_classifications a
    JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
    JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
    JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
    WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
     AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date)
     AND p.policy_priority=v_top_priority;
   END IF;
   IF v_policy_count>1 AND (v_null_priority_count>0 OR v_top_count<>1) THEN v_class_id:=NULL;v_status:='ambiguous_policy';v_reason:='More than one policy matches; set a unique explicit priority to resolve the overlap.';
   ELSIF v_policy_count=0 THEN v_status:='needs_configuration';
   ELSE
    SELECT p.* INTO v_policy FROM public.attendance_employee_financial_classifications a
    JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
    JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
    JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
    WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
     AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date)
     AND (v_policy_count=1 OR p.policy_priority=v_top_priority) LIMIT 1;
    v_class_id:=v_policy.classification_value_id;
    IF v_event IN('full_day_absence','partial_absence','lateness','early_departure') THEN v_rule:=v_policy.rules->v_event;
    ELSE SELECT x.value->'rule' INTO v_rule FROM jsonb_array_elements(v_policy.rules->'other_events') x(value) WHERE x.value->>'event_code'=v_event LIMIT 1; END IF;
    v_method:=v_rule->>'method';v_currency:=v_rule->>'currency_code';
    IF v_method IS NULL THEN v_status:='needs_configuration';v_reason:='The matching approved financial policy has no configured rule for this event.';
    ELSE
     IF v_event NOT IN('full_day_absence','partial_absence','lateness','early_departure') THEN
      SELECT e.quantity,e.quantity_unit INTO v_quantity,v_unit FROM public.attendance_financial_other_events e
      JOIN public.attendance_financial_other_event_decisions ed ON ed.other_event_id=e.id AND ed.decision='approved'
      WHERE e.calculation_run_id=p_calculation_run_id AND e.event_code=v_event;
     ELSIF v_event='full_day_absence' THEN v_quantity:=1;v_unit:='day';
     ELSIF v_event='partial_absence' THEN
      IF v_run.schedule_id IS NOT NULL THEN
       SELECT count(*) INTO v_expected FROM public.attendance_work_schedules s
       CROSS JOIN LATERAL jsonb_array_elements(s.weekly_pattern) wd(value)
       CROSS JOIN LATERAL jsonb_array_elements(wd.value->'shifts') sh(value)
       WHERE s.id=v_run.schedule_id AND (wd.value->>'weekday')::integer=extract(isodow FROM v_run.attendance_date)::integer;
       v_observed:=jsonb_array_length(v_run.source_sessions);v_quantity:=greatest(0,v_expected-v_observed);v_unit:='session';
      END IF;
     ELSIF v_event='lateness' THEN v_quantity:=COALESCE((v_run.metrics->>'lateness_minutes')::numeric,0);v_unit:='minute';
     ELSIF v_event='early_departure' THEN v_quantity:=COALESCE((v_run.metrics->>'early_departure_minutes')::numeric,0);v_unit:='minute'; END IF;
     IF v_quantity IS NULL THEN v_status:='needs_review';v_reason:='The attendance calculation does not contain a complete quantity for this financial event.';
     ELSIF v_method IN('fixed_amount','rate_based') AND v_rule->>'rate_unit' IS DISTINCT FROM v_unit THEN
      v_status:='needs_configuration';v_reason:='The configured financial rule unit does not match the attendance event quantity.';
     ELSIF v_method='fixed_amount' THEN
      v_amount:=(v_rule->>'fixed_amount')::numeric*v_quantity;v_status:='calculated';v_reason:='Fixed amount multiplied by the approved attendance event quantity.';
     ELSIF v_method='rate_based' THEN
      v_amount:=(v_rule->>'rate')::numeric*v_quantity;v_status:='calculated';v_reason:='Configured rate multiplied by the approved attendance event quantity.';
     ELSIF v_method='percentage' THEN
      IF p_base_amount IS NULL THEN v_status:='awaiting_payroll_base';v_reason:='The configured percentage requires a matching Payroll base reference and amount.';
      ELSIF p_base_reference IS DISTINCT FROM v_rule->>'base_reference' OR p_base_currency_code IS DISTINCT FROM v_currency THEN
       v_status:='needs_review';v_reason:='The supplied Payroll base reference or currency does not match the approved policy.';
      ELSE v_amount:=p_base_amount*(v_rule->>'percentage')::numeric/100;v_status:='calculated';v_reason:='Configured percentage applied to the matching externally supplied Payroll base.'; END IF;
     ELSIF v_method='formula_based' THEN
      IF private.attendance_formula_uses_variable(v_rule->'formula','base_amount') AND p_base_amount IS NULL THEN
       v_status:='awaiting_payroll_base';v_reason:='The configured formula requires an external Payroll base.';
      ELSIF (private.attendance_formula_uses_variable(v_rule->'formula','rate') AND jsonb_typeof(v_rule->'rate') IS DISTINCT FROM 'number')
       OR (private.attendance_formula_uses_variable(v_rule->'formula','percentage') AND jsonb_typeof(v_rule->'percentage') IS DISTINCT FROM 'number')
       OR (private.attendance_formula_uses_variable(v_rule->'formula','fixed_amount') AND jsonb_typeof(v_rule->'fixed_amount') IS DISTINCT FROM 'number') THEN
       v_status:='needs_configuration';v_reason:='The configured formula references a rule input that has not been set.';
      ELSIF private.attendance_formula_uses_variable(v_rule->'formula','base_amount') AND (p_base_reference IS DISTINCT FROM v_rule->>'base_reference' OR p_base_currency_code IS DISTINCT FROM v_currency) THEN
       v_status:='needs_review';v_reason:='The supplied Payroll base does not match the approved formula reference or currency.';
      ELSE
       v_vars:=jsonb_build_object('quantity',v_quantity,'base_amount',p_base_amount,'rate',v_rule->'rate','percentage',v_rule->'percentage','fixed_amount',v_rule->'fixed_amount');
       BEGIN v_amount:=private.evaluate_attendance_formula_node(v_rule->'formula',v_vars,0);
       EXCEPTION WHEN others THEN v_amount:=NULL;v_status:='needs_review';v_reason:='The approved formula could not be evaluated with the available inputs.'; END;
       IF v_status='needs_review' THEN NULL;
       ELSIF v_amount<0 THEN v_status:='needs_review';v_reason:='Formula result is negative and requires policy review.';
       ELSE v_status:='calculated';v_reason:='The approved structured formula was evaluated using the recorded event inputs.'; END IF;
      END IF;
     END IF;
    END IF;
   END IF;
  END IF;
  SELECT * INTO v_existing FROM public.attendance_financial_impacts WHERE calculation_run_id=p_calculation_run_id AND event_type=v_event;
  IF FOUND THEN v_impact_id:=v_existing.id;v_status:=v_existing.impact_status;v_amount:=v_existing.proposed_amount;v_currency:=v_existing.currency_code;v_reason:=v_existing.reason;
  ELSE
   INSERT INTO public.attendance_financial_impacts(calculation_run_id,employee_id,attendance_date,event_type,classification_value_id,policy_version_id,rule_snapshot,quantity,quantity_unit,base_reference,base_amount,proposed_amount,currency_code,impact_status,breakdown,reason,created_by)
   VALUES(p_calculation_run_id,v_run.employee_id,v_run.attendance_date,v_event,v_class_id,v_policy.id,v_rule,v_quantity,v_unit,
    CASE WHEN v_rule ? 'base_reference' THEN v_rule->>'base_reference' ELSE NULL END,
    CASE WHEN p_base_amount IS NOT NULL THEN p_base_amount ELSE NULL END,
    v_amount,v_currency,v_status,jsonb_build_object('method',v_method,'quantity',v_quantity,'quantity_unit',v_unit,'rule',v_rule),v_reason,auth.uid())
   RETURNING id INTO v_impact_id;
  END IF;
  v_result:=v_result||jsonb_build_array(jsonb_build_object('id',v_impact_id,'event_type',v_event,'status',v_status,'amount',v_amount,'currency_code',v_currency,'reason',v_reason));
 END LOOP;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) TO authenticated;
 AND event_code NOT IN('full_day_absence','partial_absence','lateness','early_departure')),
 quantity numeric(18,6) NOT NULL CHECK(quantity>=0),
 quantity_unit text NOT NULL CHECK(length(btrim(quantity_unit)) BETWEEN 1 AND 50),
 event_reason text NOT NULL CHECK(length(btrim(event_reason)) BETWEEN 1 AND 2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(calculation_run_id,event_code)
);
CREATE TABLE public.attendance_financial_other_event_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 other_event_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_other_events(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.attendance_financial_other_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_financial_other_events FORCE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_financial_other_event_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_financial_other_event_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.attendance_financial_other_events,public.attendance_financial_other_event_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.attendance_financial_other_events,public.attendance_financial_other_event_decisions TO authenticated;
CREATE POLICY attendance_financial_other_events_select ON public.attendance_financial_other_events
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_other_events_insert ON public.attendance_financial_other_events
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_events') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_financial_other_event_decisions_select ON public.attendance_financial_other_event_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_other_event_decisions_insert ON public.attendance_financial_other_event_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_events') AND decided_by=auth.uid());

CREATE TABLE public.attendance_financial_impacts(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 calculation_run_id uuid NOT NULL REFERENCES public.attendance_calculation_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 attendance_date date NOT NULL,
 event_type text NOT NULL CHECK(length(btrim(event_type)) BETWEEN 1 AND 100),
 classification_value_id uuid REFERENCES public.attendance_financial_classification_values(id) ON DELETE RESTRICT,
 policy_version_id uuid REFERENCES public.attendance_financial_policy_versions(id) ON DELETE RESTRICT,
 rule_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(rule_snapshot)='object'),
 quantity numeric(18,6) CHECK(quantity IS NULL OR quantity>=0),
 quantity_unit text,
 base_reference text,
 base_amount numeric(24,6),
 proposed_amount numeric(24,6),
 currency_code varchar(3) REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 impact_status text NOT NULL CHECK(impact_status IN('calculated','needs_configuration','ambiguous_policy','awaiting_payroll_base','needs_review','no_impact')),
 breakdown jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(breakdown)='object'),
 reason text CHECK(reason IS NULL OR length(reason)<=2000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(calculation_run_id,event_type)
);
CREATE INDEX attendance_financial_impacts_employee_date_idx ON public.attendance_financial_impacts(employee_id,attendance_date DESC);
CREATE TABLE public.attendance_financial_impact_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 impact_id uuid NOT NULL UNIQUE REFERENCES public.attendance_financial_impacts(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

DO $$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY[
  'attendance_financial_classification_values','attendance_financial_classification_value_decisions',
  'attendance_employee_financial_classifications','attendance_employee_financial_classification_decisions',
  'attendance_financial_policy_versions','attendance_financial_policy_decisions',
  'attendance_financial_impacts','attendance_financial_impact_decisions'
 ] LOOP
  EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated,service_role',t);
 END LOOP;
END $$;
GRANT SELECT,INSERT ON public.attendance_financial_classification_values,public.attendance_financial_classification_value_decisions,
 public.attendance_employee_financial_classifications,public.attendance_employee_financial_classification_decisions,
 public.attendance_financial_policy_versions,public.attendance_financial_policy_decisions,
 public.attendance_financial_impact_decisions TO authenticated;
GRANT SELECT ON public.attendance_financial_impacts TO authenticated;

CREATE POLICY attendance_financial_classification_values_select ON public.attendance_financial_classification_values
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_classification_values_insert ON public.attendance_financial_classification_values
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_classifications') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_financial_classification_value_decisions_select ON public.attendance_financial_classification_value_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_classification_value_decisions_insert ON public.attendance_financial_classification_value_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_classifications') AND decided_by=auth.uid());
CREATE POLICY attendance_employee_financial_classifications_select ON public.attendance_employee_financial_classifications
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_employee_financial_classifications_insert ON public.attendance_employee_financial_classifications
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_classifications') AND public.has_permission('hr','view') AND created_by=auth.uid());
CREATE POLICY attendance_employee_financial_classification_decisions_select ON public.attendance_employee_financial_classification_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_employee_financial_classification_decisions_insert ON public.attendance_employee_financial_classification_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_classifications') AND decided_by=auth.uid());
CREATE POLICY attendance_financial_policy_versions_select ON public.attendance_financial_policy_versions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_policy_versions_insert ON public.attendance_financial_policy_versions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','manage_financial_policies') AND created_by=auth.uid());
CREATE POLICY attendance_financial_policy_decisions_select ON public.attendance_financial_policy_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_policy_decisions_insert ON public.attendance_financial_policy_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_policies') AND decided_by=auth.uid());
CREATE POLICY attendance_financial_impacts_select ON public.attendance_financial_impacts
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view') AND public.has_permission('hr','view'));
CREATE POLICY attendance_financial_impact_decisions_select ON public.attendance_financial_impact_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_financial_impact_decisions_insert ON public.attendance_financial_impact_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_financial_impacts') AND public.has_permission('hr','view') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_attendance_formula_node(p_node jsonb,p_depth integer DEFAULT 0)
RETURNS void LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_op text; v_child jsonb; v_args jsonb;
BEGIN
 IF p_depth>10 OR jsonb_typeof(p_node) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Formula nodes must be JSON objects with a maximum nesting depth of ten.'; END IF;
 IF p_node ? 'const' THEN
  IF (SELECT count(*) FROM jsonb_object_keys(p_node))<>1 OR jsonb_typeof(p_node->'const')<>'number' THEN RAISE EXCEPTION 'Formula constants must contain one numeric const field.'; END IF;
  RETURN;
 END IF;
 IF p_node ? 'var' THEN
  IF (SELECT count(*) FROM jsonb_object_keys(p_node))<>1 OR jsonb_typeof(p_node->'var') IS DISTINCT FROM 'string' OR p_node->>'var' NOT IN('quantity','base_amount','rate','percentage','fixed_amount') THEN RAISE EXCEPTION 'Formula variable is not supported.'; END IF;
  RETURN;
 END IF;
 v_op:=p_node->>'op';v_args:=p_node->'args';
 IF jsonb_typeof(p_node->'op') IS DISTINCT FROM 'string' OR (SELECT count(*) FROM jsonb_object_keys(p_node))<>2 OR v_op NOT IN('add','subtract','multiply','divide','min','max')
  OR jsonb_typeof(v_args)<>'array' OR jsonb_array_length(v_args)<2 OR jsonb_array_length(v_args)>8 THEN
  RAISE EXCEPTION 'Formula operation or argument list is invalid.';
 END IF;
 IF v_op IN('subtract','divide') AND jsonb_array_length(v_args)<>2 THEN RAISE EXCEPTION 'Subtract and divide formulas require exactly two arguments.'; END IF;
 FOR v_child IN SELECT value FROM jsonb_array_elements(v_args) LOOP
  PERFORM private.validate_attendance_formula_node(v_child,p_depth+1);
 END LOOP;
END $$;
ALTER FUNCTION private.validate_attendance_formula_node(jsonb,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_formula_node(jsonb,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.attendance_formula_uses_variable(p_node jsonb,p_variable text)
RETURNS boolean LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_child jsonb;
BEGIN
 IF p_node ? 'var' THEN RETURN p_node->>'var'=p_variable; END IF;
 IF p_node ? 'args' THEN
  FOR v_child IN SELECT value FROM jsonb_array_elements(p_node->'args') LOOP
   IF private.attendance_formula_uses_variable(v_child,p_variable) THEN RETURN true; END IF;
  END LOOP;
 END IF;
 RETURN false;
END $$;
ALTER FUNCTION private.attendance_formula_uses_variable(jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.attendance_formula_uses_variable(jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.evaluate_attendance_formula_node(p_node jsonb,p_variables jsonb,p_depth integer DEFAULT 0)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_op text; v_args jsonb; v_values numeric[]:=ARRAY[]::numeric[]; v_child jsonb; v_value numeric; i integer;
BEGIN
 IF p_depth>10 THEN RAISE EXCEPTION 'Formula nesting limit exceeded.'; END IF;
 IF p_node ? 'const' THEN RETURN (p_node->>'const')::numeric; END IF;
 IF p_node ? 'var' THEN
  IF p_variables->>(p_node->>'var') IS NULL THEN RAISE EXCEPTION 'Formula variable % is unavailable.',p_node->>'var'; END IF;
  RETURN (p_variables->>(p_node->>'var'))::numeric;
 END IF;
 v_op:=p_node->>'op';v_args:=p_node->'args';
 FOR v_child IN SELECT value FROM jsonb_array_elements(v_args) LOOP
  v_values:=array_append(v_values,private.evaluate_attendance_formula_node(v_child,p_variables,p_depth+1));
 END LOOP;
 IF v_op='add' THEN SELECT sum(x) INTO v_value FROM unnest(v_values) x; RETURN v_value; END IF;
 IF v_op='multiply' THEN v_value:=1; FOR i IN 1..array_length(v_values,1) LOOP v_value:=v_value*v_values[i]; END LOOP; RETURN v_value; END IF;
 IF v_op='subtract' THEN RETURN v_values[1]-v_values[2]; END IF;
 IF v_op='divide' THEN IF v_values[2]=0 THEN RAISE EXCEPTION 'Formula division by zero is not permitted.'; END IF; RETURN v_values[1]/v_values[2]; END IF;
 IF v_op='min' THEN SELECT min(x) INTO v_value FROM unnest(v_values) x; RETURN v_value; END IF;
 IF v_op='max' THEN SELECT max(x) INTO v_value FROM unnest(v_values) x; RETURN v_value; END IF;
 RAISE EXCEPTION 'Formula operation is unsupported.';
END $$;
ALTER FUNCTION private.evaluate_attendance_formula_node(jsonb,jsonb,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.evaluate_attendance_formula_node(jsonb,jsonb,integer) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_rule(p_rule jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE k text; v_method text; v_currency text;
BEGIN
 IF jsonb_typeof(p_rule) IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Each financial event rule must be an object.'; END IF;
 FOREACH k IN ARRAY ARRAY['method','fixed_amount','currency_code','percentage','base_reference','rate','rate_unit','formula'] LOOP
  IF NOT(p_rule ? k) THEN RAISE EXCEPTION 'Financial event rule requires an explicit % field; use null until configured.',k; END IF;
 END LOOP;
 IF jsonb_typeof(p_rule->'method') NOT IN('string','null') OR jsonb_typeof(p_rule->'fixed_amount') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'currency_code') NOT IN('string','null') OR jsonb_typeof(p_rule->'percentage') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'base_reference') NOT IN('string','null') OR jsonb_typeof(p_rule->'rate') NOT IN('number','null')
  OR jsonb_typeof(p_rule->'rate_unit') NOT IN('string','null') OR jsonb_typeof(p_rule->'formula') NOT IN('object','null') THEN
  RAISE EXCEPTION 'Financial event rule fields have invalid types.';
 END IF;
 v_method:=p_rule->>'method';v_currency:=p_rule->>'currency_code';
 IF v_method IS NULL THEN RETURN; END IF;
 IF v_method NOT IN('fixed_amount','percentage','rate_based','formula_based') THEN RAISE EXCEPTION 'Financial calculation method is unsupported.'; END IF;
 IF v_currency IS NULL OR NOT EXISTS(SELECT 1 FROM public.currencies WHERE currency_code=v_currency) THEN RAISE EXCEPTION 'Select a registered currency for the financial rule.'; END IF;
 IF v_method='fixed_amount' AND (jsonb_typeof(p_rule->'fixed_amount')<>'number' OR (p_rule->>'fixed_amount')::numeric<0
  OR NULLIF(btrim(p_rule->>'rate_unit'),'') IS NULL) THEN RAISE EXCEPTION 'Fixed amount rules require a nonnegative amount and an explicit quantity unit.'; END IF;
 IF v_method='percentage' AND (jsonb_typeof(p_rule->'percentage')<>'number' OR (p_rule->>'percentage')::numeric<0
  OR NULLIF(btrim(p_rule->>'base_reference'),'') IS NULL) THEN RAISE EXCEPTION 'Percentage rules require a nonnegative percentage and a configured base reference.'; END IF;
 IF v_method='rate_based' AND (jsonb_typeof(p_rule->'rate')<>'number' OR (p_rule->>'rate')::numeric<0
  OR NULLIF(btrim(p_rule->>'rate_unit'),'') IS NULL) THEN RAISE EXCEPTION 'Rate-based rules require a nonnegative rate and an explicit quantity unit.'; END IF;
 IF v_method='formula_based' THEN
  IF jsonb_typeof(p_rule->'formula') IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'Formula-based rules require a structured formula.'; END IF;
  PERFORM private.validate_attendance_formula_node(p_rule->'formula',0);
  IF private.attendance_formula_uses_variable(p_rule->'formula','base_amount') AND NULLIF(btrim(p_rule->>'base_reference'),'') IS NULL THEN
   RAISE EXCEPTION 'A formula using base_amount requires an explicit base reference.';
  END IF;
 END IF;
END $$;
ALTER FUNCTION private.validate_attendance_financial_rule(jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_rule(jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_item jsonb; k text; v_next integer; v_value public.attendance_financial_classification_values%ROWTYPE;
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
  IF jsonb_typeof(v_item) IS DISTINCT FROM 'object' OR NULLIF(btrim(v_item->>'event_code'),'') IS NULL OR jsonb_typeof(v_item->'rule') IS DISTINCT FROM 'object' THEN
   RAISE EXCEPTION 'Each additional event requires an event_code and rule object.';
  END IF;
  PERFORM private.validate_attendance_financial_rule(v_item->'rule');
 END LOOP;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_validate BEFORE INSERT ON public.attendance_financial_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_classification_value()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_classifications') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Financial classification management and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_classification_value() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_classification_value() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_value_validate BEFORE INSERT ON public.attendance_financial_classification_values
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_classification_value();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_classification_value_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_value public.attendance_financial_classification_values%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_classifications') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Financial classification approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_value FROM public.attendance_financial_classification_values WHERE id=NEW.classification_value_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial classification value was not found.'; END IF;
 IF v_value.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A classification value creator cannot approve their own value.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_classification_value_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_classification_value_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_value_decision_validate BEFORE INSERT ON public.attendance_financial_classification_value_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_classification_value_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_employee_financial_classification()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_employee public.hr_employees%ROWTYPE; v_value public.attendance_financial_classification_values%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','manage_financial_classifications') OR NOT public.has_permission('hr','view') OR NEW.created_by<>auth.uid() THEN
  RAISE EXCEPTION 'Employee financial classification management and HR access are required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND OR v_employee.appointment_date>NEW.effective_from OR (v_employee.separation_date IS NOT NULL AND (NEW.effective_to IS NULL OR NEW.effective_to>v_employee.separation_date)) THEN
  RAISE EXCEPTION 'Classification dates must fall within the employee employment period.';
 END IF;
 SELECT v.* INTO v_value FROM public.attendance_financial_classification_values v
 JOIN public.attendance_financial_classification_value_decisions d ON d.classification_value_id=v.id AND d.decision='approved'
 WHERE v.id=NEW.classification_value_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only approved financial classification values can be assigned.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_employee_financial_classification() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_employee_financial_classification() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_employee_financial_classification_validate BEFORE INSERT ON public.attendance_employee_financial_classifications
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_employee_financial_classification();

CREATE OR REPLACE FUNCTION private.validate_attendance_employee_financial_classification_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_employee_financial_classifications%ROWTYPE; v_type text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_classifications') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Employee classification approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_assignment FROM public.attendance_employee_financial_classifications WHERE id=NEW.assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Employee classification assignment was not found.'; END IF;
 IF v_assignment.created_by=NEW.decided_by THEN RAISE EXCEPTION 'An assignment creator cannot approve their own employee classification.'; END IF;
 IF NEW.decision='approved' THEN
  SELECT classification_type INTO v_type FROM public.attendance_financial_classification_values WHERE id=v_assignment.classification_value_id;
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_assignment.employee_id::text||':'||v_type,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_employee_financial_classifications a
   JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   JOIN public.attendance_financial_classification_values v ON v.id=a.classification_value_id
   WHERE a.id<>v_assignment.id AND a.employee_id=v_assignment.employee_id AND v.classification_type=v_type
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'An employee cannot have overlapping approved values for the same classification type.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_employee_financial_classification_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_employee_financial_classification_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_employee_financial_classification_decision_validate BEFORE INSERT ON public.attendance_employee_financial_classification_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_employee_financial_classification_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_policy_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy public.attendance_financial_policy_versions%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_policies') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial policy approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_policy FROM public.attendance_financial_policy_versions WHERE id=NEW.policy_version_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial policy version was not found.'; END IF;
 IF v_policy.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial policy creator cannot approve their own policy.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_policy.classification_value_id::text,0));
  IF EXISTS(
   SELECT 1 FROM public.attendance_financial_policy_versions p
   JOIN public.attendance_financial_policy_decisions d ON d.policy_version_id=p.id AND d.decision='approved'
   WHERE p.id<>v_policy.id AND p.classification_value_id=v_policy.classification_value_id
    AND p.effective_from<=COALESCE(v_policy.effective_to,'infinity'::date)
    AND COALESCE(p.effective_to,'infinity'::date)>=v_policy.effective_from
  ) THEN RAISE EXCEPTION 'An approved financial policy already covers this classification value and effective period.'; END IF;
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_policy_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_policy_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_policy_decision_validate BEFORE INSERT ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_policy_decision();

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_impact_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_impact public.attendance_financial_impacts%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_impacts') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial impact approval permission is required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_impact FROM public.attendance_financial_impacts WHERE id=NEW.impact_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial impact was not found.'; END IF;
 IF v_impact.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial impact creator cannot approve their own impact.'; END IF;
 IF NEW.decision='approved' AND v_impact.impact_status<>'calculated' THEN RAISE EXCEPTION 'Only a fully calculated financial impact can be approved.'; END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_financial_impact_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_financial_impact_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_impact_decision_validate BEFORE INSERT ON public.attendance_financial_impact_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_financial_impact_decision();

CREATE OR REPLACE FUNCTION private.prevent_attendance_financial_history_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $$ BEGIN RAISE EXCEPTION 'Attendance financial policy and impact history is append-only.'; END $$;
ALTER FUNCTION private.prevent_attendance_financial_history_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_attendance_financial_history_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_financial_classification_values_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_classification_values
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_classification_value_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_classification_value_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_employee_financial_classifications_append_only BEFORE UPDATE OR DELETE ON public.attendance_employee_financial_classifications
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_employee_financial_classification_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_employee_financial_classification_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_policy_versions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_policy_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_policy_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_impacts_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_impacts
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();
CREATE TRIGGER attendance_financial_impact_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_financial_impact_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_financial_history_mutation();

CREATE TRIGGER attendance_financial_classification_values_audit AFTER INSERT ON public.attendance_financial_classification_values FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_classification_value_decisions_audit AFTER INSERT ON public.attendance_financial_classification_value_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_employee_financial_classifications_audit AFTER INSERT ON public.attendance_employee_financial_classifications FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_employee_financial_classification_decisions_audit AFTER INSERT ON public.attendance_employee_financial_classification_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_policy_versions_audit AFTER INSERT ON public.attendance_financial_policy_versions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_policy_decisions_audit AFTER INSERT ON public.attendance_financial_policy_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_impacts_audit AFTER INSERT ON public.attendance_financial_impacts FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();
CREATE TRIGGER attendance_financial_impact_decisions_audit AFTER INSERT ON public.attendance_financial_impact_decisions FOR EACH ROW EXECUTE FUNCTION private.audit_attendance_record();

CREATE OR REPLACE FUNCTION public.attendance_calculate_financial_impacts(
 p_calculation_run_id uuid,p_base_amount numeric DEFAULT NULL,p_base_reference text DEFAULT NULL,p_base_currency_code varchar(3) DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_run public.attendance_calculation_runs%ROWTYPE; v_event_types text[]:=ARRAY[]::text[]; v_event text;
 v_quantity numeric; v_unit text; v_class_count integer; v_policy_count integer; v_class_id uuid; v_policy public.attendance_financial_policy_versions%ROWTYPE;
 v_rule jsonb; v_rules jsonb; v_method text; v_status text; v_reason text; v_amount numeric; v_currency varchar(3);
 v_vars jsonb; v_result jsonb:='[]'::jsonb; v_existing public.attendance_financial_impacts%ROWTYPE; v_impact_id uuid;
 v_policy_candidates uuid[]; v_event_index integer; v_expected integer; v_observed integer; v_scope text;
 v_top_priority integer; v_null_priority_count integer; v_top_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','calculate_financial_impacts') OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial impact calculation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_calculation_run_id IS NULL THEN RAISE EXCEPTION 'An approved Attendance calculation run is required.'; END IF;
 IF p_base_amount IS NOT NULL AND (p_base_amount<0 OR NOT public.has_permission('attendance','use_payroll_base')) THEN
  RAISE EXCEPTION 'A Payroll base can only be supplied by an explicitly permissioned integration.' USING ERRCODE='42501';
 END IF;
 SELECT r.* INTO v_run FROM public.attendance_calculation_runs r
 JOIN public.attendance_calculation_decisions d ON d.calculation_run_id=r.id AND d.decision='approved'
 WHERE r.id=p_calculation_run_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an independently approved Attendance calculation can generate financial impacts.'; END IF;
 IF v_run.classification='full_day_absence' THEN v_event_types:=ARRAY['full_day_absence'];
 ELSIF v_run.classification='partial_absence' THEN v_event_types:=ARRAY['partial_absence'];
 ELSIF v_run.classification='late' THEN v_event_types:=ARRAY['lateness'];
 ELSIF v_run.classification='early_departure' THEN v_event_types:=ARRAY['early_departure'];
 ELSIF v_run.classification='late_and_early_departure' THEN v_event_types:=ARRAY['lateness','early_departure'];
 ELSE RETURN jsonb_build_array(jsonb_build_object('status','no_impact','reason','The approved attendance classification does not create a financial event.')); END IF;
 SELECT count(*) INTO v_class_count FROM public.attendance_employee_financial_classifications a
 JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
 WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date);
 FOR v_event_index IN 1..cardinality(v_event_types) LOOP
  v_event:=v_event_types[v_event_index];v_method:=NULL;v_status:='needs_configuration';v_reason:='No approved employee financial classification or matching policy is configured.';v_amount:=NULL;v_currency:=NULL;v_policy.id:=NULL;v_class_id:=NULL;v_rule:='{}'::jsonb;v_quantity:=NULL;v_unit:=NULL;
  IF v_class_count=0 THEN
   v_status:='needs_configuration';
  ELSE
   SELECT count(*),(array_agg(a.classification_value_id))[1],max(p.policy_priority),count(*) FILTER(WHERE p.policy_priority IS NULL)
   INTO v_policy_count,v_class_id,v_top_priority,v_null_priority_count
   FROM public.attendance_employee_financial_classifications a
   JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
   JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
   WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
    AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date);
   IF v_policy_count>1 THEN
    SELECT count(*) INTO v_top_count FROM public.attendance_employee_financial_classifications a
    JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
    JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
    JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
    WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
     AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date)
     AND p.policy_priority=v_top_priority;
   END IF;
   IF v_policy_count>1 AND (v_null_priority_count>0 OR v_top_count<>1) THEN v_class_id:=NULL;v_status:='ambiguous_policy';v_reason:='More than one policy matches; set a unique explicit priority to resolve the overlap.';
   ELSIF v_policy_count=0 THEN v_status:='needs_configuration';
   ELSE
    SELECT p.* INTO v_policy FROM public.attendance_employee_financial_classifications a
    JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
    JOIN public.attendance_financial_policy_versions p ON p.classification_value_id=a.classification_value_id
    JOIN public.attendance_financial_policy_decisions pd ON pd.policy_version_id=p.id AND pd.decision='approved'
    WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date)
     AND p.effective_from<=v_run.attendance_date AND (p.effective_to IS NULL OR p.effective_to>=v_run.attendance_date)
     AND (v_policy_count=1 OR p.policy_priority=v_top_priority) LIMIT 1;
    v_class_id:=v_policy.classification_value_id;
    v_rule:=v_policy.rules->v_event;v_method:=v_rule->>'method';v_currency:=v_rule->>'currency_code';
    IF v_method IS NULL THEN v_status:='needs_configuration';v_reason:='The matching approved financial policy has no configured rule for this event.';
    ELSE
     IF v_event='full_day_absence' THEN v_quantity:=1;v_unit:='day';
     ELSIF v_event='partial_absence' THEN
      IF v_run.schedule_id IS NOT NULL THEN
       SELECT count(*) INTO v_expected FROM public.attendance_work_schedules s
       CROSS JOIN LATERAL jsonb_array_elements(s.weekly_pattern) wd(value)
       CROSS JOIN LATERAL jsonb_array_elements(wd.value->'shifts') sh(value)
       WHERE s.id=v_run.schedule_id AND (wd.value->>'weekday')::integer=extract(isodow FROM v_run.attendance_date)::integer;
       v_observed:=jsonb_array_length(v_run.source_sessions);v_quantity:=greatest(0,v_expected-v_observed);v_unit:='session';
      END IF;
     ELSIF v_event='lateness' THEN v_quantity:=COALESCE((v_run.metrics->>'lateness_minutes')::numeric,0);v_unit:='minute';
     ELSIF v_event='early_departure' THEN v_quantity:=COALESCE((v_run.metrics->>'early_departure_minutes')::numeric,0);v_unit:='minute'; END IF;
     IF v_quantity IS NULL THEN v_status:='needs_review';v_reason:='The attendance calculation does not contain a complete quantity for this financial event.';
     ELSIF v_method IN('fixed_amount','rate_based') AND v_rule->>'rate_unit' IS DISTINCT FROM v_unit THEN
      v_status:='needs_configuration';v_reason:='The configured financial rule unit does not match the attendance event quantity.';
     ELSIF v_method='fixed_amount' THEN
      v_amount:=(v_rule->>'fixed_amount')::numeric*v_quantity;v_status:='calculated';v_reason:='Fixed amount multiplied by the approved attendance event quantity.';
     ELSIF v_method='rate_based' THEN
      v_amount:=(v_rule->>'rate')::numeric*v_quantity;v_status:='calculated';v_reason:='Configured rate multiplied by the approved attendance event quantity.';
     ELSIF v_method='percentage' THEN
      IF p_base_amount IS NULL THEN v_status:='awaiting_payroll_base';v_reason:='The configured percentage requires a matching Payroll base reference and amount.';
      ELSIF p_base_reference IS DISTINCT FROM v_rule->>'base_reference' OR p_base_currency_code IS DISTINCT FROM v_currency THEN
       v_status:='needs_review';v_reason:='The supplied Payroll base reference or currency does not match the approved policy.';
      ELSE v_amount:=p_base_amount*(v_rule->>'percentage')::numeric/100;v_status:='calculated';v_reason:='Configured percentage applied to the matching externally supplied Payroll base.'; END IF;
     ELSIF v_method='formula_based' THEN
      IF private.attendance_formula_uses_variable(v_rule->'formula','base_amount') AND p_base_amount IS NULL THEN
       v_status:='awaiting_payroll_base';v_reason:='The configured formula requires an external Payroll base.';
      ELSIF (private.attendance_formula_uses_variable(v_rule->'formula','rate') AND jsonb_typeof(v_rule->'rate') IS DISTINCT FROM 'number')
       OR (private.attendance_formula_uses_variable(v_rule->'formula','percentage') AND jsonb_typeof(v_rule->'percentage') IS DISTINCT FROM 'number')
       OR (private.attendance_formula_uses_variable(v_rule->'formula','fixed_amount') AND jsonb_typeof(v_rule->'fixed_amount') IS DISTINCT FROM 'number') THEN
       v_status:='needs_configuration';v_reason:='The configured formula references a rule input that has not been set.';
      ELSIF private.attendance_formula_uses_variable(v_rule->'formula','base_amount') AND (p_base_reference IS DISTINCT FROM v_rule->>'base_reference' OR p_base_currency_code IS DISTINCT FROM v_currency) THEN
       v_status:='needs_review';v_reason:='The supplied Payroll base does not match the approved formula reference or currency.';
      ELSE
       v_vars:=jsonb_build_object('quantity',v_quantity,'base_amount',p_base_amount,'rate',v_rule->'rate','percentage',v_rule->'percentage','fixed_amount',v_rule->'fixed_amount');
       BEGIN v_amount:=private.evaluate_attendance_formula_node(v_rule->'formula',v_vars,0);
       EXCEPTION WHEN others THEN v_amount:=NULL;v_status:='needs_review';v_reason:='The approved formula could not be evaluated with the available inputs.'; END;
       IF v_status='needs_review' THEN NULL;
       ELSIF v_amount<0 THEN v_status:='needs_review';v_reason:='Formula result is negative and requires policy review.';
       ELSE v_status:='calculated';v_reason:='The approved structured formula was evaluated using the recorded event inputs.'; END IF;
      END IF;
     END IF;
    END IF;
   END IF;
  END IF;
  SELECT * INTO v_existing FROM public.attendance_financial_impacts WHERE calculation_run_id=p_calculation_run_id AND event_type=v_event;
  IF FOUND THEN v_impact_id:=v_existing.id;v_status:=v_existing.impact_status;v_amount:=v_existing.proposed_amount;v_currency:=v_existing.currency_code;v_reason:=v_existing.reason;
  ELSE
   INSERT INTO public.attendance_financial_impacts(calculation_run_id,employee_id,attendance_date,event_type,classification_value_id,policy_version_id,rule_snapshot,quantity,quantity_unit,base_reference,base_amount,proposed_amount,currency_code,impact_status,breakdown,reason,created_by)
   VALUES(p_calculation_run_id,v_run.employee_id,v_run.attendance_date,v_event,v_class_id,v_policy.id,v_rule,v_quantity,v_unit,
    CASE WHEN v_rule ? 'base_reference' THEN v_rule->>'base_reference' ELSE NULL END,
    CASE WHEN p_base_amount IS NOT NULL THEN p_base_amount ELSE NULL END,
    v_amount,v_currency,v_status,jsonb_build_object('method',v_method,'quantity',v_quantity,'quantity_unit',v_unit,'rule',v_rule),v_reason,auth.uid())
   RETURNING id INTO v_impact_id;
  END IF;
  v_result:=v_result||jsonb_build_array(jsonb_build_object('id',v_impact_id,'event_type',v_event,'status',v_status,'amount',v_amount,'currency_code',v_currency,'reason',v_reason));
 END LOOP;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) TO authenticated;
