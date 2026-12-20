-- Configurable employee performance reviews with independent approval.
INSERT INTO public.permissions(module,action,description) VALUES
 ('hr','view_performance_reviews','View employee performance reviews'),
 ('hr','manage_performance_reviews','Create employee performance reviews'),
 ('hr','approve_performance_reviews','Approve or reject employee performance reviews')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.hr_performance_reviews(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 review_type text NOT NULL CHECK(length(btrim(review_type)) BETWEEN 1 AND 100),
 period_start date NOT NULL,
 period_end date NOT NULL CHECK(period_end>=period_start),
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 rating text NOT NULL CHECK(length(btrim(rating)) BETWEEN 1 AND 100),
 review_summary text CHECK(review_summary IS NULL OR length(review_summary)<=4000),
 strengths text CHECK(strengths IS NULL OR length(strengths)<=4000),
 development_areas text CHECK(development_areas IS NULL OR length(development_areas)<=4000),
 goals text CHECK(goals IS NULL OR length(goals)<=4000),
 notes text CHECK(notes IS NULL OR length(notes)<=3000),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX hr_performance_reviews_employee_period_idx ON public.hr_performance_reviews(employee_id,period_start DESC,period_end DESC);
CREATE TABLE public.hr_performance_review_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 review_id uuid NOT NULL UNIQUE REFERENCES public.hr_performance_reviews(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.hr_performance_reviews ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_performance_reviews FORCE ROW LEVEL SECURITY;
ALTER TABLE public.hr_performance_review_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hr_performance_review_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.hr_performance_reviews,public.hr_performance_review_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.hr_performance_reviews,public.hr_performance_review_decisions TO authenticated;
CREATE POLICY hr_performance_reviews_select ON public.hr_performance_reviews FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND public.has_permission('hr','view_performance_reviews'));
CREATE POLICY hr_performance_reviews_insert ON public.hr_performance_reviews FOR INSERT TO authenticated
 WITH CHECK(public.has_permission('hr','manage_performance_reviews') AND created_by=auth.uid());
CREATE POLICY hr_performance_review_decisions_select ON public.hr_performance_review_decisions FOR SELECT TO authenticated
 USING(public.has_permission('hr','view') AND public.has_permission('hr','view_performance_reviews'));
CREATE POLICY hr_performance_review_decisions_insert ON public.hr_performance_review_decisions FOR INSERT TO authenticated
 WITH CHECK(public.has_permission('hr','approve_performance_reviews') AND decided_by=auth.uid());

CREATE OR REPLACE FUNCTION private.validate_hr_performance_policy_options()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v jsonb; k text; item jsonb;
BEGIN
 IF NEW.setting_key<>'hr.options' OR NEW.status<>'active' THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' OR NEW.value_text IS NULL THEN RAISE EXCEPTION 'Active HR policy must be a JSON object.'; END IF;
 v:=NEW.value_text::jsonb;
 FOREACH k IN ARRAY ARRAY['performance_review_types','performance_rating_scales'] LOOP
  IF NOT (v ? k) THEN CONTINUE; END IF;
  IF jsonb_typeof(v->k) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'HR policy requires an array for %.',k; END IF;
  FOR item IN SELECT value FROM jsonb_array_elements(v->k) LOOP
   IF jsonb_typeof(item)<>'object' OR NULLIF(btrim(item->>'value'),'') IS NULL OR length(item->>'value')>100 THEN
    RAISE EXCEPTION 'Each option in % requires a nonblank value of at most 100 characters.',k;
   END IF;
  END LOOP;
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.validate_hr_performance_policy_options() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_performance_policy_options() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER institutional_policy_validate_hr_performance_options
 BEFORE INSERT OR UPDATE OF status,value_text,value_type ON public.institutional_policy_settings
 FOR EACH ROW WHEN(NEW.setting_key='hr.options' AND NEW.status='active')
 EXECUTE FUNCTION private.validate_hr_performance_policy_options();

CREATE OR REPLACE FUNCTION private.validate_hr_performance_review()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE emp public.hr_employees%ROWTYPE; v_policy jsonb;
BEGIN
 SELECT * INTO emp FROM public.hr_employees WHERE id=NEW.employee_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Performance reviews require an active employee.'; END IF;
 IF emp.appointment_date>NEW.period_start OR (emp.separation_date IS NOT NULL AND emp.separation_date<NEW.period_end) THEN
  RAISE EXCEPTION 'The employee must be employed for the entire performance review period.';
 END IF;
 SELECT s.id,s.value_text::jsonb INTO NEW.policy_setting_id,v_policy
 FROM public.institutional_policy_settings s
 WHERE s.setting_key='hr.options' AND s.status IN('active','superseded') AND s.value_type='json'
  AND s.effective_from<=NEW.period_start AND (s.effective_to IS NULL OR s.effective_to>=NEW.period_end)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF NEW.policy_setting_id IS NULL OR v_policy IS NULL THEN RAISE EXCEPTION 'One approved HR policy version must cover the entire performance review period.'; END IF;
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v_policy->'performance_review_types')='array' THEN v_policy->'performance_review_types' ELSE '[]'::jsonb END) x WHERE x->>'value'=NEW.review_type)
  OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v_policy->'performance_rating_scales')='array' THEN v_policy->'performance_rating_scales' ELSE '[]'::jsonb END) x WHERE x->>'value'=NEW.rating) THEN
  RAISE EXCEPTION 'Review type and rating must match the approved HR policy version covering the entire review period.';
 END IF;
 IF EXISTS(
  SELECT 1 FROM public.hr_performance_reviews r
  WHERE r.employee_id=NEW.employee_id AND r.review_type=NEW.review_type
   AND r.period_start=NEW.period_start AND r.period_end=NEW.period_end
   AND NOT EXISTS(SELECT 1 FROM public.hr_performance_review_decisions d WHERE d.review_id=r.id AND d.decision='rejected')
 ) THEN RAISE EXCEPTION 'A pending or approved review already exists for this employee and period.'; END IF;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.validate_hr_performance_review() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_performance_review() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_performance_review_validate BEFORE INSERT ON public.hr_performance_reviews
 FOR EACH ROW EXECUTE FUNCTION private.validate_hr_performance_review();

CREATE OR REPLACE FUNCTION private.validate_hr_performance_review_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
DECLARE v_review public.hr_performance_reviews%ROWTYPE;
BEGIN
 SELECT * INTO v_review FROM public.hr_performance_reviews WHERE id=NEW.review_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Performance review not found.'; END IF;
 IF EXISTS(SELECT 1 FROM public.hr_performance_review_decisions d WHERE d.review_id=NEW.review_id) THEN
  RAISE EXCEPTION 'This performance review already has a final decision.';
 END IF;
 IF v_review.created_by=NEW.decided_by THEN
  RAISE EXCEPTION 'The review creator cannot approve or reject their own review.' USING ERRCODE='42501';
 END IF;
 IF NOT public.has_permission('hr','approve_performance_reviews') THEN
  RAISE EXCEPTION 'Performance review approval permission is required.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.validate_hr_performance_review_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_performance_review_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_performance_review_decision_validate BEFORE INSERT ON public.hr_performance_review_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_hr_performance_review_decision();

CREATE OR REPLACE FUNCTION private.prevent_hr_performance_review_mutation()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $hr$ BEGIN RAISE EXCEPTION 'Performance review and decision history is append-only.'; END $hr$;
ALTER FUNCTION private.prevent_hr_performance_review_mutation() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.prevent_hr_performance_review_mutation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_performance_review_append_only BEFORE UPDATE OR DELETE ON public.hr_performance_reviews
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_performance_review_mutation();
CREATE TRIGGER hr_performance_review_decision_append_only BEFORE UPDATE OR DELETE ON public.hr_performance_review_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_hr_performance_review_mutation();
CREATE TRIGGER hr_performance_review_audit AFTER INSERT ON public.hr_performance_reviews
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();
CREATE TRIGGER hr_performance_review_decision_audit AFTER INSERT ON public.hr_performance_review_decisions
 FOR EACH ROW EXECUTE FUNCTION private.audit_hr_record();

CREATE OR REPLACE FUNCTION public.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 IF NOT (
  public.has_permission('hr','view') OR public.has_permission('hr','create') OR public.has_permission('hr','edit')
  OR public.has_permission('hr','manage_employment') OR public.has_permission('hr','view_leave_requests')
  OR public.has_permission('hr','manage_leave_requests') OR public.has_permission('hr','approve_leave_requests')
  OR public.has_permission('hr','cancel_leave_requests') OR public.has_permission('hr','view_leave_balances')
  OR public.has_permission('hr','manage_leave_balances') OR public.has_permission('hr','approve_leave_balance_adjustments')
  OR public.has_permission('hr','manage_leave_accruals') OR public.has_permission('hr','approve_leave_accruals')
  OR public.has_permission('hr','manage_leave_carry_forward') OR public.has_permission('hr','approve_leave_carry_forward')
  OR public.has_permission('hr','view_separations') OR public.has_permission('hr','manage_separations') OR public.has_permission('hr','approve_separations')
  OR public.has_permission('hr','view_professional_records') OR public.has_permission('hr','manage_professional_records')
  OR public.has_permission('hr','view_performance_reviews') OR public.has_permission('hr','manage_performance_reviews')
  OR public.has_permission('hr','approve_performance_reviews')
 ) THEN RAISE EXCEPTION 'Human Resources policy access is not authorized.' USING ERRCODE='42501'; END IF;
 RETURN private.hr_policy_options(p_on_date);
END $hr$;
ALTER FUNCTION public.hr_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_policy_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_policy_options(date) TO authenticated;
