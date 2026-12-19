-- Student Finance and Tuition: explicit fee schedule approval and effective-date enforcement.
-- Fee schedule revisions are additive; assessed accounts and issued receipts remain immutable.

INSERT INTO public.permissions(module,action,description) VALUES
 ('tuition','approve_schedules','Approve and activate versioned tuition fee schedules')
ON CONFLICT(module,action) DO NOTHING;

ALTER TABLE public.tuition_fee_schedules
 ADD COLUMN approval_reference varchar(120),
 ADD COLUMN approved_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 ADD COLUMN approved_at timestamptz;

CREATE INDEX tuition_fee_schedule_approval_idx
 ON public.tuition_fee_schedules(status,approved_at DESC,academic_year);

-- Remove the former one-argument activation entry point so it cannot bypass approval.
REVOKE ALL ON FUNCTION public.activate_tuition_fee_schedule(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.activate_tuition_fee_schedule(p_id uuid,p_approval_reference text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE
 v public.tuition_fee_schedules%ROWTYPE;
 v_previous public.tuition_fee_schedules%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','approve_schedules') THEN
  RAISE EXCEPTION 'Fee schedule approval permission required' USING ERRCODE='42501';
 END IF;
 IF p_approval_reference IS NULL OR length(btrim(p_approval_reference)) NOT BETWEEN 1 AND 120 THEN
  RAISE EXCEPTION 'A valid approval reference is required' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v FROM public.tuition_fee_schedules WHERE id=p_id AND status='draft' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Draft fee schedule not found' USING ERRCODE='P0002'; END IF;
 IF v.effective_to IS NOT NULL AND v.effective_to<v.effective_from THEN
  RAISE EXCEPTION 'Invalid fee schedule effective period' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_previous FROM public.tuition_fee_schedules
 WHERE academic_year=v.academic_year AND lower(faculty_name)=lower(v.faculty_name)
  AND lower(department_name)=lower(v.department_name) AND study_level=v.study_level
  AND study_mode=v.study_mode AND status='active'
 FOR UPDATE;
 UPDATE public.tuition_fee_schedules SET status='superseded'
 WHERE academic_year=v.academic_year AND lower(faculty_name)=lower(v.faculty_name)
  AND lower(department_name)=lower(v.department_name) AND study_level=v.study_level
  AND study_mode=v.study_mode AND status='active';
 UPDATE public.tuition_fee_schedules
 SET status='active',approval_reference=btrim(p_approval_reference),
     approved_by=auth.uid(),approved_at=pg_catalog.now()
 WHERE id=p_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,old_values,new_values)
 VALUES(auth.uid(),'TUITION_FEE_SCHEDULE_APPROVED','tuition','tuition_fee_schedules',p_id,
  'Versioned tuition fee schedule approved and activated',
  CASE WHEN v_previous.id IS NULL THEN NULL ELSE jsonb_build_object(
   'previous_schedule_id',v_previous.id,'previous_version',v_previous.version,
   'previous_annual_fee',v_previous.annual_fee::text,'previous_currency',v_previous.currency) END,
  jsonb_build_object('academic_year',v.academic_year,'version',v.version,
   'annual_fee',v.annual_fee::text,'currency',v.currency,'study_level',v.study_level,
   'study_mode',v.study_mode,'effective_from',v.effective_from,
   'effective_to',v.effective_to,'approval_reference',btrim(p_approval_reference)));
END;
$function$;
ALTER FUNCTION public.activate_tuition_fee_schedule(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.activate_tuition_fee_schedule(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.activate_tuition_fee_schedule(uuid,text) TO authenticated;

-- Assessment uses the schedule whose effective period covers the enrollment start date.
-- The account copies the fee amount/currency; later price revisions never rewrite it.
CREATE OR REPLACE FUNCTION public.assess_student_tuition(p_student uuid,p_schedule uuid,p_plan uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE
 e public.student_enrollments%ROWTYPE;
 s public.tuition_fee_schedules%ROWTYPE;
 pl public.tuition_installment_plans%ROWTYPE;
 v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','create_accounts') THEN
  RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';
 END IF;
 SELECT * INTO e FROM public.student_enrollments
 WHERE student_id=p_student AND is_current FOR UPDATE;
 SELECT * INTO s FROM public.tuition_fee_schedules
 WHERE id=p_schedule AND status='active' FOR SHARE;
 SELECT * INTO pl FROM public.tuition_installment_plans
 WHERE id=p_plan AND status='active' AND academic_year=e.academic_year FOR SHARE;
 IF e.id IS NULL OR s.id IS NULL OR pl.id IS NULL
  OR s.approval_reference IS NULL OR s.approved_by IS NULL OR s.approved_at IS NULL
  OR s.academic_year<>e.academic_year OR s.faculty_name<>e.faculty_name
  OR s.department_name<>e.department_name OR s.study_level<>e.study_level
  OR s.study_mode<>e.study_mode
  OR e.enrollment_start_date<s.effective_from
  OR (s.effective_to IS NOT NULL AND e.enrollment_start_date>s.effective_to)
 THEN
  RAISE EXCEPTION 'An approved active fee schedule and plan must match the enrollment and its effective period' USING ERRCODE='22023';
 END IF;
 IF EXISTS(SELECT 1 FROM public.student_tuition_accounts WHERE enrollment_id=e.id) THEN
  RAISE EXCEPTION 'Tuition already assessed for this enrollment' USING ERRCODE='23505';
 END IF;
 IF (SELECT sum(percentage) FROM public.tuition_installment_plan_lines WHERE plan_id=pl.id)<>100 THEN
  RAISE EXCEPTION 'Plan percentages must total 100' USING ERRCODE='22023';
 END IF;
 INSERT INTO public.student_tuition_accounts(student_id,enrollment_id,fee_schedule_id,plan_id,academic_year,annual_fee,currency,assessed_by)
 VALUES(p_student,e.id,s.id,pl.id,e.academic_year,s.annual_fee,s.currency,auth.uid()) RETURNING id INTO v_id;
 WITH plan_lines AS(
  SELECT l.*,row_number() OVER(ORDER BY l.sequence_no) rn,count(*) OVER() line_count
  FROM public.tuition_installment_plan_lines l WHERE l.plan_id=pl.id
 ), amounts AS(
  SELECT sequence_no,label,due_date,
   CASE WHEN rn=line_count THEN s.annual_fee-coalesce(sum(round(s.annual_fee*percentage/100,2)) OVER(ORDER BY sequence_no ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING),0)
        ELSE round(s.annual_fee*percentage/100,2) END amount
  FROM plan_lines
 )
 INSERT INTO public.tuition_installments(account_id,sequence_no,label,due_date,original_amount,currency)
 SELECT v_id,sequence_no,label,due_date,amount,s.currency FROM amounts ORDER BY sequence_no;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'TUITION_ASSESSED','tuition','student_tuition_accounts',v_id,
  'Student tuition assessed',jsonb_build_object('student_id',p_student,
  'academic_year',e.academic_year,'fee_schedule_id',s.id,'fee_schedule_version',s.version,
  'annual_fee',s.annual_fee::text,'currency',s.currency));
 RETURN v_id;
END;
$function$;
ALTER FUNCTION public.assess_student_tuition(uuid,uuid,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.assess_student_tuition(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.assess_student_tuition(uuid,uuid,uuid) TO authenticated;


-- New schedules can have a bounded effective period. The legacy signature is
-- revoked so every new schedule records both ends of its effective window.
REVOKE ALL ON FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,text)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.create_tuition_fee_schedule(
 p_year text,p_faculty text,p_department text,p_level text,p_mode text,
 p_fee numeric,p_currency text,p_effective date,p_effective_to date,p_source text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $function$
DECLARE v_id uuid;v_version int;v_lock_key bigint;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','manage_schedules') THEN
  RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';
 END IF;
 IF p_year !~ '^[0-9]{4}-[0-9]{4}$'
  OR substring(p_year,6,4)::int<>substring(p_year,1,4)::int+1
  OR length(btrim(p_faculty)) NOT BETWEEN 1 AND 200
  OR length(btrim(p_department)) NOT BETWEEN 1 AND 200
  OR length(btrim(p_level)) NOT BETWEEN 1 AND 60
  OR p_mode NOT IN('morning','parallel','evening')
  OR p_fee IS NULL OR p_fee<=0 OR p_currency NOT IN('IQD','USD')
  OR p_effective IS NULL OR (p_effective_to IS NOT NULL AND p_effective_to<p_effective)
  OR (p_source IS NOT NULL AND length(p_source)>1000)
 THEN RAISE EXCEPTION 'Invalid fee schedule' USING ERRCODE='22023'; END IF;
 v_lock_key:=pg_catalog.hashtextextended(concat_ws('|',p_year,lower(btrim(p_faculty)),
  lower(btrim(p_department)),btrim(p_level),p_mode),0);
 PERFORM pg_catalog.pg_advisory_xact_lock(v_lock_key);
 SELECT coalesce(max(version),0)+1 INTO v_version FROM public.tuition_fee_schedules
 WHERE academic_year=p_year AND lower(faculty_name)=lower(btrim(p_faculty))
  AND lower(department_name)=lower(btrim(p_department)) AND study_level=btrim(p_level)
  AND study_mode=p_mode;
 INSERT INTO public.tuition_fee_schedules(
  academic_year,faculty_name,department_name,study_level,study_mode,annual_fee,currency,
  effective_from,effective_to,source_reference,version,created_by)
 VALUES(p_year,btrim(p_faculty),btrim(p_department),btrim(p_level),p_mode,p_fee,p_currency,
  p_effective,p_effective_to,nullif(btrim(p_source),''),v_version,auth.uid())
 RETURNING id INTO v_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'TUITION_FEE_SCHEDULE_CREATED','tuition','tuition_fee_schedules',v_id,
  'Tuition fee schedule created',jsonb_build_object('academic_year',p_year,'version',v_version,
  'study_mode',p_mode,'study_level',btrim(p_level),'annual_fee',p_fee::text,
  'currency',p_currency,'effective_from',p_effective,'effective_to',p_effective_to,
  'source_reference',p_source));
 RETURN v_id;
END;
$function$;
ALTER FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,date,text)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,date,text)
 TO authenticated;
