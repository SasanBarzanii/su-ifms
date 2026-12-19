-- Student Grants: institutional option lists and compatibility rules are maintained
-- through Settings & Users > Institutional Configuration. No policy values are seeded.

ALTER TABLE public.student_grant_programs
  DROP CONSTRAINT IF EXISTS student_grant_programs_grant_type_check,
  DROP CONSTRAINT IF EXISTS student_grant_programs_funding_source_check,
  DROP CONSTRAINT IF EXISTS student_grant_programs_administration_mode_check,
  DROP CONSTRAINT IF EXISTS student_grant_programs_payment_frequency_check,
  DROP CONSTRAINT IF EXISTS student_grant_programs_currency_check,
  ALTER COLUMN currency DROP DEFAULT;

ALTER TABLE public.student_grant_awards
  DROP CONSTRAINT IF EXISTS student_grant_awards_currency_check;

ALTER TABLE public.student_grant_disbursements
  DROP CONSTRAINT IF EXISTS student_grant_disbursements_currency_check,
  DROP CONSTRAINT IF EXISTS student_grant_disbursements_payer_type_check,
  DROP CONSTRAINT IF EXISTS student_grant_disbursements_payment_channel_check;

CREATE OR REPLACE FUNCTION private.student_grant_policy_options(p_on_date date DEFAULT CURRENT_DATE)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT COALESCE((
    SELECT CASE
      WHEN s.value_type = 'json' THEN
        CASE WHEN jsonb_typeof(s.value_text::jsonb) = 'object' THEN s.value_text::jsonb ELSE '{}'::jsonb END
      ELSE '{}'::jsonb
    END
    FROM public.institutional_policy_settings AS s
    WHERE s.setting_key = 'student_grants.options'
      AND s.status IN ('active','superseded')
      AND s.effective_from <= p_on_date
      AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
    ORDER BY s.effective_from DESC, s.version DESC
    LIMIT 1
  ), '{}'::jsonb);
$function$;
ALTER FUNCTION private.student_grant_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.student_grant_policy_options(date) FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION private.student_grant_policy_option_allowed(p_group text,p_value text,p_on_date date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT p_value IS NOT NULL AND EXISTS (
    SELECT 1
    FROM jsonb_array_elements(
      CASE
        WHEN jsonb_typeof(private.student_grant_policy_options(p_on_date)->p_group) = 'array'
          THEN private.student_grant_policy_options(p_on_date)->p_group
        ELSE '[]'::jsonb
      END
    ) AS options(item)
    WHERE jsonb_typeof(item) = 'object' AND item->>'value' = p_value
  );
$function$;
ALTER FUNCTION private.student_grant_policy_option_allowed(text,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.student_grant_policy_option_allowed(text,text,date) FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION private.student_grant_frequency_requires_period(p_frequency text,p_on_date date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT CASE
    WHEN jsonb_typeof(item->'requires_period') = 'boolean' THEN (item->>'requires_period')::boolean
    ELSE NULL
  END
  FROM jsonb_array_elements(
    CASE
      WHEN jsonb_typeof(private.student_grant_policy_options(p_on_date)->'payment_frequencies') = 'array'
        THEN private.student_grant_policy_options(p_on_date)->'payment_frequencies'
      ELSE '[]'::jsonb
    END
  ) AS options(item)
  WHERE item->>'value' = p_frequency
  LIMIT 1;
$function$;
ALTER FUNCTION private.student_grant_frequency_requires_period(text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.student_grant_frequency_requires_period(text,date) FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION private.student_grant_payer_allowed(p_administration_mode text,p_funding_source text,p_payer_type text,p_on_date date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT CASE
    WHEN jsonb_typeof(private.student_grant_policy_options(p_on_date)->'payer_compatibility'->(p_administration_mode || '|' || p_funding_source)) = 'array'
      THEN EXISTS (
        SELECT 1
        FROM jsonb_array_elements_text(
          private.student_grant_policy_options(p_on_date)->'payer_compatibility'->(p_administration_mode || '|' || p_funding_source)
        ) AS payers(value)
        WHERE value = p_payer_type
      )
    ELSE NULL
  END;
$function$;
ALTER FUNCTION private.student_grant_payer_allowed(text,text,text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.student_grant_payer_allowed(text,text,text,date) FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.student_grant_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF p_on_date IS NULL OR auth.uid() IS NULL
    OR NOT public.has_permission('student_grants','view')
    OR NOT public.has_permission('student_finance','view') THEN
    RAISE EXCEPTION 'Student grant policy access is not authorized.' USING ERRCODE = '42501';
  END IF;
  RETURN private.student_grant_policy_options(p_on_date);
END;
$function$;
ALTER FUNCTION public.student_grant_policy_options(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.student_grant_policy_options(date) FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.student_grant_policy_options(date) TO authenticated;

CREATE OR REPLACE FUNCTION public.student_grant_policy_options()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF auth.uid() IS NULL
    OR NOT public.has_permission('student_grants','view')
    OR NOT public.has_permission('student_finance','view') THEN
    RAISE EXCEPTION 'Student grant policy access is not authorized.' USING ERRCODE = '42501';
  END IF;
  RETURN private.student_grant_policy_options(CURRENT_DATE);
END;
$function$;
ALTER FUNCTION public.student_grant_policy_options() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.student_grant_policy_options() FROM PUBLIC, anon, service_role;
GRANT EXECUTE ON FUNCTION public.student_grant_policy_options() TO authenticated;

CREATE OR REPLACE FUNCTION public.create_student_grant_program(
 p_code text,p_name text,p_name_ku text,p_name_ar text,p_grant_type text,p_funding_source text,
 p_funding_organization text,p_administration_mode text,p_academic_year text,p_payment_frequency text,
 p_default_amount numeric,p_currency text,p_effective_from date,p_effective_to date,p_source_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','manage_programs') THEN
  RAISE EXCEPTION 'Grant programme management permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_code IS NULL OR length(btrim(p_code)) NOT BETWEEN 1 AND 40
  OR p_name IS NULL OR length(btrim(p_name)) NOT BETWEEN 1 AND 200
  OR (p_name_ku IS NOT NULL AND length(p_name_ku)>200) OR (p_name_ar IS NOT NULL AND length(p_name_ar)>200)
  OR p_funding_organization IS NULL OR length(btrim(p_funding_organization)) NOT BETWEEN 1 AND 200
  OR (p_academic_year IS NOT NULL AND (p_academic_year !~ '^[0-9]{4}-[0-9]{4}$' OR substring(p_academic_year,6,4)::int<>substring(p_academic_year,1,4)::int+1))
  OR (p_default_amount IS NOT NULL AND p_default_amount<=0)
  OR p_currency IS NULL OR p_currency !~ '^[A-Z]{3}$'
  OR p_effective_from IS NULL OR (p_effective_to IS NOT NULL AND p_effective_to<p_effective_from)
  OR p_source_reference IS NULL OR length(btrim(p_source_reference)) NOT BETWEEN 1 AND 1000
 THEN RAISE EXCEPTION 'Invalid grant programme details.' USING ERRCODE='22023'; END IF;
 IF NOT private.student_grant_policy_option_allowed('grant_types',p_grant_type,p_effective_from)
  OR NOT private.student_grant_policy_option_allowed('funding_sources',p_funding_source,p_effective_from)
  OR NOT private.student_grant_policy_option_allowed('administration_modes',p_administration_mode,p_effective_from)
  OR NOT private.student_grant_policy_option_allowed('payment_frequencies',p_payment_frequency,p_effective_from)
  OR private.student_grant_frequency_requires_period(p_payment_frequency,p_effective_from) IS NULL
  OR NOT private.student_grant_policy_option_allowed('currencies',p_currency,p_effective_from) THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 INSERT INTO public.student_grant_programs(program_code,name,name_ku,name_ar,grant_type,funding_source,funding_organization,
  administration_mode,academic_year,payment_frequency,default_amount,currency,effective_from,effective_to,source_reference,created_by)
 VALUES(btrim(p_code),btrim(p_name),NULLIF(btrim(p_name_ku),''),NULLIF(btrim(p_name_ar),''),p_grant_type,p_funding_source,
  btrim(p_funding_organization),p_administration_mode,NULLIF(p_academic_year,''),p_payment_frequency,p_default_amount,
  p_currency,p_effective_from,p_effective_to,btrim(p_source_reference),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_student_grant_award(
 p_program_id uuid,p_student_id uuid,p_enrollment_id uuid,p_award_amount numeric,p_currency text,
 p_start_date date,p_end_date date,p_eligibility_category text,p_eligibility_reference text,p_approval_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid; v_program public.student_grant_programs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','award') THEN
  RAISE EXCEPTION 'Student grant award permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_program_id IS NULL OR p_student_id IS NULL OR p_award_amount IS NULL OR p_award_amount<=0
  OR p_currency IS NULL OR p_currency !~ '^[A-Z]{3}$' OR p_start_date IS NULL OR (p_end_date IS NOT NULL AND p_end_date<p_start_date)
  OR (p_eligibility_category IS NOT NULL AND length(btrim(p_eligibility_category))>200)
  OR p_eligibility_reference IS NULL OR length(btrim(p_eligibility_reference)) NOT BETWEEN 1 AND 1000
  OR p_approval_reference IS NULL OR length(btrim(p_approval_reference)) NOT BETWEEN 1 AND 1000
 THEN RAISE EXCEPTION 'Invalid student grant award details.' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_program FROM public.student_grant_programs WHERE id=p_program_id AND status='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active grant programme not found.' USING ERRCODE='P0002'; END IF;
 IF NOT private.student_grant_policy_option_allowed('currencies',p_currency,p_start_date) THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 IF p_currency<>v_program.currency OR p_start_date<v_program.effective_from OR
  (v_program.effective_to IS NOT NULL AND (p_start_date>v_program.effective_to OR p_end_date IS NULL OR p_end_date>v_program.effective_to)) THEN
  RAISE EXCEPTION 'Award currency or dates do not match the grant programme.' USING ERRCODE='22023';
 END IF;
 PERFORM 1 FROM public.students WHERE id=p_student_id AND archived_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active student record not found.' USING ERRCODE='P0002'; END IF;
 IF p_enrollment_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.student_enrollments WHERE id=p_enrollment_id AND student_id=p_student_id) THEN
  RAISE EXCEPTION 'Enrollment does not belong to the selected student.' USING ERRCODE='22023'; END IF;
 IF v_program.academic_year IS NOT NULL AND (p_enrollment_id IS NULL OR NOT EXISTS(
  SELECT 1 FROM public.student_enrollments WHERE id=p_enrollment_id AND student_id=p_student_id AND academic_year=v_program.academic_year
 )) THEN RAISE EXCEPTION 'A matching academic-year enrollment is required for this grant programme.' USING ERRCODE='22023'; END IF;
 INSERT INTO public.student_grant_awards(program_id,student_id,enrollment_id,award_amount,currency,start_date,end_date,
  eligibility_category,eligibility_reference,approval_reference,created_by)
 VALUES(p_program_id,p_student_id,p_enrollment_id,p_award_amount,p_currency,p_start_date,p_end_date,
  NULLIF(btrim(p_eligibility_category),''),btrim(p_eligibility_reference),btrim(p_approval_reference),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.record_student_grant_disbursement(
 p_award_id uuid,p_period_start date,p_period_end date,p_amount numeric,p_currency text,p_payment_date date,
 p_payer_type text,p_payment_channel text,p_payment_reference text,p_source_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid; v_award public.student_grant_awards%ROWTYPE; v_program public.student_grant_programs%ROWTYPE;
 v_paid numeric(18,2); v_requires_period boolean; v_payer_allowed boolean;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','record_disbursements') THEN
  RAISE EXCEPTION 'Grant disbursement recording permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_award_id IS NULL OR p_amount IS NULL OR p_amount<=0
  OR p_currency IS NULL OR p_currency !~ '^[A-Z]{3}$' OR p_payment_date IS NULL
  OR p_payment_reference IS NULL OR length(btrim(p_payment_reference)) NOT BETWEEN 1 AND 120
  OR p_source_reference IS NULL OR length(btrim(p_source_reference)) NOT BETWEEN 1 AND 1000
  OR ((p_period_start IS NULL)<>(p_period_end IS NULL)) OR (p_period_end IS NOT NULL AND p_period_end<p_period_start)
 THEN RAISE EXCEPTION 'Invalid grant payment record.' USING ERRCODE='22023'; END IF;
 SELECT a.* INTO v_award FROM public.student_grant_awards a WHERE a.id=p_award_id AND a.status='approved' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Approved student grant award not found.' USING ERRCODE='P0002'; END IF;
 SELECT * INTO v_program FROM public.student_grant_programs WHERE id=v_award.program_id;
 IF NOT private.student_grant_policy_option_allowed('currencies',p_currency,p_payment_date)
  OR NOT private.student_grant_policy_option_allowed('payer_types',p_payer_type,p_payment_date)
  OR NOT private.student_grant_policy_option_allowed('payment_channels',p_payment_channel,p_payment_date) THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 v_requires_period:=private.student_grant_frequency_requires_period(v_program.payment_frequency,p_payment_date);
 v_payer_allowed:=private.student_grant_payer_allowed(v_program.administration_mode,v_program.funding_source,p_payer_type,p_payment_date);
 IF v_requires_period IS NULL OR v_payer_allowed IS NULL THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 IF v_requires_period AND p_period_start IS NULL THEN RAISE EXCEPTION 'A covered period is required for this grant programme.' USING ERRCODE='22023'; END IF;
 IF NOT v_requires_period AND p_period_start IS NOT NULL THEN RAISE EXCEPTION 'A covered period is not used for this grant programme.' USING ERRCODE='22023'; END IF;
 IF NOT v_payer_allowed THEN RAISE EXCEPTION 'Payer type is not allowed by the configured grant policy.' USING ERRCODE='22023'; END IF;
 IF p_currency<>v_award.currency OR p_payment_date<v_award.start_date OR (v_award.end_date IS NOT NULL AND p_payment_date>v_award.end_date)
  OR (p_period_start IS NOT NULL AND (p_period_start<v_award.start_date OR p_period_end>p_payment_date OR p_period_start>p_payment_date OR (v_award.end_date IS NOT NULL AND p_period_end>v_award.end_date))) THEN
  RAISE EXCEPTION 'Payment currency or date does not match the award.' USING ERRCODE='22023';
 END IF;
 IF v_requires_period THEN
  SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.student_grant_disbursements
   WHERE award_id=p_award_id AND period_start=p_period_start AND period_end=p_period_end;
 ELSE
  SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.student_grant_disbursements WHERE award_id=p_award_id;
 END IF;
 IF v_paid+p_amount>v_award.award_amount THEN RAISE EXCEPTION 'Payment exceeds the remaining approved amount for this award period.' USING ERRCODE='22023'; END IF;
 INSERT INTO public.student_grant_disbursements(award_id,period_start,period_end,amount,currency,payment_date,payer_type,
  payment_channel,payment_reference,source_reference,recorded_by)
 VALUES(p_award_id,p_period_start,p_period_end,p_amount,p_currency,p_payment_date,p_payer_type,p_payment_channel,
  btrim(p_payment_reference),btrim(p_source_reference),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

ALTER FUNCTION public.create_student_grant_program(text,text,text,text,text,text,text,text,text,text,numeric,text,date,date,text) OWNER TO postgres;
ALTER FUNCTION public.create_student_grant_award(uuid,uuid,uuid,numeric,text,date,date,text,text,text) OWNER TO postgres;
ALTER FUNCTION public.record_student_grant_disbursement(uuid,date,date,numeric,text,date,text,text,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_student_grant_program(text,text,text,text,text,text,text,text,text,text,numeric,text,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.create_student_grant_award(uuid,uuid,uuid,numeric,text,date,date,text,text,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.record_student_grant_disbursement(uuid,date,date,numeric,text,date,text,text,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.create_student_grant_program(text,text,text,text,text,text,text,text,text,text,numeric,text,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_student_grant_award(uuid,uuid,uuid,numeric,text,date,date,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_student_grant_disbursement(uuid,date,date,numeric,text,date,text,text,text,text) TO authenticated;
