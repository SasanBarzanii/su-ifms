-- Preserve imported approved awards; new submissions require a separate reviewer.
INSERT INTO public.permissions(module,action,description) VALUES
 ('student_grants','approve_awards','Independently review and decide student grant awards')
ON CONFLICT(module,action) DO NOTHING;

ALTER TABLE public.student_grant_awards
 DROP CONSTRAINT student_grant_awards_status_check,
 ALTER COLUMN status SET DEFAULT 'pending',
 ADD CONSTRAINT student_grant_awards_status_check CHECK(status IN('pending','approved','rejected','suspended','completed','cancelled')),
 ADD COLUMN decided_by uuid REFERENCES auth.users(id),
 ADD COLUMN decided_at timestamptz,
 ADD COLUMN decision_reference text,
 ADD COLUMN approval_policy_id uuid REFERENCES public.institutional_policy_settings(id),
 ADD CONSTRAINT student_grant_award_independent_decision CHECK (
   decided_by IS NULL OR (decided_by<>created_by AND decided_at IS NOT NULL
    AND length(btrim(decision_reference)) BETWEEN 1 AND 1000 AND status<>'pending')
 );
COMMENT ON COLUMN public.student_grant_awards.approval_reference IS 'Original externally documented award decision reference; not an internal approval.';
CREATE INDEX student_grant_awards_intake_scope_idx ON public.student_grant_awards(program_id,student_id,status,start_date,end_date);
CREATE TABLE private.student_grant_award_intake_locks(
 program_id uuid NOT NULL REFERENCES public.student_grant_programs(id) ON DELETE RESTRICT,
 student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE RESTRICT,
 touched_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY(program_id,student_id)
);
ALTER TABLE private.student_grant_award_intake_locks ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.student_grant_award_intake_locks FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.student_grant_award_intake_locks FROM PUBLIC,anon,authenticated,service_role;
-- Existing audit events are historical. Use submission terminology for new award intake.
DO $grant_audit_name$
DECLARE original_sql text; changed_sql text;
BEGIN
 SELECT pg_get_functiondef('public.audit_student_grant_change()'::regprocedure) INTO original_sql;
 changed_sql:=replace(original_sql,
  'v_action:=''STUDENT_GRANT_AWARDED''; v_description:=''Student grant award recorded'';',
  'v_action:=''STUDENT_GRANT_AWARD_SUBMITTED''; v_description:=''Student grant award submitted for review'';');
 IF changed_sql=original_sql THEN RAISE EXCEPTION 'Expected Student Grants audit branch was not found'; END IF;
 EXECUTE changed_sql;
END;
$grant_audit_name$;
CREATE OR REPLACE FUNCTION public.create_student_grant_award(
 p_program_id uuid,p_student_id uuid,p_enrollment_id uuid,p_award_amount numeric,p_currency text,
 p_start_date date,p_end_date date,p_eligibility_category text,p_eligibility_reference text,p_approval_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid; v_existing public.student_grant_awards; v_duplicates integer; v_program public.student_grant_programs;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','award') THEN
  RAISE EXCEPTION 'Student grant award permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_program_id IS NULL OR p_student_id IS NULL OR p_award_amount IS NULL OR p_award_amount<=0 OR p_award_amount>=10000000000000000 OR trunc(p_award_amount,2)<>p_award_amount
  OR p_currency IS NULL OR p_currency !~ '^[A-Z]{3}$' OR p_start_date IS NULL OR NOT isfinite(p_start_date) OR (p_end_date IS NOT NULL AND (p_end_date<p_start_date OR NOT isfinite(p_end_date)))
  OR (p_eligibility_category IS NOT NULL AND length(btrim(p_eligibility_category))>200)
  OR p_eligibility_reference IS NULL OR length(btrim(p_eligibility_reference)) NOT BETWEEN 1 AND 1000
  OR p_approval_reference IS NULL OR length(btrim(p_approval_reference)) NOT BETWEEN 1 AND 1000
 THEN RAISE EXCEPTION 'Invalid student grant award details.' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_program FROM public.student_grant_programs WHERE id=p_program_id FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Grant programme not found.' USING ERRCODE='P0002'; END IF;
 PERFORM 1 FROM public.students WHERE id=p_student_id AND archived_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active student record not found.' USING ERRCODE='P0002'; END IF;
 -- A row write, not just an advisory lock, prevents stale repeatable-read snapshots
 -- from admitting concurrent duplicates.
 INSERT INTO private.student_grant_award_intake_locks(program_id,student_id) VALUES(p_program_id,p_student_id)
 ON CONFLICT(program_id,student_id) DO UPDATE SET touched_at=clock_timestamp();
 SELECT count(*) INTO v_duplicates FROM public.student_grant_awards w
 WHERE w.program_id=p_program_id AND w.student_id=p_student_id
   AND lower(btrim(w.approval_reference))=lower(btrim(p_approval_reference));
 IF v_duplicates>1 THEN
  RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='GRANT_AWARD_LEGACY_DUPLICATES_REQUIRE_REVIEW';
 ELSIF v_duplicates=1 THEN
  SELECT * INTO v_existing FROM public.student_grant_awards w
  WHERE w.program_id=p_program_id AND w.student_id=p_student_id
   AND lower(btrim(w.approval_reference))=lower(btrim(p_approval_reference));
  IF ROW(v_existing.enrollment_id,v_existing.award_amount,v_existing.currency,v_existing.start_date,v_existing.end_date,
       v_existing.eligibility_category,v_existing.eligibility_reference) IS NOT DISTINCT FROM
     ROW(p_enrollment_id,p_award_amount,p_currency,p_start_date,p_end_date,
       NULLIF(btrim(p_eligibility_category),''),btrim(p_eligibility_reference)) THEN RETURN v_existing.id; END IF;
  RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='GRANT_AWARD_REFERENCE_CONFLICT';
 END IF;
 IF v_program.status<>'active' THEN RAISE EXCEPTION 'Active grant programme not found.' USING ERRCODE='P0002'; END IF;
 IF EXISTS(SELECT 1 FROM public.student_grant_awards w WHERE w.program_id=p_program_id AND w.student_id=p_student_id
   AND w.status IN ('pending','approved','suspended','completed')
   AND daterange(w.start_date,w.end_date,'[]') && daterange(p_start_date,p_end_date,'[]')) THEN
  RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='GRANT_AWARD_OVERLAPPING_ENTITLEMENT';
 END IF;
 IF NOT private.student_grant_policy_option_allowed('currencies',p_currency,p_start_date) THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 IF p_currency<>v_program.currency OR p_start_date<v_program.effective_from OR
  (v_program.effective_to IS NOT NULL AND (p_start_date>v_program.effective_to OR p_end_date IS NULL OR p_end_date>v_program.effective_to)) THEN
  RAISE EXCEPTION 'Award currency or dates do not match the grant programme.' USING ERRCODE='22023';
 END IF;

 IF p_enrollment_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.student_enrollments WHERE id=p_enrollment_id AND student_id=p_student_id) THEN
  RAISE EXCEPTION 'Enrollment does not belong to the selected student.' USING ERRCODE='22023'; END IF;
 IF v_program.academic_year IS NOT NULL AND (p_enrollment_id IS NULL OR NOT EXISTS(
  SELECT 1 FROM public.student_enrollments WHERE id=p_enrollment_id AND student_id=p_student_id AND academic_year=v_program.academic_year
 )) THEN RAISE EXCEPTION 'A matching academic-year enrollment is required for this grant programme.' USING ERRCODE='22023'; END IF;
 INSERT INTO public.student_grant_awards(program_id,student_id,enrollment_id,award_amount,currency,start_date,end_date,
  eligibility_category,eligibility_reference,approval_reference,created_by,status)
 VALUES(p_program_id,p_student_id,p_enrollment_id,p_award_amount,p_currency,p_start_date,p_end_date,
  NULLIF(btrim(p_eligibility_category),''),btrim(p_eligibility_reference),btrim(p_approval_reference),auth.uid(),'pending') RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE FUNCTION public.decide_student_grant_award(p_award_id uuid,p_decision text,p_evidence text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_award public.student_grant_awards; v_program public.student_grant_programs; v_actor uuid:=auth.uid(); v_policy uuid;
BEGIN
 IF v_actor IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view')
  OR NOT public.has_permission('student_grants','approve_awards') THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Independent grant award approval permission is required.';
 END IF;
 IF p_award_id IS NULL OR p_decision IS NULL OR p_decision NOT IN('approved','rejected') OR p_evidence IS NULL
  OR length(btrim(p_evidence)) NOT BETWEEN 1 AND 1000 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Provide an award decision and supporting evidence.';
 END IF;
 SELECT * INTO v_award FROM public.student_grant_awards WHERE id=p_award_id;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='The grant award was not found.'; END IF;
 -- Same lock order as submission: programme, student, intake guard, award.
 SELECT * INTO v_program FROM public.student_grant_programs WHERE id=v_award.program_id FOR SHARE;
 PERFORM 1 FROM public.students WHERE id=v_award.student_id FOR SHARE;
 INSERT INTO private.student_grant_award_intake_locks(program_id,student_id)
 VALUES(v_award.program_id,v_award.student_id) ON CONFLICT(program_id,student_id) DO UPDATE SET touched_at=clock_timestamp();
 SELECT * INTO v_award FROM public.student_grant_awards WHERE id=p_award_id FOR UPDATE;
 IF v_award.status=p_decision AND v_award.decided_by=v_actor AND v_award.decision_reference=btrim(p_evidence) THEN
  RETURN p_award_id;
 END IF;
 IF v_award.created_by=v_actor THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='The award maker cannot decide their own award.';
 END IF;
 IF v_award.status<>'pending' THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Only a pending award can be decided.'; END IF;
 IF p_decision='approved' THEN
  IF v_program.status<>'active' OR NOT EXISTS(SELECT 1 FROM public.students s WHERE s.id=v_award.student_id AND s.archived_at IS NULL) THEN
   RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='An active programme and student are required for award approval.';
  END IF;
  IF v_award.enrollment_id IS NOT NULL OR v_program.academic_year IS NOT NULL THEN
   PERFORM 1 FROM public.student_enrollments e WHERE e.id=v_award.enrollment_id AND e.student_id=v_award.student_id
    AND (v_program.academic_year IS NULL OR e.academic_year=v_program.academic_year) FOR SHARE;
   IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='The matching enrollment is required for award approval.'; END IF;
  END IF;
  SELECT id INTO v_policy FROM private.effective_institutional_policy('student_grants.options',v_award.start_date);
  IF v_policy IS NULL OR NOT private.student_grant_policy_option_allowed('currencies',v_award.currency,v_award.start_date)
   OR private.student_grant_frequency_requires_period(v_program.payment_frequency,v_award.start_date) IS NULL THEN
   RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED';
  END IF;
  IF EXISTS(SELECT FROM public.student_grant_awards x WHERE x.id<>v_award.id AND x.program_id=v_award.program_id
    AND x.student_id=v_award.student_id AND x.status IN ('approved','suspended','completed')
    AND daterange(x.start_date,x.end_date,'[]') && daterange(v_award.start_date,v_award.end_date,'[]')) THEN
   RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='GRANT_AWARD_OVERLAPPING_ENTITLEMENT';
  END IF;
 END IF;
 UPDATE public.student_grant_awards SET status=p_decision,decided_by=v_actor,decided_at=now(),
  decision_reference=btrim(p_evidence),approval_policy_id=v_policy WHERE id=p_award_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(v_actor,'GRANT_AWARD_'||upper(p_decision),'student_grants','student_grant_awards',p_award_id,'Independent award decision recorded.',
  jsonb_build_object('status',p_decision,'evidence_reference',btrim(p_evidence),'policy_id',v_policy));
 RETURN p_award_id;
END;
$$;
ALTER FUNCTION public.decide_student_grant_award(uuid,text,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.decide_student_grant_award(uuid,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.decide_student_grant_award(uuid,text,text) TO authenticated;
