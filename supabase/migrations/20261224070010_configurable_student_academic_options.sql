-- Student Finance and Tuition share approved effective-dated academic options.
-- Do not seed choices or rewrite previously captured academic records.
ALTER TABLE public.student_enrollments DROP CONSTRAINT student_enrollments_study_mode_check,
 ADD CONSTRAINT student_enrollments_study_mode_shape CHECK (char_length(btrim(study_mode)) BETWEEN 1 AND 60),
 ADD COLUMN academic_policy_setting_id uuid REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT;
ALTER TABLE public.tuition_fee_schedules DROP CONSTRAINT tuition_fee_schedules_study_mode_check,
 ADD CONSTRAINT tuition_fee_schedules_study_mode_shape CHECK (char_length(btrim(study_mode)) BETWEEN 1 AND 60),
 ADD COLUMN academic_policy_setting_id uuid REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT;

CREATE FUNCTION private.validate_student_academic_options_activation() RETURNS trigger
LANGUAGE plpgsql SET search_path=''
AS $$
DECLARE payload jsonb; dimension text; entry jsonb; localized text; seen text[];
BEGIN
 IF NEW.setting_key <> 'student_finance.academic_options' OR NEW.status <> 'active' THEN RETURN NEW; END IF;
 IF NEW.value_type <> 'json' OR NEW.value_text IS NULL THEN
  RAISE EXCEPTION 'Academic options must be supplied as JSON.' USING ERRCODE='22023';
 END IF;
 payload := NEW.value_text::jsonb;
 IF jsonb_typeof(payload) IS DISTINCT FROM 'object' THEN
  RAISE EXCEPTION 'Academic options require study_levels and study_modes arrays.' USING ERRCODE='22023';
 END IF;
 FOREACH dimension IN ARRAY ARRAY['study_levels','study_modes'] LOOP
  IF jsonb_typeof(payload->dimension) IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'Academic options require a % array.', dimension USING ERRCODE='22023';
  END IF;
  IF jsonb_array_length(payload->dimension) NOT BETWEEN 1 AND 200 THEN
   RAISE EXCEPTION 'Configure between 1 and 200 approved entries in %.', dimension USING ERRCODE='22023';
  END IF;
  seen := ARRAY[]::text[];
  FOR entry IN SELECT value FROM jsonb_array_elements(payload->dimension) LOOP
   IF jsonb_typeof(entry) IS DISTINCT FROM 'object' OR jsonb_typeof(entry->'value') IS DISTINCT FROM 'string'
      OR char_length(btrim(entry->>'value')) NOT BETWEEN 1 AND 60 OR (entry->>'value') <> btrim(entry->>'value')
      OR lower(entry->>'value') = ANY(seen) THEN
    RAISE EXCEPTION 'Each % entry requires a unique nonblank stable value of at most 60 characters.', dimension
     USING ERRCODE='22023';
   END IF;
   FOREACH localized IN ARRAY ARRAY['label','label_en','label_ku','label_ar'] LOOP
    IF entry ? localized AND (jsonb_typeof(entry->localized) IS DISTINCT FROM 'string' OR char_length(btrim(entry->>localized)) NOT BETWEEN 1 AND 200) THEN
     RAISE EXCEPTION 'Optional academic option labels must be nonblank text of at most 200 characters.' USING ERRCODE='22023';
    END IF;
   END LOOP;
   seen := array_append(seen,lower(entry->>'value'));
  END LOOP;
 END LOOP;
 RETURN NEW;
END $$;
CREATE TRIGGER validate_student_academic_options_activation BEFORE INSERT OR UPDATE OF status, value_text, value_type
 ON public.institutional_policy_settings FOR EACH ROW
 EXECUTE FUNCTION private.validate_student_academic_options_activation();

CREATE FUNCTION public.student_academic_options(p_on_date date) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE setting public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT (
    public.has_permission('student_finance','view') OR public.has_permission('student_finance','create') OR
    public.has_permission('student_finance','manage_enrollments') OR public.has_permission('tuition','view') OR
    public.has_permission('tuition','manage_schedules')
 ) THEN
  RAISE EXCEPTION 'Academic options access denied.' USING ERRCODE='42501';
 END IF;
 IF p_on_date IS NULL THEN RAISE EXCEPTION 'An academic effective date is required.' USING ERRCODE='22023'; END IF;
 SELECT * INTO setting FROM private.effective_institutional_policy('student_finance.academic_options',p_on_date);
 RETURN jsonb_build_object('policy_id',setting.id,'version',setting.version,
  'study_levels',coalesce(setting.value_text::jsonb->'study_levels','[]'::jsonb),
  'study_modes',coalesce(setting.value_text::jsonb->'study_modes','[]'::jsonb));
END $$;
REVOKE ALL ON FUNCTION public.student_academic_options(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.student_academic_options(date) TO authenticated;

CREATE FUNCTION private.require_student_academic_policy() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE effective_date date; old_effective_date date; activating_fee boolean:=false; setting public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF TG_TABLE_NAME = 'student_enrollments' THEN
  effective_date := NEW.enrollment_start_date;
  IF TG_OP = 'UPDATE' THEN old_effective_date := OLD.enrollment_start_date; END IF;
 ELSE
  effective_date := NEW.effective_from;
  IF TG_OP = 'UPDATE' THEN
   old_effective_date := OLD.effective_from;
   activating_fee := OLD.status='draft' AND NEW.status='active';
  END IF;
 END IF;
 IF TG_OP = 'UPDATE' AND NOT activating_fee AND (NEW.study_level,NEW.study_mode,effective_date) IS NOT DISTINCT FROM
                           (OLD.study_level,OLD.study_mode,old_effective_date) THEN
  NEW.academic_policy_setting_id := OLD.academic_policy_setting_id;
  RETURN NEW;
 END IF;
 SELECT * INTO setting FROM private.effective_institutional_policy('student_finance.academic_options',effective_date);
 IF setting.id IS NULL THEN
  RAISE EXCEPTION 'No approved Student Finance academic options apply on this date. Configure and approve them in Institutional Configuration.'
   USING ERRCODE='PA001';
 END IF;
 IF NOT EXISTS (SELECT 1 FROM jsonb_array_elements(setting.value_text::jsonb->'study_levels') e WHERE e->>'value'=NEW.study_level)
    OR NOT EXISTS (SELECT 1 FROM jsonb_array_elements(setting.value_text::jsonb->'study_modes') e WHERE e->>'value'=NEW.study_mode) THEN
  RAISE EXCEPTION 'Select a study level and study mode approved for the effective date.' USING ERRCODE='PA002';
 END IF;
 NEW.academic_policy_setting_id := setting.id;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.validate_student_academic_options_activation() FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.require_student_academic_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER require_student_academic_policy BEFORE INSERT OR UPDATE OF study_level,study_mode,enrollment_start_date,academic_policy_setting_id
 ON public.student_enrollments FOR EACH ROW EXECUTE FUNCTION private.require_student_academic_policy();
CREATE TRIGGER require_student_academic_policy BEFORE INSERT OR UPDATE OF study_level,study_mode,effective_from,academic_policy_setting_id,status
 ON public.tuition_fee_schedules FOR EACH ROW EXECUTE FUNCTION private.require_student_academic_policy();

CREATE OR REPLACE FUNCTION public.create_student_record(
 p_student_number text,p_full_name text,p_full_name_ku text,p_full_name_ar text,p_email text,p_phone text,p_admission_date date,
 p_academic_year text,p_faculty_name text,p_department_name text,p_study_level text,p_study_mode text,p_enrollment_start_date date,p_is_current boolean
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_student_id uuid; v_start integer; v_end integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_finance','create')
  OR NOT public.has_permission('student_finance','manage_enrollments') THEN
  RAISE EXCEPTION 'Student creation and enrollment permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_student_number IS NULL OR length(btrim(p_student_number)) NOT BETWEEN 1 AND 50
  OR p_full_name IS NULL OR length(btrim(p_full_name)) NOT BETWEEN 1 AND 200
  OR (p_full_name_ku IS NOT NULL AND length(p_full_name_ku)>200)
  OR (p_full_name_ar IS NOT NULL AND length(p_full_name_ar)>200)
  OR (p_email IS NOT NULL AND (length(p_email)>254 OR p_email !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'))
  OR (p_phone IS NOT NULL AND length(p_phone)>50) OR p_admission_date IS NULL
  OR p_academic_year IS NULL OR p_academic_year !~ '^[0-9]{4}-[0-9]{4}$'
  OR p_faculty_name IS NULL OR length(btrim(p_faculty_name)) NOT BETWEEN 1 AND 200
  OR p_department_name IS NULL OR length(btrim(p_department_name)) NOT BETWEEN 1 AND 200
  OR p_study_level IS NULL OR length(btrim(p_study_level)) NOT BETWEEN 1 AND 60
  OR p_study_mode IS NULL OR char_length(btrim(p_study_mode)) NOT BETWEEN 1 AND 60 OR p_enrollment_start_date IS NULL OR p_is_current IS NULL
 THEN RAISE EXCEPTION 'Invalid student or enrollment details.' USING ERRCODE='22023'; END IF;
 v_start:=substring(p_academic_year,1,4)::integer; v_end:=substring(p_academic_year,6,4)::integer;
 IF v_end<>v_start+1 THEN RAISE EXCEPTION 'Academic year must use consecutive years.' USING ERRCODE='22023'; END IF;
 INSERT INTO public.students(student_number,full_name,full_name_ku,full_name_ar,email,phone,admission_date,created_by)
 VALUES(btrim(p_student_number),btrim(p_full_name),NULLIF(btrim(p_full_name_ku),''),NULLIF(btrim(p_full_name_ar),''),NULLIF(btrim(p_email),''),NULLIF(btrim(p_phone),''),p_admission_date,auth.uid())
 RETURNING id INTO v_student_id;
 IF p_is_current THEN UPDATE public.student_enrollments SET is_current=false WHERE student_id=v_student_id AND is_current; END IF;
 INSERT INTO public.student_enrollments(student_id,academic_year,faculty_name,department_name,study_level,study_mode,enrollment_start_date,is_current,created_by)
 VALUES(v_student_id,p_academic_year,btrim(p_faculty_name),btrim(p_department_name),btrim(p_study_level),btrim(p_study_mode),p_enrollment_start_date,p_is_current,auth.uid());
 RETURN v_student_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.add_student_enrollment(
 p_student_id uuid,p_academic_year text,p_faculty_name text,p_department_name text,p_study_level text,p_study_mode text,p_enrollment_start_date date,p_enrollment_end_date date,p_is_current boolean
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid; v_start integer; v_end integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_finance','manage_enrollments') THEN
  RAISE EXCEPTION 'Enrollment management permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_student_id IS NULL OR p_academic_year IS NULL OR p_academic_year !~ '^[0-9]{4}-[0-9]{4}$'
  OR p_faculty_name IS NULL OR length(btrim(p_faculty_name)) NOT BETWEEN 1 AND 200
  OR p_department_name IS NULL OR length(btrim(p_department_name)) NOT BETWEEN 1 AND 200
  OR p_study_level IS NULL OR length(btrim(p_study_level)) NOT BETWEEN 1 AND 60
  OR p_study_mode IS NULL OR char_length(btrim(p_study_mode)) NOT BETWEEN 1 AND 60 OR p_enrollment_start_date IS NULL OR p_is_current IS NULL
  OR (p_enrollment_end_date IS NOT NULL AND p_enrollment_end_date<p_enrollment_start_date)
 THEN RAISE EXCEPTION 'Invalid enrollment details.' USING ERRCODE='22023'; END IF;
 v_start:=substring(p_academic_year,1,4)::integer; v_end:=substring(p_academic_year,6,4)::integer;
 IF v_end<>v_start+1 THEN RAISE EXCEPTION 'Academic year must use consecutive years.' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM public.students WHERE id=p_student_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Student not found or archived.' USING ERRCODE='P0002'; END IF;
 IF p_is_current THEN UPDATE public.student_enrollments SET is_current=false WHERE student_id=p_student_id AND is_current; END IF;
 INSERT INTO public.student_enrollments(student_id,academic_year,faculty_name,department_name,study_level,study_mode,enrollment_start_date,enrollment_end_date,is_current,created_by)
 VALUES(p_student_id,p_academic_year,btrim(p_faculty_name),btrim(p_department_name),btrim(p_study_level),btrim(p_study_mode),p_enrollment_start_date,p_enrollment_end_date,p_is_current,auth.uid())
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.update_student_enrollment(
 p_enrollment_id uuid,p_academic_year text,p_faculty_name text,p_department_name text,p_study_level text,p_study_mode text,p_enrollment_start_date date,p_enrollment_end_date date,p_is_current boolean
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_student_id uuid; v_start integer; v_end integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_finance','manage_enrollments') THEN
  RAISE EXCEPTION 'Enrollment management permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_enrollment_id IS NULL OR p_academic_year IS NULL OR p_academic_year !~ '^[0-9]{4}-[0-9]{4}$'
  OR p_faculty_name IS NULL OR length(btrim(p_faculty_name)) NOT BETWEEN 1 AND 200
  OR p_department_name IS NULL OR length(btrim(p_department_name)) NOT BETWEEN 1 AND 200
  OR p_study_level IS NULL OR length(btrim(p_study_level)) NOT BETWEEN 1 AND 60
  OR p_study_mode IS NULL OR char_length(btrim(p_study_mode)) NOT BETWEEN 1 AND 60 OR p_enrollment_start_date IS NULL OR p_is_current IS NULL
  OR (p_enrollment_end_date IS NOT NULL AND p_enrollment_end_date<p_enrollment_start_date)
 THEN RAISE EXCEPTION 'Invalid enrollment details.' USING ERRCODE='22023'; END IF;
 v_start:=substring(p_academic_year,1,4)::integer; v_end:=substring(p_academic_year,6,4)::integer;
 IF v_end<>v_start+1 THEN RAISE EXCEPTION 'Academic year must use consecutive years.' USING ERRCODE='22023'; END IF;
 SELECT student_id INTO v_student_id FROM public.student_enrollments WHERE id=p_enrollment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Enrollment not found.' USING ERRCODE='P0002'; END IF;
 PERFORM 1 FROM public.students WHERE id=v_student_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Student is archived or unavailable.' USING ERRCODE='P0002'; END IF;
 IF p_is_current THEN UPDATE public.student_enrollments SET is_current=false WHERE student_id=v_student_id AND is_current AND id<>p_enrollment_id; END IF;
 UPDATE public.student_enrollments SET academic_year=p_academic_year,faculty_name=btrim(p_faculty_name),
  department_name=btrim(p_department_name),study_level=btrim(p_study_level),study_mode=btrim(p_study_mode),
  enrollment_start_date=p_enrollment_start_date,enrollment_end_date=p_enrollment_end_date,is_current=p_is_current
 WHERE id=p_enrollment_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.create_tuition_fee_schedule(
  p_year text,
  p_faculty text,
  p_department text,
  p_level text,
  p_mode text,
  p_fee numeric,
  p_currency text,
  p_effective date,
  p_effective_to date,
  p_source text
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_id uuid;
  v_version integer;
  v_lock_key bigint;
  v_currency_policy_id uuid;
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('tuition', 'manage_schedules') THEN
    RAISE EXCEPTION 'Permission denied' USING ERRCODE = '42501';
  END IF;
  IF p_year !~ '^[0-9]{4}-[0-9]{4}$'
     OR substring(p_year, 6, 4)::integer <> substring(p_year, 1, 4)::integer + 1
     OR length(btrim(p_faculty)) NOT BETWEEN 1 AND 200
     OR length(btrim(p_department)) NOT BETWEEN 1 AND 200
     OR length(btrim(p_level)) NOT BETWEEN 1 AND 60
     OR p_mode IS NULL OR char_length(btrim(p_mode)) NOT BETWEEN 1 AND 60
     OR p_fee IS NULL OR p_fee <= 0
     OR p_currency IS NULL
     OR p_effective IS NULL
     OR (p_effective_to IS NOT NULL AND p_effective_to < p_effective)
     OR (p_source IS NOT NULL AND length(p_source) > 1000) THEN
    RAISE EXCEPTION 'Invalid fee schedule' USING ERRCODE = '22023';
  END IF;

  v_currency_policy_id := private.tuition_policy_setting_id(p_effective);
  IF v_currency_policy_id IS NULL
     OR NOT private.tuition_policy_option_allowed(v_currency_policy_id, 'currencies', p_currency) THEN
    RAISE EXCEPTION 'No effective approved Tuition currency policy permits this currency on the schedule effective date.'
      USING ERRCODE = '22023';
  END IF;

  v_lock_key := pg_catalog.hashtextextended(concat_ws('|', p_year, lower(btrim(p_faculty)),
    lower(btrim(p_department)), btrim(p_level), btrim(p_mode)), 0);
  PERFORM pg_catalog.pg_advisory_xact_lock(v_lock_key);

  SELECT COALESCE(max(version), 0) + 1 INTO v_version
  FROM public.tuition_fee_schedules
  WHERE academic_year = p_year
    AND lower(faculty_name) = lower(btrim(p_faculty))
    AND lower(department_name) = lower(btrim(p_department))
    AND study_level = btrim(p_level)
    AND study_mode = btrim(p_mode);

  INSERT INTO public.tuition_fee_schedules(
    academic_year, faculty_name, department_name, study_level, study_mode,
    annual_fee, currency, currency_policy_setting_id, effective_from, effective_to,
    source_reference, version, created_by
  )
  VALUES (
    p_year, btrim(p_faculty), btrim(p_department), btrim(p_level), btrim(p_mode),
    p_fee, p_currency, v_currency_policy_id, p_effective, p_effective_to,
    NULLIF(btrim(p_source), ''), v_version, auth.uid()
  )
  RETURNING id INTO v_id;

  INSERT INTO public.audit_logs(user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    auth.uid(), 'TUITION_FEE_SCHEDULE_CREATED', 'tuition', 'tuition_fee_schedules', v_id,
    'Tuition fee schedule created',
    jsonb_build_object(
      'academic_year', p_year,
      'version', v_version,
      'study_mode', btrim(p_mode),
      'study_level', btrim(p_level),
      'annual_fee', p_fee::text,
      'currency', p_currency,
      'currency_policy_setting_id', v_currency_policy_id,
      'effective_from', p_effective,
      'effective_to', p_effective_to,
      'source_reference', p_source
    )
  );
  RETURN v_id;
END;
$function$;
