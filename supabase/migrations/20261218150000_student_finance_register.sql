-- Student Finance: student master records and academic-year enrollment history.
-- This foundation deliberately excludes tuition charges, installments, scholarships,
-- balances, payment receipts, and automatic accounting entries.

INSERT INTO public.permissions(module,action,description) VALUES
 ('student_finance','view','View student records and enrollment history'),
 ('student_finance','create','Create student records'),
 ('student_finance','edit','Edit student identity and contact records'),
 ('student_finance','archive','Archive student records without deleting history'),
 ('student_finance','manage_enrollments','Create and update academic-year enrollment history'),
 ('student_finance','view_audit','View student finance audit history')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.students (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 student_number varchar(50) NOT NULL,
 full_name varchar(200) NOT NULL,
 full_name_ku varchar(200),
 full_name_ar varchar(200),
 email varchar(254),
 phone varchar(50),
 admission_date date NOT NULL,
 archived_at timestamptz,
 archived_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT students_archive_pair_check CHECK ((archived_at IS NULL)=(archived_by IS NULL)),
 CONSTRAINT students_number_length_check CHECK (length(btrim(student_number)) BETWEEN 1 AND 50),
 CONSTRAINT students_name_length_check CHECK (length(btrim(full_name)) BETWEEN 1 AND 200),
 CONSTRAINT students_email_length_check CHECK (email IS NULL OR length(email)<=254),
 CONSTRAINT students_phone_length_check CHECK (phone IS NULL OR length(phone)<=50)
);
CREATE UNIQUE INDEX students_number_ci_unique ON public.students(lower(btrim(student_number)));
CREATE INDEX students_name_search_idx ON public.students USING btree(lower(full_name));
CREATE INDEX students_created_at_idx ON public.students(created_at DESC,id);

CREATE TABLE public.student_enrollments (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE RESTRICT,
 academic_year varchar(9) NOT NULL,
 faculty_name varchar(200) NOT NULL,
 department_name varchar(200) NOT NULL,
 study_level varchar(60) NOT NULL,
 study_mode text NOT NULL CHECK(study_mode IN ('morning','parallel','evening')),
 enrollment_start_date date NOT NULL,
 enrollment_end_date date,
 is_current boolean NOT NULL DEFAULT true,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT student_enrollment_year_format CHECK(academic_year ~ '^[0-9]{4}-[0-9]{4}$'),
 CONSTRAINT student_enrollment_faculty_check CHECK(length(btrim(faculty_name)) BETWEEN 1 AND 200),
 CONSTRAINT student_enrollment_department_check CHECK(length(btrim(department_name)) BETWEEN 1 AND 200),
 CONSTRAINT student_enrollment_level_check CHECK(length(btrim(study_level)) BETWEEN 1 AND 60),
 CONSTRAINT student_enrollment_dates_check CHECK(enrollment_end_date IS NULL OR enrollment_end_date>=enrollment_start_date)
);
CREATE UNIQUE INDEX student_one_current_enrollment ON public.student_enrollments(student_id) WHERE is_current;
CREATE INDEX student_enrollments_student_year_idx ON public.student_enrollments(student_id,academic_year DESC,created_at DESC);
CREATE INDEX student_enrollments_year_idx ON public.student_enrollments(academic_year,faculty_name,department_name);

ALTER TABLE public.students ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.students FORCE ROW LEVEL SECURITY;
ALTER TABLE public.student_enrollments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.student_enrollments FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.students,public.student_enrollments FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON TABLE public.students,public.student_enrollments TO authenticated;
CREATE POLICY students_select_permission ON public.students FOR SELECT TO authenticated
 USING((SELECT auth.uid()) IS NOT NULL AND public.has_permission('student_finance','view'));
CREATE POLICY student_enrollments_select_permission ON public.student_enrollments FOR SELECT TO authenticated
 USING((SELECT auth.uid()) IS NOT NULL AND public.has_permission('student_finance','view'));

CREATE FUNCTION public.audit_student_finance_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_fields text[];
DECLARE v_student_id uuid;
BEGIN
 IF TG_TABLE_NAME='students' THEN
  v_student_id:=NEW.id;
  IF TG_OP='INSERT' THEN
   v_fields:=ARRAY['student_number','full_name','full_name_ku','full_name_ar','email','phone','admission_date'];
  ELSE
   v_fields:=array_remove(ARRAY[
    CASE WHEN NEW.student_number IS DISTINCT FROM OLD.student_number THEN 'student_number' END,
    CASE WHEN NEW.full_name IS DISTINCT FROM OLD.full_name THEN 'full_name' END,
    CASE WHEN NEW.full_name_ku IS DISTINCT FROM OLD.full_name_ku THEN 'full_name_ku' END,
    CASE WHEN NEW.full_name_ar IS DISTINCT FROM OLD.full_name_ar THEN 'full_name_ar' END,
    CASE WHEN NEW.email IS DISTINCT FROM OLD.email THEN 'email' END,
    CASE WHEN NEW.phone IS DISTINCT FROM OLD.phone THEN 'phone' END,
    CASE WHEN NEW.admission_date IS DISTINCT FROM OLD.admission_date THEN 'admission_date' END,
    CASE WHEN NEW.archived_at IS DISTINCT FROM OLD.archived_at THEN 'archive_status' END
   ],NULL);
  END IF;
  IF TG_OP='INSERT' OR cardinality(v_fields)>0 THEN
   INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values,old_values)
   VALUES(auth.uid(),CASE WHEN TG_OP='INSERT' THEN 'STUDENT_CREATED' ELSE CASE WHEN NEW.archived_at IS DISTINCT FROM OLD.archived_at THEN 'STUDENT_ARCHIVED' ELSE 'STUDENT_UPDATED' END END,
    'student_finance','students',NEW.id,
    CASE WHEN TG_OP='INSERT' THEN 'Student record created' WHEN NEW.archived_at IS DISTINCT FROM OLD.archived_at THEN 'Student record archived' ELSE 'Student record updated' END,
    jsonb_build_object('changed_fields',to_jsonb(v_fields)),
    CASE WHEN TG_OP='UPDATE' THEN jsonb_build_object('changed_fields',to_jsonb(v_fields)) ELSE NULL END);
  END IF;
 ELSE
  v_student_id:=NEW.student_id;
  IF TG_OP='INSERT' THEN
   v_fields:=ARRAY['academic_year','faculty_name','department_name','study_level','study_mode','enrollment_start_date','enrollment_end_date','is_current'];
  ELSE
   v_fields:=array_remove(ARRAY[
    CASE WHEN NEW.academic_year IS DISTINCT FROM OLD.academic_year THEN 'academic_year' END,
    CASE WHEN NEW.faculty_name IS DISTINCT FROM OLD.faculty_name THEN 'faculty_name' END,
    CASE WHEN NEW.department_name IS DISTINCT FROM OLD.department_name THEN 'department_name' END,
    CASE WHEN NEW.study_level IS DISTINCT FROM OLD.study_level THEN 'study_level' END,
    CASE WHEN NEW.study_mode IS DISTINCT FROM OLD.study_mode THEN 'study_mode' END,
    CASE WHEN NEW.enrollment_start_date IS DISTINCT FROM OLD.enrollment_start_date THEN 'enrollment_start_date' END,
    CASE WHEN NEW.enrollment_end_date IS DISTINCT FROM OLD.enrollment_end_date THEN 'enrollment_end_date' END,
    CASE WHEN NEW.is_current IS DISTINCT FROM OLD.is_current THEN 'is_current' END
   ],NULL);
  END IF;
  IF TG_OP='INSERT' OR cardinality(v_fields)>0 THEN
   INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values,old_values)
   VALUES(auth.uid(),CASE WHEN TG_OP='INSERT' THEN 'ENROLLMENT_CREATED' ELSE 'ENROLLMENT_UPDATED' END,
    'student_finance','student_enrollments',v_student_id,
    CASE WHEN TG_OP='INSERT' THEN 'Student enrollment record created' ELSE 'Student enrollment record updated' END,
    jsonb_build_object('enrollment_id',NEW.id,'changed_fields',to_jsonb(v_fields),'academic_year',NEW.academic_year),
    CASE WHEN TG_OP='UPDATE' THEN jsonb_build_object('enrollment_id',NEW.id,'changed_fields',to_jsonb(v_fields),'academic_year',OLD.academic_year) ELSE NULL END);
  END IF;
 END IF;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION public.audit_student_finance_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.audit_student_finance_change() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER students_audit_change AFTER INSERT OR UPDATE ON public.students
 FOR EACH ROW EXECUTE FUNCTION public.audit_student_finance_change();
CREATE TRIGGER student_enrollments_audit_change AFTER INSERT OR UPDATE ON public.student_enrollments
 FOR EACH ROW EXECUTE FUNCTION public.audit_student_finance_change();

CREATE FUNCTION public.set_student_finance_updated_at()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$ BEGIN NEW.updated_at:=pg_catalog.now(); RETURN NEW; END; $function$;
ALTER FUNCTION public.set_student_finance_updated_at() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.set_student_finance_updated_at() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER students_updated_at BEFORE UPDATE ON public.students
 FOR EACH ROW EXECUTE FUNCTION public.set_student_finance_updated_at();
CREATE TRIGGER student_enrollments_updated_at BEFORE UPDATE ON public.student_enrollments
 FOR EACH ROW EXECUTE FUNCTION public.set_student_finance_updated_at();

CREATE FUNCTION public.create_student_record(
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
  OR p_study_mode NOT IN('morning','parallel','evening') OR p_enrollment_start_date IS NULL OR p_is_current IS NULL
 THEN RAISE EXCEPTION 'Invalid student or enrollment details.' USING ERRCODE='22023'; END IF;
 v_start:=substring(p_academic_year,1,4)::integer; v_end:=substring(p_academic_year,6,4)::integer;
 IF v_end<>v_start+1 THEN RAISE EXCEPTION 'Academic year must use consecutive years.' USING ERRCODE='22023'; END IF;
 INSERT INTO public.students(student_number,full_name,full_name_ku,full_name_ar,email,phone,admission_date,created_by)
 VALUES(btrim(p_student_number),btrim(p_full_name),NULLIF(btrim(p_full_name_ku),''),NULLIF(btrim(p_full_name_ar),''),NULLIF(btrim(p_email),''),NULLIF(btrim(p_phone),''),p_admission_date,auth.uid())
 RETURNING id INTO v_student_id;
 IF p_is_current THEN UPDATE public.student_enrollments SET is_current=false WHERE student_id=v_student_id AND is_current; END IF;
 INSERT INTO public.student_enrollments(student_id,academic_year,faculty_name,department_name,study_level,study_mode,enrollment_start_date,is_current,created_by)
 VALUES(v_student_id,p_academic_year,btrim(p_faculty_name),btrim(p_department_name),btrim(p_study_level),p_study_mode,p_enrollment_start_date,p_is_current,auth.uid());
 RETURN v_student_id;
END;
$function$;

CREATE FUNCTION public.update_student_record(
 p_student_id uuid,p_student_number text,p_full_name text,p_full_name_ku text,p_full_name_ar text,p_email text,p_phone text,p_admission_date date
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_finance','edit') THEN
  RAISE EXCEPTION 'Student edit permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_student_id IS NULL OR p_student_number IS NULL OR length(btrim(p_student_number)) NOT BETWEEN 1 AND 50
  OR p_full_name IS NULL OR length(btrim(p_full_name)) NOT BETWEEN 1 AND 200
  OR (p_full_name_ku IS NOT NULL AND length(p_full_name_ku)>200)
  OR (p_full_name_ar IS NOT NULL AND length(p_full_name_ar)>200)
  OR (p_email IS NOT NULL AND (length(p_email)>254 OR p_email !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'))
  OR (p_phone IS NOT NULL AND length(p_phone)>50) OR p_admission_date IS NULL
 THEN RAISE EXCEPTION 'Invalid student details.' USING ERRCODE='22023'; END IF;
 UPDATE public.students SET student_number=btrim(p_student_number),full_name=btrim(p_full_name),
  full_name_ku=NULLIF(btrim(p_full_name_ku),''),full_name_ar=NULLIF(btrim(p_full_name_ar),''),
  email=NULLIF(btrim(p_email),''),phone=NULLIF(btrim(p_phone),''),admission_date=p_admission_date
 WHERE id=p_student_id AND archived_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Student not found or archived.' USING ERRCODE='P0002'; END IF;
END;
$function$;

CREATE FUNCTION public.archive_student_record(p_student_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_finance','archive') THEN
  RAISE EXCEPTION 'Student archive permission is required.' USING ERRCODE='42501';
 END IF;
 UPDATE public.students SET archived_at=now(),archived_by=auth.uid()
 WHERE id=p_student_id AND archived_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Student not found or already archived.' USING ERRCODE='P0002'; END IF;
END;
$function$;

CREATE FUNCTION public.add_student_enrollment(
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
  OR p_study_mode NOT IN('morning','parallel','evening') OR p_enrollment_start_date IS NULL OR p_is_current IS NULL
  OR (p_enrollment_end_date IS NOT NULL AND p_enrollment_end_date<p_enrollment_start_date)
 THEN RAISE EXCEPTION 'Invalid enrollment details.' USING ERRCODE='22023'; END IF;
 v_start:=substring(p_academic_year,1,4)::integer; v_end:=substring(p_academic_year,6,4)::integer;
 IF v_end<>v_start+1 THEN RAISE EXCEPTION 'Academic year must use consecutive years.' USING ERRCODE='22023'; END IF;
 PERFORM 1 FROM public.students WHERE id=p_student_id AND archived_at IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Student not found or archived.' USING ERRCODE='P0002'; END IF;
 IF p_is_current THEN UPDATE public.student_enrollments SET is_current=false WHERE student_id=p_student_id AND is_current; END IF;
 INSERT INTO public.student_enrollments(student_id,academic_year,faculty_name,department_name,study_level,study_mode,enrollment_start_date,enrollment_end_date,is_current,created_by)
 VALUES(p_student_id,p_academic_year,btrim(p_faculty_name),btrim(p_department_name),btrim(p_study_level),p_study_mode,p_enrollment_start_date,p_enrollment_end_date,p_is_current,auth.uid())
 RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE FUNCTION public.update_student_enrollment(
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
  OR p_study_mode NOT IN('morning','parallel','evening') OR p_enrollment_start_date IS NULL OR p_is_current IS NULL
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
  department_name=btrim(p_department_name),study_level=btrim(p_study_level),study_mode=p_study_mode,
  enrollment_start_date=p_enrollment_start_date,enrollment_end_date=p_enrollment_end_date,is_current=p_is_current
 WHERE id=p_enrollment_id;
END;
$function$;

ALTER FUNCTION public.create_student_record(text,text,text,text,text,text,date,text,text,text,text,text,date,boolean) OWNER TO postgres;
ALTER FUNCTION public.update_student_record(uuid,text,text,text,text,text,text,date) OWNER TO postgres;
ALTER FUNCTION public.archive_student_record(uuid) OWNER TO postgres;
ALTER FUNCTION public.add_student_enrollment(uuid,text,text,text,text,text,date,date,boolean) OWNER TO postgres;
ALTER FUNCTION public.update_student_enrollment(uuid,text,text,text,text,text,date,date,boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_student_record(text,text,text,text,text,text,date,text,text,text,text,text,date,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.update_student_record(uuid,text,text,text,text,text,text,date) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.archive_student_record(uuid) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.add_student_enrollment(uuid,text,text,text,text,text,date,date,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.update_student_enrollment(uuid,text,text,text,text,text,date,date,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.create_student_record(text,text,text,text,text,text,date,text,text,text,text,text,date,boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_student_record(uuid,text,text,text,text,text,text,date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.archive_student_record(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.add_student_enrollment(uuid,text,text,text,text,text,date,date,boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_student_enrollment(uuid,text,text,text,text,text,date,date,boolean) TO authenticated;
