-- Approved policy versions replace earlier versions from their own effective start.
-- Select precedence before checking expiry: expiry never revives an earlier policy.
-- Do not rewrite stored policy versions, financial records, or their policy IDs.
CREATE INDEX institutional_policy_timeline_idx
 ON public.institutional_policy_settings (setting_key, approved_at DESC, version DESC, effective_from)
 WHERE status IN ('active','superseded') AND approved_at IS NOT NULL;

CREATE FUNCTION private.effective_institutional_policy(p_setting_key text,p_on_date date)
RETURNS SETOF public.institutional_policy_settings
LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $policy$
 SELECT selected.* FROM (
   SELECT s.* FROM public.institutional_policy_settings s
   WHERE p_on_date IS NOT NULL AND s.setting_key=p_setting_key
     AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
     AND s.approved_by IS NOT NULL AND s.approved_by<>s.created_by
     AND s.effective_from<=p_on_date
   ORDER BY s.approved_at DESC,s.version DESC
   LIMIT 1
 ) selected
 WHERE selected.effective_to IS NULL OR selected.effective_to>=p_on_date;
$policy$;
REVOKE ALL ON FUNCTION private.effective_institutional_policy(text,date) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.institutional_policy_for_period(p_setting_key text,p_from date,p_to date)
RETURNS SETOF public.institutional_policy_settings
LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $period$
 SELECT s.* FROM private.effective_institutional_policy(p_setting_key,p_from) s
 WHERE (p_to IS NULL OR p_to>=p_from)
   AND (s.effective_to IS NULL OR (p_to IS NOT NULL AND s.effective_to>=p_to))
   AND NOT EXISTS (
     SELECT 1 FROM public.institutional_policy_settings newer
     WHERE newer.setting_key=p_setting_key
       AND newer.status IN ('active','superseded') AND newer.approved_at IS NOT NULL
       AND newer.approved_by IS NOT NULL AND newer.approved_by<>newer.created_by
       AND (newer.approved_at,newer.version)>(s.approved_at,s.version)
       AND newer.effective_from>p_from
       AND (p_to IS NULL OR newer.effective_from<=p_to)
   );
$period$;
REVOKE ALL ON FUNCTION private.institutional_policy_for_period(text,date,date) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.policy_settings_approve(p_setting_id uuid,p_approval_reference text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $policy$
DECLARE v_draft public.institutional_policy_settings%ROWTYPE; v_key text; v_now timestamptz;
BEGIN
 IF (SELECT auth.uid()) IS NULL OR NOT public.has_permission('policy_settings','approve') THEN
  RAISE EXCEPTION 'You do not have permission to approve institutional settings.' USING ERRCODE='42501';
 END IF;
 SELECT setting_key INTO v_key FROM public.institutional_policy_settings WHERE id=p_setting_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an existing draft can be approved.'; END IF;
 -- Serialize competing approvals for this setting before taking a row lock.
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_key,0));
 SELECT * INTO v_draft FROM public.institutional_policy_settings WHERE id=p_setting_id FOR UPDATE;
 IF NOT FOUND OR v_draft.status<>'draft' THEN RAISE EXCEPTION 'Only an existing draft can be approved.'; END IF;
 IF v_draft.created_by=(SELECT auth.uid()) THEN RAISE EXCEPTION 'The draft creator cannot approve the same draft.' USING ERRCODE='42501'; END IF;
 IF NULLIF(btrim(p_approval_reference),'') IS NULL OR length(btrim(p_approval_reference))>300 THEN
  RAISE EXCEPTION 'A valid approval reference is required.';
 END IF;
 IF v_draft.value_text IS NULL OR v_draft.effective_from IS NULL THEN
  RAISE EXCEPTION 'Enter a value and effective start date before approval.';
 END IF;
 IF EXISTS (
   SELECT 1 FROM public.institutional_policy_settings newer WHERE newer.setting_key=v_key
     AND newer.status IN ('active','superseded') AND newer.approved_at IS NOT NULL
     AND newer.version>v_draft.version
 ) THEN
   RAISE EXCEPTION 'A newer version was already approved. Create and approve a new draft to replace it.' USING ERRCODE='23514';
 END IF;
 -- Preserve declared dates so an already linked transaction can validate its
 -- original policy. Operational selection comes only from the current timeline.
 v_now := pg_catalog.clock_timestamp();
 UPDATE public.institutional_policy_settings SET status='superseded'
 WHERE setting_key=v_key AND status='active' AND (effective_to IS NULL OR effective_to>=v_draft.effective_from);
 UPDATE public.institutional_policy_settings
 SET status='active',approved_by=(SELECT auth.uid()),approved_at=v_now,approval_reference=btrim(p_approval_reference)
 WHERE id=p_setting_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,old_values,new_values)
 VALUES((SELECT auth.uid()),'approve_activate','policy_settings','institutional_policy_settings',p_setting_id,'Approved and activated an institutional setting version.',
 jsonb_build_object('status','draft'),jsonb_build_object('status','active','setting_key',v_key,'version',v_draft.version,
 'effective_from',v_draft.effective_from,'effective_to',v_draft.effective_to,'approval_reference',btrim(p_approval_reference)));
END
$policy$;

-- Route new, date-based lookups through the canonical timeline. Pinned lookups
-- on previously recorded policy IDs do not use the operational timeline.

-- private.student_grant_policy_options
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
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('student_grants.options',p_on_date) effective)
      AND s.status IN ('active','superseded')
      AND s.effective_from <= p_on_date
      AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
    ORDER BY s.effective_from DESC, s.version DESC
    LIMIT 1
  ), '{}'::jsonb);
$function$;

-- private.procurement_policy_options
CREATE OR REPLACE FUNCTION private.procurement_policy_options(p_on_date date)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT COALESCE((
    SELECT CASE
      WHEN s.value_type = 'json' AND jsonb_typeof(s.value_text::jsonb) = 'object'
        THEN s.value_text::jsonb
      ELSE '{}'::jsonb
    END
    FROM public.institutional_policy_settings AS s
    WHERE s.setting_key = 'procurement.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('procurement.options',p_on_date) effective)
      AND s.status IN ('active','superseded')
      AND s.effective_from <= p_on_date
      AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
    ORDER BY s.effective_from DESC, s.version DESC
    LIMIT 1
  ), '{}'::jsonb);
$function$;

-- private.expense_policy_options
CREATE OR REPLACE FUNCTION private.expense_policy_options(p_on_date date)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $function$
 SELECT COALESCE((
  SELECT CASE WHEN s.value_type='json' AND jsonb_typeof(s.value_text::jsonb)='object'
    THEN s.value_text::jsonb ELSE '{}'::jsonb END
  FROM public.institutional_policy_settings s
  WHERE s.setting_key='expenses.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('expenses.options',p_on_date) effective)
   AND s.status IN('active','superseded')
   AND s.effective_from<=p_on_date
   AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
 ),'{}'::jsonb);
$function$;

-- private.asset_policy_options
CREATE OR REPLACE FUNCTION private.asset_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $fn$
 SELECT COALESCE((
  SELECT CASE WHEN s.value_type='json' AND jsonb_typeof(s.value_text::jsonb)='object'
   THEN s.value_text::jsonb ELSE '{}'::jsonb END
  FROM public.institutional_policy_settings s
  WHERE s.setting_key='assets.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('assets.options',p_on_date) effective)
   AND s.status IN('active','superseded')
   AND s.effective_from<=p_on_date
   AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
 ),'{}'::jsonb);
$fn$;

-- private.hr_policy_options
CREATE OR REPLACE FUNCTION private.hr_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$
 SELECT COALESCE((SELECT s.value_text::jsonb FROM public.institutional_policy_settings s
 WHERE s.setting_key='hr.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('hr.options',p_on_date) effective) AND s.status IN('active','superseded') AND s.value_type='json'
 AND s.effective_from<=p_on_date AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1),'{}'::jsonb)
$$;

-- private.hr_leave_entitlement_rule
CREATE OR REPLACE FUNCTION private.hr_leave_entitlement_rule(p_on_date date,p_leave_type text,p_unit text)
RETURNS TABLE(policy_id uuid,allow_manual_adjustments boolean,allow_leave_deduction boolean,allow_negative_balance boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$
 SELECT s.id,
        COALESCE((r->>'allow_manual_adjustments')::boolean,false),
        COALESCE((r->>'allow_leave_deduction')::boolean,false),
        COALESCE((r->>'allow_negative_balance')::boolean,false)
 FROM public.institutional_policy_settings s
 CROSS JOIN LATERAL jsonb_array_elements(
   CASE WHEN s.setting_key='hr.options' AND s.value_type='json' AND s.value_text IS NOT NULL
        THEN CASE WHEN jsonb_typeof((s.value_text::jsonb)->'leave_entitlement_rules')='array'
                  THEN (s.value_text::jsonb)->'leave_entitlement_rules' ELSE '[]'::jsonb END
        ELSE '[]'::jsonb END
 ) r
 WHERE s.setting_key='hr.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('hr.options',p_on_date) effective) AND s.status IN('active','superseded')
   AND s.value_type='json' AND s.effective_from<=p_on_date
   AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
   AND r->>'leave_type'=p_leave_type AND r->>'measurement_unit'=p_unit
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

-- private.hr_leave_accrual_rule
CREATE OR REPLACE FUNCTION private.hr_leave_accrual_rule(p_on_date date,p_leave_type text,p_unit text)
RETURNS TABLE(policy_id uuid,rule jsonb)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$
 SELECT s.id,r
 FROM public.institutional_policy_settings s
 CROSS JOIN LATERAL jsonb_array_elements(
  CASE WHEN s.value_type='json' AND s.value_text IS NOT NULL
       THEN CASE WHEN jsonb_typeof((s.value_text::jsonb)->'leave_entitlement_rules')='array'
                 THEN (s.value_text::jsonb)->'leave_entitlement_rules' ELSE '[]'::jsonb END
       ELSE '[]'::jsonb END
 ) r
 WHERE s.setting_key='hr.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('hr.options',p_on_date) effective) AND s.status IN('active','superseded')
  AND s.effective_from<=p_on_date AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  AND r->>'leave_type'=p_leave_type AND r->>'measurement_unit'=p_unit
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

-- private.validate_hr_performance_review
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
 WHERE s.setting_key='hr.options'
   AND s.id=(SELECT effective.id FROM private.institutional_policy_for_period('hr.options',NEW.period_start,NEW.period_end) effective) AND s.status IN('active','superseded') AND s.value_type='json'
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

-- private.create_hr_leave_expiry_batch
CREATE OR REPLACE FUNCTION private.create_hr_leave_expiry_batch(p_leave_type text,p_measurement_unit text,p_as_of_date date,p_notes text DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_policy uuid; v_batch uuid; v_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','manage_leave_expiry') THEN
  RAISE EXCEPTION 'You do not have permission to create leave expiry batches.' USING ERRCODE='42501';
 END IF;
 IF p_as_of_date IS NULL OR p_as_of_date>current_date OR p_leave_type IS NULL OR length(btrim(p_leave_type)) NOT BETWEEN 1 AND 100
  OR p_measurement_unit IS NULL OR length(btrim(p_measurement_unit)) NOT BETWEEN 1 AND 100
  OR (p_notes IS NOT NULL AND length(p_notes)>2000) THEN RAISE EXCEPTION 'Enter a valid leave type, unit and an expiry review date no later than today.'; END IF;
 SELECT s.id INTO v_policy FROM public.institutional_policy_settings s
 WHERE s.setting_key='hr.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('hr.options',p_as_of_date) effective) AND s.status IN('active','superseded')
  AND s.effective_from<=p_as_of_date AND (s.effective_to IS NULL OR s.effective_to>=p_as_of_date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF v_policy IS NULL THEN RAISE EXCEPTION 'An approved HR policy must cover this expiry review date.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_leave_type||':'||p_measurement_unit||':expiry:'||p_as_of_date::text,0));
 IF EXISTS(SELECT 1 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
  WHERE b.leave_type=btrim(p_leave_type) AND b.measurement_unit=btrim(p_measurement_unit) AND b.as_of_date=p_as_of_date
  AND (d.id IS NULL OR d.decision='approved')) THEN
  RAISE EXCEPTION 'A pending or approved expiry batch already exists for this date and leave type.';
 END IF;
 INSERT INTO public.hr_leave_expiry_batches(leave_type,measurement_unit,as_of_date,policy_setting_id,notes,created_by)
 VALUES(btrim(p_leave_type),btrim(p_measurement_unit),p_as_of_date,v_policy,NULLIF(btrim(p_notes),''),auth.uid()) RETURNING id INTO v_batch;
 INSERT INTO public.hr_leave_expiry_batch_items(batch_id,lot_id,employee_id,grant_date,expires_on,available_units)
 SELECT v_batch,l.id,l.employee_id,l.grant_date,l.expires_on,
  l.granted_units-COALESCE((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0)
 FROM public.hr_leave_balance_lots l
 WHERE l.leave_type=btrim(p_leave_type) AND l.measurement_unit=btrim(p_measurement_unit)
  AND NOT l.legacy_opening AND l.expires_on<=p_as_of_date
  AND l.granted_units>COALESCE((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0);
 GET DIAGNOSTICS v_count=ROW_COUNT;
 IF v_count=0 THEN RAISE EXCEPTION 'No unexpired eligible grant lots were found for this date.'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'create_leave_expiry_batch','hr','hr_leave_expiry_batches',v_batch,'Created a leave expiry review batch.',
 jsonb_build_object('leave_type',p_leave_type,'measurement_unit',p_measurement_unit,'as_of_date',p_as_of_date,'lot_count',v_count,'policy_setting_id',v_policy));
 RETURN v_batch;
END $$;

-- public.attendance_policy_options
CREATE OR REPLACE FUNCTION public.attendance_policy_options(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT(
  public.has_permission('attendance','view') OR
  public.has_permission('attendance','manage_schedules') OR
  public.has_permission('attendance','approve_schedules') OR
  public.has_permission('attendance','manage_assignments') OR
  public.has_permission('attendance','approve_assignments') OR
  public.has_permission('attendance','manage_calendars') OR
  public.has_permission('attendance','approve_calendars') OR
  public.has_permission('attendance','manage_calendar_assignments') OR
  public.has_permission('attendance','approve_calendar_assignments')
 ) THEN
  RAISE EXCEPTION 'Attendance policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 RETURN COALESCE((
  SELECT s.value_text::jsonb FROM public.institutional_policy_settings s
  WHERE s.setting_key='attendance.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('attendance.options',p_on_date) effective) AND s.status IN('active','superseded')
   AND s.value_type='json' AND s.effective_from<=p_on_date
   AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
 ),'{}'::jsonb);
END $$;

-- public.attendance_policy_context
CREATE OR REPLACE FUNCTION public.attendance_policy_context(p_effective_from date,p_effective_to date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_setting public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR p_effective_from IS NULL OR
  (p_effective_to IS NOT NULL AND p_effective_to<p_effective_from) OR NOT(
   public.has_permission('attendance','view') OR
   public.has_permission('attendance','manage_schedules') OR
   public.has_permission('attendance','approve_schedules') OR
   public.has_permission('attendance','manage_assignments') OR
   public.has_permission('attendance','approve_assignments') OR
   public.has_permission('attendance','record') OR
   public.has_permission('attendance','review') OR
   public.has_permission('attendance','correct') OR
   public.has_permission('attendance','approve_corrections') OR
   public.has_permission('attendance','manage_calendars') OR
   public.has_permission('attendance','approve_calendars') OR
   public.has_permission('attendance','manage_calendar_assignments') OR
   public.has_permission('attendance','approve_calendar_assignments')
  ) THEN
  RAISE EXCEPTION 'Attendance policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_setting FROM public.institutional_policy_settings s
 WHERE s.setting_key='attendance.options'
   AND s.id=(SELECT effective.id FROM private.institutional_policy_for_period('attendance.options',p_effective_from,p_effective_to) effective) AND s.status IN('active','superseded')
  AND s.value_type='json' AND s.effective_from<=p_effective_from
  AND ((p_effective_to IS NULL AND s.effective_to IS NULL) OR
       (p_effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=p_effective_to)))
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'One approved Attendance policy version must cover the entire effective period.'; END IF;
 RETURN jsonb_build_object('id',v_setting.id,'options',v_setting.value_text::jsonb);
END $$;

-- private.validate_attendance_shared_schedule_decision
CREATE OR REPLACE FUNCTION private.validate_attendance_shared_schedule_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_assignment public.attendance_shared_schedule_assignments%ROWTYPE; v_policy jsonb; v_allow boolean;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_assignments') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide shared schedule assignments.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_assignment FROM public.attendance_shared_schedule_assignments WHERE id=NEW.assignment_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Shared schedule assignment not found.'; END IF;
 IF v_assignment.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The assignment creator cannot approve or reject their own assignment.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_shared_schedule_assignment_decisions WHERE assignment_id=NEW.assignment_id) THEN
  RAISE EXCEPTION 'This shared schedule assignment has already been decided.';
 END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
   v_assignment.assignment_scope||':'||COALESCE(v_assignment.group_id::text,v_assignment.organisational_unit_id::text),0));
  SELECT s.value_text::jsonb INTO v_policy FROM public.institutional_policy_settings s
  WHERE s.setting_key='attendance.options'
   AND s.id=(SELECT effective.id FROM private.institutional_policy_for_period('attendance.options',v_assignment.effective_from,v_assignment.effective_to) effective) AND s.status IN('active','superseded') AND s.value_type='json'
   AND s.effective_from<=v_assignment.effective_from
   AND ((v_assignment.effective_to IS NULL AND s.effective_to IS NULL) OR
    (v_assignment.effective_to IS NOT NULL AND (s.effective_to IS NULL OR s.effective_to>=v_assignment.effective_to)))
  ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
  v_allow:=CASE WHEN jsonb_typeof(v_policy->'allow_overlapping_schedule_assignments')='boolean'
   THEN (v_policy->>'allow_overlapping_schedule_assignments')::boolean ELSE NULL END;
  IF v_allow IS NULL THEN RAISE EXCEPTION 'The approved Attendance policy must explicitly configure shared schedule overlap handling.'; END IF;
  IF NOT v_allow AND EXISTS(
   SELECT 1 FROM public.attendance_shared_schedule_assignments a
   JOIN public.attendance_shared_schedule_assignment_decisions d ON d.assignment_id=a.id AND d.decision='approved'
   WHERE a.id<>v_assignment.id AND a.assignment_scope=v_assignment.assignment_scope
    AND a.group_id IS NOT DISTINCT FROM v_assignment.group_id
    AND a.organisational_unit_id IS NOT DISTINCT FROM v_assignment.organisational_unit_id
    AND a.effective_from<=COALESCE(v_assignment.effective_to,'infinity'::date)
    AND COALESCE(a.effective_to,'infinity'::date)>=v_assignment.effective_from
  ) THEN RAISE EXCEPTION 'This shared target already has an overlapping approved schedule assignment.'; END IF;
 END IF;
 RETURN NEW;
END $$;

-- private.tuition_payment_correction_policy_setting_id
CREATE OR REPLACE FUNCTION private.tuition_payment_correction_policy_setting_id(p_on_date date)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $function$
 SELECT s.id FROM public.institutional_policy_settings s
 WHERE p_on_date IS NOT NULL AND s.setting_key='tuition.payment_corrections'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('tuition.payment_corrections',p_on_date) effective)
  AND s.status IN('active','superseded') AND s.value_type='json'
  AND s.effective_from<=p_on_date AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
  AND jsonb_typeof(s.value_text::jsonb)='object'
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
$function$;

-- private.tuition_policy_options
CREATE OR REPLACE FUNCTION private.tuition_policy_options(p_on_date date)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT
    COALESCE((
      SELECT jsonb_build_object('policy_setting_id', s.id, 'version', s.version)
        || s.value_text::jsonb
      FROM public.institutional_policy_settings AS s
      WHERE p_on_date IS NOT NULL
        AND s.setting_key = 'tuition.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('tuition.options',p_on_date) effective)
        AND s.status IN ('active','superseded')
        AND s.value_type = 'json'
        AND s.effective_from <= p_on_date
        AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
        AND jsonb_typeof(s.value_text::jsonb) = 'object'
      ORDER BY s.effective_from DESC, s.version DESC
      LIMIT 1
    ), '{}'::jsonb)
    ||
    COALESCE((
      SELECT jsonb_build_object(
        'adjustment_policy_setting_id', s.id,
        'adjustment_policy_version', s.version,
        'adjustment_types', s.value_text::jsonb -> 'adjustment_types',
        'calculation_types', s.value_text::jsonb -> 'calculation_types',
        'require_policy_reference', s.value_text::jsonb -> 'require_policy_reference'
      )
      FROM public.institutional_policy_settings AS s
      WHERE p_on_date IS NOT NULL
        AND s.setting_key = 'tuition.adjustments'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('tuition.adjustments',p_on_date) effective)
        AND s.status IN ('active','superseded')
        AND s.value_type = 'json'
        AND s.effective_from <= p_on_date
        AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
        AND jsonb_typeof(s.value_text::jsonb) = 'object'
      ORDER BY s.effective_from DESC, s.version DESC
      LIMIT 1
    ), '{}'::jsonb)
    || COALESCE((
      SELECT jsonb_build_object('payment_correction_policy_setting_id',s.id,'payment_correction_policy_version',s.version,'payment_correction_options',s.value_text::jsonb)
      FROM public.institutional_policy_settings s
      WHERE p_on_date IS NOT NULL AND s.setting_key='tuition.payment_corrections'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('tuition.payment_corrections',p_on_date) effective)
        AND s.status IN ('active','superseded') AND s.value_type='json'
        AND s.effective_from<=p_on_date AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
        AND jsonb_typeof(s.value_text::jsonb)='object'
      ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
    ), '{}'::jsonb);
$function$;

-- public.attendance_calculation_rules_context
CREATE OR REPLACE FUNCTION public.attendance_calculation_rules_context(p_on_date date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_setting public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR p_on_date IS NULL OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_setting FROM public.institutional_policy_settings s
 WHERE s.setting_key='attendance.calculation_rules'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('attendance.calculation_rules',p_on_date) effective) AND s.status IN('active','superseded')
  AND s.value_type='json' AND s.effective_from<=p_on_date AND (s.effective_to IS NULL OR s.effective_to>=p_on_date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','not_configured','reason','No approved Attendance calculation rules cover this date.'); END IF;
 RETURN jsonb_build_object('status','configured','setting_id',v_setting.id,'version',v_setting.version,'rules',v_setting.value_text::jsonb);
END $$;

-- private.tuition_policy_setting_id
CREATE OR REPLACE FUNCTION private.tuition_policy_setting_id(p_on_date date)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT s.id
  FROM public.institutional_policy_settings AS s
  WHERE p_on_date IS NOT NULL
    AND s.setting_key = 'tuition.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('tuition.options',p_on_date) effective)
    AND s.status IN ('active', 'superseded')
    AND s.value_type = 'json'
    AND s.effective_from <= p_on_date
    AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
    AND jsonb_typeof(s.value_text::jsonb) = 'object'
  ORDER BY s.effective_from DESC, s.version DESC
  LIMIT 1;
$function$;

-- private.tuition_adjustment_policy_setting_id
CREATE OR REPLACE FUNCTION private.tuition_adjustment_policy_setting_id(p_on_date date)
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT s.id
  FROM public.institutional_policy_settings AS s
  WHERE p_on_date IS NOT NULL
    AND s.setting_key = 'tuition.adjustments'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('tuition.adjustments',p_on_date) effective)
    AND s.status IN ('active','superseded')
    AND s.value_type = 'json'
    AND s.effective_from <= p_on_date
    AND (s.effective_to IS NULL OR s.effective_to >= p_on_date)
    AND jsonb_typeof(s.value_text::jsonb) = 'object'
  ORDER BY s.effective_from DESC, s.version DESC
  LIMIT 1;
$function$;

-- private.generate_source_journal
CREATE OR REPLACE FUNCTION private.generate_source_journal(p_kind text, p_event_id uuid, p_journal_date date)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  actor uuid := auth.uid();
  existing uuid;
  source_event record;
  policy public.institutional_policy_settings%ROWTYPE;
  configuration jsonb;
  mapping jsonb;
  ledger_currency text;
  debit_account uuid;
  credit_account uuid;
  exchange public.exchange_rates%ROWTYPE;
  booked numeric;
  asset_payload jsonb;
  journal_lines jsonb;
  chosen_rate uuid;
  journal_date date;
  period_id uuid;
  journal_id uuid;
  original_id uuid;
BEGIN
  IF actor IS NULL OR NOT public.has_permission('accounting','view')
     OR NOT public.has_permission('accounting','create') OR NOT private.financial_journal_can_view(p_kind) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'source_forbidden';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended(p_kind || ':' || p_event_id::text, 0));
  SELECT l.journal_id INTO existing FROM private.financial_journal_links l
  WHERE l.kind = p_kind AND l.event_id = p_event_id;
  IF FOUND THEN RETURN existing; END IF;

  SELECT * INTO source_event FROM private.financial_journal_events e WHERE e.kind = p_kind AND e.event_id = p_event_id;
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE = 'P0002', MESSAGE = 'source_missing'; END IF;

  IF source_event.receipt_id IS NOT NULL THEN
    SELECT j.id INTO original_id FROM private.financial_journal_links l
    JOIN public.journal_entries j ON j.id = l.journal_id
    WHERE l.kind = 'tuition_receipt' AND l.event_id = source_event.receipt_id AND j.status = 'posted'
    FOR UPDATE OF j;
    IF original_id IS NULL OR EXISTS (SELECT 1 FROM public.journal_entries WHERE reversal_of_id = original_id) THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_original_required';
    END IF;
  END IF;

  SELECT * INTO policy FROM public.institutional_policy_settings s
  WHERE s.setting_key = private.financial_journal_policy_key(p_kind)
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy(private.financial_journal_policy_key(p_kind),source_event.event_date) effective)
    AND s.status IN ('active', 'superseded') AND s.approved_at IS NOT NULL
    AND source_event.event_date BETWEEN s.effective_from AND COALESCE(s.effective_to, 'infinity'::date)
  ORDER BY s.effective_from DESC, s.version DESC LIMIT 1 FOR SHARE;
  IF NOT FOUND OR policy.value_type <> 'json' THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_mapping_required';
  END IF;
  configuration := policy.value_text::jsonb;
  ledger_currency := configuration->>'ledger_currency';
  IF jsonb_typeof(configuration->'mappings') IS DISTINCT FROM 'array' OR ledger_currency IS NULL THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_mapping_required';
  END IF;
  SELECT m INTO mapping FROM jsonb_array_elements(configuration->'mappings') m
  WHERE m->>'event' = p_kind AND m->>'currency' = source_event.currency
    AND (NOT m ? 'dimension' OR m->>'dimension' = source_event.dimension)
  ORDER BY (m ? 'dimension') DESC LIMIT 1;
  debit_account := (mapping->>'debit_account_id')::uuid;
  credit_account := (mapping->>'credit_account_id')::uuid;
  IF debit_account IS NULL OR credit_account IS NULL OR debit_account = credit_account THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_mapping_required';
  END IF;


  journal_date := COALESCE(p_journal_date, source_event.event_date);
  IF journal_date < source_event.event_date OR journal_date > CURRENT_DATE
     OR (CASE configuration->>'posting_date_rule'
          WHEN 'source_date' THEN journal_date <> source_event.event_date
          WHEN 'open_period_date' THEN false ELSE true END) THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_posting_date';
  END IF;
  SELECT CASE WHEN count(*) = 1 THEN (array_agg(id))[1] END INTO period_id
  FROM public.accounting_periods WHERE journal_date BETWEEN start_date AND end_date AND status = 'open';
  IF period_id IS NULL THEN RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_open_period'; END IF;
  PERFORM 1 FROM public.accounting_periods WHERE id = period_id AND status = 'open' FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_open_period'; END IF;

  PERFORM 1 FROM public.chart_of_accounts WHERE id IN (debit_account, credit_account)
    AND is_active AND is_postable ORDER BY id FOR SHARE;
  IF (SELECT count(*) FROM public.chart_of_accounts WHERE id IN (debit_account, credit_account)
      AND is_active AND is_postable) <> 2 THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_account_unavailable';
  END IF;

  booked := source_event.amount;
  IF p_kind IN ('asset_depreciation','asset_disposal') THEN
    asset_payload := private.build_asset_journal(p_kind,p_event_id,journal_date,mapping,ledger_currency);
    booked := (asset_payload->>'amount')::numeric;
    original_id := (asset_payload->>'parent_id')::uuid;
    chosen_rate := (asset_payload->>'exchange_rate_id')::uuid;
    journal_lines := asset_payload->'lines';
  ELSIF ledger_currency <> source_event.currency THEN
    SELECT * INTO exchange FROM public.exchange_rates WHERE id = (mapping->>'exchange_rate_id')::uuid;
    IF ledger_currency <> 'IQD' OR exchange.id IS NULL OR exchange.currency_code <> source_event.currency
       OR exchange.effective_date > source_event.event_date OR COALESCE(mapping->>'rounding','') NOT IN ('exact', 'round_2') THEN
      RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_rate_required';
    END IF;
    chosen_rate := exchange.id;
    booked := booked * exchange.rate_to_iqd;
    IF mapping->>'rounding' = 'round_2' THEN booked := round(booked, 2); END IF;
  END IF;
  IF booked <= 0 OR booked >= 1000000000000000000 OR trunc(booked, 2) <> booked THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_amount_precision';
  END IF;
  INSERT INTO private.financial_journal_currency (currency) VALUES (ledger_currency) ON CONFLICT DO NOTHING;
  IF EXISTS (SELECT 1 FROM private.financial_journal_currency WHERE currency <> ledger_currency) THEN
    RAISE EXCEPTION USING ERRCODE = '23514', MESSAGE = 'source_ledger_currency';
  END IF;

  SELECT (public.create_journal_entry(journal_date, source_event.reference, source_event.reference, period_id,
      COALESCE(journal_lines,jsonb_build_array(jsonb_build_object('account_id',debit_account,'debit',booked),
                                        jsonb_build_object('account_id',credit_account,'credit',booked))), gen_random_uuid())
    ->>'journal_entry_id')::uuid INTO journal_id;
  INSERT INTO private.financial_journal_links
    (kind, event_id, event_date, source_currency, source_amount, journal_currency, journal_amount,
     mapping_id, debit_account_id, credit_account_id, exchange_rate_id, journal_id, receipt_journal_id, created_by, expected_lines)
  VALUES (p_kind, p_event_id, source_event.event_date, source_event.currency, source_event.amount, ledger_currency, booked,
     policy.id, debit_account, credit_account, chosen_rate, journal_id, original_id, actor, journal_lines);
  INSERT INTO public.audit_logs (user_id, action, module, table_name, record_id, description, new_values)
  VALUES (actor, 'generate_source_journal', 'accounting', 'journal_entries', journal_id, 'Generated journal draft from financial source event.',
    jsonb_build_object('source_event_type', p_kind, 'source_event_id', p_event_id, 'mapping_id', policy.id, 'exchange_rate_id', chosen_rate));
  RETURN journal_id;
END;
$$;

-- private.budget_policy
CREATE OR REPLACE FUNCTION private.budget_policy(p_date date)
RETURNS public.institutional_policy_settings LANGUAGE sql STABLE SET search_path = '' AS $$
 SELECT s FROM public.institutional_policy_settings s
 WHERE s.setting_key = 'budget.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('budget.options',p_date) effective) AND s.value_type = 'json' AND s.approved_at IS NOT NULL
   AND s.status IN ('active','superseded')
   AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

-- private.purchase_order_operation
CREATE OR REPLACE FUNCTION private.purchase_order_operation(p_order uuid,p_action text,p_data jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 job public.purchase_orders%ROWTYPE;
 supplier public.suppliers%ROWTYPE;
 policy public.institutional_policy_settings%ROWTYPE;
 catalogue_id uuid;
 config jsonb;
 currency_rule jsonb;
 event_ref text:=NULLIF(btrim(p_data->>'reference'),'');
 terms text:=NULLIF(btrim(p_data->>'payment_terms'),'');
 allocation uuid:=(p_data->>'allocation_id')::uuid;
 reservation uuid;
 commitment uuid;
 op_permission text;
 entry record;
 order_line private.purchase_order_lines%ROWTYPE;
 item_quantity numeric;
 price numeric;
 net numeric;
 gross numeric;
 total numeric:=0;
 threshold numeric;
 receipt private.purchase_receipts%ROWTYPE;
 receipt_id uuid;
 receipt_date date;
 evidence text;
 remaining numeric;
 fully_received boolean;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('procurement','view') THEN
   RAISE EXCEPTION 'procurement_forbidden' USING ERRCODE='42501';
 END IF;
 op_permission := CASE p_action WHEN 'save_lines' THEN 'create' WHEN 'submit' THEN 'submit'
   WHEN 'approve' THEN 'approve' WHEN 'reject' THEN 'approve' WHEN 'cancel' THEN 'cancel' WHEN 'receive' THEN 'receive' END;
 IF op_permission IS NULL OR (NOT public.has_permission('procurement',op_permission)
   AND NOT (op_permission='approve' AND public.has_permission('procurement','approve_high'))) THEN
   RAISE EXCEPTION 'procurement_forbidden' USING ERRCODE='42501';
 END IF;
 IF length(event_ref)>160 THEN RAISE EXCEPTION 'procurement_invalid' USING ERRCODE='22023'; END IF;
 SELECT * INTO job FROM public.purchase_orders WHERE id=p_order FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'procurement_missing' USING ERRCODE='P0002'; END IF;

 IF p_action='save_lines' THEN
   IF job.status<>'draft' OR job.created_by<>actor THEN RAISE EXCEPTION 'procurement_forbidden' USING ERRCODE='42501'; END IF;
   IF jsonb_typeof(p_data->'lines') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'procurement_lines' USING ERRCODE='22023'; END IF;
   IF jsonb_array_length(p_data->'lines') NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'procurement_lines' USING ERRCODE='22023'; END IF;
   IF terms IS NULL OR NOT private.procurement_policy_option_allowed('payment_terms',terms,job.order_date) THEN
     RAISE EXCEPTION 'procurement_terms' USING ERRCODE='23514';
   END IF;
   DELETE FROM private.purchase_order_lines WHERE order_id=p_order;
   FOR entry IN SELECT value,ordinality FROM jsonb_array_elements(p_data->'lines') WITH ORDINALITY LOOP
     item_quantity := (entry.value->>'quantity')::numeric;
     price := (entry.value->>'unit_price')::numeric;
     IF item_quantity IS NULL OR item_quantity NOT BETWEEN 0.000001 AND 99999999999999.999999
        OR item_quantity<>trunc(item_quantity,6) OR price IS NULL OR price NOT BETWEEN 0 AND 999999999999999999.99
        OR price<>trunc(price,2) THEN RAISE EXCEPTION 'procurement_precision' USING ERRCODE='23514'; END IF;
     INSERT INTO private.purchase_order_lines(order_id,position,description,unit,quantity,unit_price,net_amount,gross_amount)
     VALUES(p_order,entry.ordinality,btrim(entry.value->>'description'),btrim(entry.value->>'unit'),item_quantity,price,0,0);
   END LOOP;
   UPDATE public.purchase_orders SET payment_terms=terms,budget_allocation_id=allocation WHERE id=p_order;

 ELSIF p_action='submit' THEN
   IF job.status='submitted' AND job.submitted_by=actor THEN RETURN p_order; END IF;
   IF job.status<>'draft' OR job.order_date>CURRENT_DATE OR event_ref IS NULL THEN
     RAISE EXCEPTION 'procurement_transition' USING ERRCODE='23514';
   END IF;
   SELECT * INTO policy FROM public.institutional_policy_settings s
    WHERE s.setting_key='procurement.workflow'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('procurement.workflow',job.order_date) effective) AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
      AND job.order_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
    ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
   SELECT s.id INTO catalogue_id FROM public.institutional_policy_settings s
    WHERE s.setting_key='procurement.options'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('procurement.options',job.order_date) effective) AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
      AND job.order_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
    ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
   config := policy.value_text::jsonb;
   currency_rule := config->'currencies'->job.currency_code;
   IF policy.id IS NULL OR catalogue_id IS NULL OR currency_rule IS NULL
      OR NOT private.procurement_policy_option_allowed('payment_terms',job.payment_terms,job.order_date)
      OR NOT private.procurement_policy_option_allowed('procurement_methods',job.procurement_method,job.order_date)
      OR NOT private.procurement_policy_option_allowed('purchasing_categories',job.purchasing_category,job.order_date)
      OR NOT private.procurement_policy_option_allowed('currencies',job.currency_code,job.order_date) THEN
     RAISE EXCEPTION 'procurement_policy_required' USING ERRCODE='23514';
   END IF;
   SELECT * INTO supplier FROM public.suppliers WHERE id=job.supplier_id AND is_active FOR SHARE;
   IF supplier.id IS NULL OR NOT private.procurement_supplier_requirements_met(
        supplier.email,supplier.phone,supplier.address,supplier.tax_id,job.order_date) THEN
     RAISE EXCEPTION 'procurement_supplier' USING ERRCODE='23514';
   END IF;
   FOR order_line IN SELECT * FROM private.purchase_order_lines WHERE order_id=p_order ORDER BY position LOOP
     IF order_line.quantity<>trunc(order_line.quantity,(config->>'quantity_scale')::int) THEN
       RAISE EXCEPTION 'procurement_precision' USING ERRCODE='23514';
     END IF;
     net:=private.round_procurement_amount(order_line.quantity*order_line.unit_price,config->>'rounding');
     gross:=net+private.round_procurement_amount(net*(currency_rule->>'tax_percent')::numeric/100,config->>'rounding');
     UPDATE private.purchase_order_lines SET net_amount=net,gross_amount=gross WHERE id=order_line.id;
     total:=total+gross;
   END LOOP;
   IF total<=0 THEN RAISE EXCEPTION 'procurement_lines' USING ERRCODE='23514'; END IF;
   reservation:=private.record_budget_source_event('purchase_order',p_order,'reserve',job.budget_allocation_id,
     NULL,job.currency_code,total,job.order_date);
   UPDATE public.purchase_orders SET status='submitted',workflow_policy_id=policy.id,options_policy_id=catalogue_id,
     workflow_total=total,budget_reservation_id=reservation,submitted_by=actor WHERE id=p_order;

 ELSIF p_action IN ('approve','reject') THEN
   IF p_action='approve' AND job.status='approved' AND job.approved_by=actor THEN RETURN p_order; END IF;
   IF job.status<>'submitted' OR event_ref IS NULL THEN RAISE EXCEPTION 'procurement_transition' USING ERRCODE='23514'; END IF;
   IF actor IN (job.created_by,job.submitted_by) THEN RAISE EXCEPTION 'procurement_independent' USING ERRCODE='42501'; END IF;
   SELECT * INTO policy FROM public.institutional_policy_settings WHERE id=job.workflow_policy_id;
   threshold:=(policy.value_text::jsonb->'currencies'->job.currency_code->>'high_approval_from')::numeric;
   op_permission:=CASE WHEN job.workflow_total>=threshold THEN 'approve_high' ELSE 'approve' END;
   IF NOT public.has_permission('procurement',op_permission) THEN RAISE EXCEPTION 'procurement_independent' USING ERRCODE='42501'; END IF;
   IF p_action='approve' THEN
     IF job.budget_reservation_id IS NOT NULL THEN
       commitment:=private.record_budget_source_event('purchase_order',p_order,'commit',job.budget_allocation_id,
         job.budget_reservation_id,job.currency_code,job.workflow_total,CURRENT_DATE);
     END IF;
     UPDATE public.purchase_orders SET status='approved',approved_by=actor,approved_at=now(),
       budget_commitment_id=commitment WHERE id=p_order;
   ELSE
     IF job.budget_reservation_id IS NOT NULL THEN
       PERFORM private.record_budget_source_event('purchase_order',p_order,'release_reservation',job.budget_allocation_id,
         job.budget_reservation_id,job.currency_code,job.workflow_total,CURRENT_DATE);
     END IF;
     UPDATE public.purchase_orders SET status='cancelled' WHERE id=p_order;
   END IF;

 ELSIF p_action='cancel' THEN
   IF job.status='cancelled' THEN RETURN p_order; END IF;
   IF job.status NOT IN ('draft','submitted','approved') OR event_ref IS NULL
      OR EXISTS(SELECT 1 FROM private.purchase_receipts WHERE order_id=p_order) THEN
     RAISE EXCEPTION 'procurement_transition' USING ERRCODE='23514';
   END IF;
   IF job.status='submitted' AND job.budget_reservation_id IS NOT NULL THEN
     PERFORM private.record_budget_source_event('purchase_order',p_order,'release_reservation',job.budget_allocation_id,
       job.budget_reservation_id,job.currency_code,job.workflow_total,CURRENT_DATE);
   ELSIF job.status='approved' AND job.budget_commitment_id IS NOT NULL THEN
     PERFORM private.record_budget_source_event('purchase_order',p_order,'release_commitment',job.budget_allocation_id,
       job.budget_commitment_id,job.currency_code,job.workflow_total,CURRENT_DATE);
   END IF;
   UPDATE public.purchase_orders SET status='cancelled' WHERE id=p_order;

 ELSIF p_action='receive' THEN
   receipt_date:=(p_data->>'received_on')::date;
   evidence:=NULLIF(btrim(p_data->>'evidence'),'');
   SELECT * INTO receipt FROM private.purchase_receipts WHERE order_id=p_order AND reference=event_ref;
   IF receipt.id IS NOT NULL THEN
     IF receipt.received_by<>actor OR receipt.received_on IS DISTINCT FROM receipt_date OR receipt.evidence IS DISTINCT FROM evidence
       OR jsonb_typeof(p_data->'lines') IS DISTINCT FROM 'array'
       OR jsonb_array_length(p_data->'lines')<>(SELECT count(*) FROM private.purchase_receipt_lines x WHERE x.receipt_id=receipt.id)
       OR EXISTS(SELECT 1 FROM private.purchase_receipt_lines l WHERE l.receipt_id=receipt.id AND NOT EXISTS (
          SELECT 1 FROM jsonb_array_elements(p_data->'lines') x WHERE (x->>'id')::uuid=l.order_line_id AND (x->>'quantity')::numeric=l.quantity))
       THEN RAISE EXCEPTION 'procurement_duplicate_receipt' USING ERRCODE='23505';
     END IF;
     RETURN receipt.id;
   END IF;
   SELECT * INTO policy FROM public.institutional_policy_settings WHERE id=job.workflow_policy_id;
   config:=policy.value_text::jsonb;
   IF job.status<>'approved' OR event_ref IS NULL OR receipt_date IS NULL
     OR receipt_date NOT BETWEEN GREATEST(job.order_date,job.approved_at::date) AND CURRENT_DATE THEN
     RAISE EXCEPTION 'procurement_transition' USING ERRCODE='23514';
   END IF;
   IF config->>'independent_receiver'='true' AND actor IN(job.created_by,job.submitted_by,job.approved_by) THEN
     RAISE EXCEPTION 'procurement_independent' USING ERRCODE='42501';
   END IF;
   IF (config->>'require_receipt_evidence'='true' AND evidence IS NULL) OR length(evidence)>500 THEN
     RAISE EXCEPTION 'procurement_evidence' USING ERRCODE='23514';
   END IF;
   IF jsonb_typeof(p_data->'lines') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'procurement_lines' USING ERRCODE='22023'; END IF;
   IF jsonb_array_length(p_data->'lines') NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'procurement_lines' USING ERRCODE='22023'; END IF;
   INSERT INTO private.purchase_receipts(order_id,reference,received_on,evidence,received_by)
   VALUES(p_order,event_ref,receipt_date,evidence,actor) RETURNING id INTO receipt_id;
   FOR entry IN SELECT value FROM jsonb_array_elements(p_data->'lines') LOOP
     SELECT * INTO order_line FROM private.purchase_order_lines WHERE id=(entry.value->>'id')::uuid AND order_id=p_order;
     item_quantity:=(entry.value->>'quantity')::numeric;
     SELECT order_line.quantity-COALESCE(sum(quantity),0) INTO remaining
     FROM private.purchase_receipt_lines WHERE order_line_id=order_line.id;
     IF order_line.id IS NULL OR item_quantity IS NULL OR item_quantity NOT BETWEEN 0.000001 AND remaining
        OR item_quantity<>trunc(item_quantity,(config->>'quantity_scale')::int) THEN
       RAISE EXCEPTION 'procurement_receipt_quantity' USING ERRCODE='23514';
     END IF;
     INSERT INTO private.purchase_receipt_lines(receipt_id,order_line_id,quantity) VALUES(receipt_id,order_line.id,item_quantity);
   END LOOP;
   SELECT NOT EXISTS(
     SELECT 1 FROM private.purchase_order_lines l WHERE l.order_id=p_order AND l.quantity>
       (SELECT COALESCE(sum(r.quantity),0) FROM private.purchase_receipt_lines r WHERE r.order_line_id=l.id))
   INTO fully_received;
   IF NOT fully_received AND config->>'allow_partial_receipts' IS DISTINCT FROM 'true' THEN
     RAISE EXCEPTION 'procurement_receipt_quantity' USING ERRCODE='23514';
   END IF;
   IF fully_received THEN UPDATE public.purchase_orders SET status='completed' WHERE id=p_order; END IF;
 END IF;
 INSERT INTO private.purchase_order_events(order_id,action,reference,actor,policy_id)
 VALUES(p_order,p_action,event_ref,actor,COALESCE(policy.id,job.workflow_policy_id));
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,p_action,'procurement','purchase_orders',p_order,'Processed a purchase order workflow event.',
   jsonb_build_object('policy_id',COALESCE(policy.id,job.workflow_policy_id),'receipt_id',receipt_id,'reference',event_ref));
 RETURN COALESCE(receipt_id,p_order);
END;
$$;

-- private.expense_workflow_policy
CREATE OR REPLACE FUNCTION private.expense_workflow_policy(p_date date,p_key text)
RETURNS public.institutional_policy_settings LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT s FROM public.institutional_policy_settings s
 WHERE s.setting_key=p_key
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy(p_key,p_date) effective) AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
   AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

-- private.request_asset_lifecycle
CREATE OR REPLACE FUNCTION private.request_asset_lifecycle(p_asset uuid,p_action text,p_payload jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 request_token uuid:=(p_payload->>'request_id')::uuid;
 on_date date:=(p_payload->>'event_date')::date;
 asset public.fixed_assets%ROWTYPE;
 cap private.asset_capitalizations%ROWTYPE;
 policy public.institutional_policy_settings%ROWTYPE;
 options jsonb;
 minimum numeric;
 existing private.asset_lifecycle_requests%ROWTYPE;
 evidence text:=NULLIF(btrim(p_payload->>'evidence'),'');
 fields jsonb;
 result uuid;
 proceeds numeric;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('assets','view')
    OR (CASE WHEN p_action='dispose' THEN NOT public.has_permission('assets','dispose')
       ELSE NOT public.has_permission('assets','manage_lifecycle') END) THEN
   RAISE EXCEPTION 'asset_forbidden' USING ERRCODE='42501';
 END IF;
 IF COALESCE(p_action,'') NOT IN ('capitalize','transfer','depreciate','dispose') OR request_token IS NULL
    OR on_date IS NULL OR on_date>CURRENT_DATE OR length(evidence)>500 THEN
   RAISE EXCEPTION 'asset_invalid' USING ERRCODE='22023';
 END IF;
 SELECT * INTO asset FROM public.fixed_assets WHERE id=p_asset FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'asset_missing' USING ERRCODE='P0002'; END IF;
 IF p_action='dispose' THEN
   proceeds:=(p_payload->>'proceeds')::numeric;
   IF proceeds IS NULL OR proceeds NOT BETWEEN 0 AND 999999999999999999.99 OR proceeds<>trunc(proceeds,2)
      OR NULLIF(btrim(p_payload->>'reason'),'') IS NULL OR length(p_payload->>'reason')>2000 THEN
     RAISE EXCEPTION 'asset_invalid' USING ERRCODE='22023';
   END IF;
   fields:=jsonb_build_object('proceeds',proceeds,'reason',btrim(p_payload->>'reason'),'evidence',evidence);
 ELSIF p_action='transfer' THEN
   IF (NULLIF(btrim(p_payload->>'location'),'') IS NULL AND NULLIF(btrim(p_payload->>'custodian'),'') IS NULL)
      OR length(p_payload->>'location')>200 OR length(p_payload->>'custodian')>200 THEN
     RAISE EXCEPTION 'asset_invalid' USING ERRCODE='22023';
   END IF;
   fields:=jsonb_build_object('location',NULLIF(btrim(p_payload->>'location'),''),'custodian',NULLIF(btrim(p_payload->>'custodian'),''),'evidence',evidence);
 ELSE
   fields:=jsonb_build_object('evidence',evidence);
 END IF;
 SELECT * INTO existing FROM private.asset_lifecycle_requests r WHERE r.requested_by=actor AND r.token=request_token;
 IF FOUND THEN
   IF existing.asset_id=p_asset AND existing.action=p_action AND existing.event_date=on_date AND existing.payload=fields THEN RETURN existing.id; END IF;
   RAISE EXCEPTION 'asset_request_conflict' USING ERRCODE='23505';
 END IF;
 SELECT * INTO cap FROM private.asset_capitalizations WHERE asset_id=p_asset;
 IF asset.status<>'active' OR on_date<asset.acquisition_date OR (p_action='capitalize') IS DISTINCT FROM (cap.asset_id IS NULL) THEN
   RAISE EXCEPTION 'asset_transition' USING ERRCODE='23514';
 END IF;
 IF p_action='capitalize' THEN
   SELECT * INTO policy FROM public.institutional_policy_settings s WHERE s.setting_key='assets.lifecycle'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('assets.lifecycle',asset.acquisition_date) effective)
     AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
     AND asset.acquisition_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
     ORDER BY s.effective_from DESC,s.version DESC LIMIT 1;
 ELSE
   SELECT * INTO policy FROM public.institutional_policy_settings WHERE id=cap.policy_id;
 END IF;
 options:=policy.value_text::jsonb;
 minimum:=(options->'capitalization_minimums'->>asset.currency_code)::numeric;
 IF policy.id IS NULL OR minimum IS NULL THEN RAISE EXCEPTION 'asset_policy_required' USING ERRCODE='23514'; END IF;
 IF p_action='capitalize' AND (asset.acquisition_cost<minimum OR on_date<>asset.acquisition_date) THEN
   RAISE EXCEPTION 'asset_capitalization_limit' USING ERRCODE='23514';
 END IF;
 IF options->>'require_evidence'='true' AND evidence IS NULL THEN RAISE EXCEPTION 'asset_evidence_required' USING ERRCODE='23514'; END IF;
 IF p_action='depreciate' AND on_date<>(date_trunc('month',on_date)+interval '1 month - 1 day')::date THEN
   RAISE EXCEPTION 'asset_depreciation_period' USING ERRCODE='23514';
 END IF;
 INSERT INTO private.asset_lifecycle_requests(asset_id,action,event_date,payload,policy_id,token,requested_by)
 VALUES(p_asset,p_action,on_date,fields,policy.id,request_token,actor) RETURNING id INTO result;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,'request_'||p_action,'assets','fixed_assets',p_asset,'Requested a fixed asset lifecycle action.',
   jsonb_build_object('request_id',result,'policy_id',policy.id,'event_date',on_date));
 RETURN result;
END
$$;

-- private.requisition_policy
CREATE OR REPLACE FUNCTION private.requisition_policy(p_date date,p_key text)
RETURNS public.institutional_policy_settings LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT s FROM public.institutional_policy_settings s
 WHERE s.setting_key=p_key
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy(p_key,p_date) effective) AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
   AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

-- private.tuition_journal_basis
CREATE OR REPLACE FUNCTION private.tuition_journal_basis(p_date date)
RETURNS text LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT s.value_text::jsonb->>'recognition_basis' FROM public.institutional_policy_settings s
 WHERE s.setting_key='tuition.accounting_mappings'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('tuition.accounting_mappings',p_date) effective) AND s.status IN ('active','superseded')
   AND s.value_type='json' AND s.approved_at IS NOT NULL
   AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

-- private.snapshot_payroll_finances
CREATE OR REPLACE FUNCTION private.snapshot_payroll_finances(p_run public.payroll_runs,p_date date)
RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
  policy public.institutional_policy_settings%ROWTYPE;
  budget_policy public.institutional_policy_settings%ROWTYPE;
  config jsonb; opts jsonb; mapping jsonb; category jsonb; buckets jsonb:='{}'::jsonb;
  rate public.exchange_rates%ROWTYPE;
  rate_amount numeric:=1;
  dr uuid; cr uuid;
  alloc uuid; effect uuid; budget_scope text; budget_year integer; fiscal_month integer;
  net numeric; deductions numeric; gross numeric; employer numeric; net_booked numeric;
  earned_inputs numeric:=0; deducted_inputs numeric:=0; employer_inputs numeric:=0;
  booked numeric; debits numeric; credits numeric;
  component record; bucket record;
  lines jsonb:='[]'::jsonb;
BEGIN
  IF p_date IS NULL OR p_date>CURRENT_DATE THEN
    RAISE EXCEPTION 'payroll_finance_posting_date' USING ERRCODE='23514';
  END IF;
  SELECT COALESCE(sum(r.gross_pay),0),COALESCE(sum(r.deductions),0),COALESCE(sum(r.net_pay),0),
         COALESCE(sum(r.employer_contributions),0)
  INTO gross,deductions,net,employer FROM public.payroll_run_results r WHERE r.run_id=p_run.id;
  IF least(gross,deductions,net,employer)<0 OR gross-deductions<>net THEN
    RAISE EXCEPTION 'payroll_finance_snapshot_mismatch' USING ERRCODE='23514';
  END IF;
  IF gross+employer=0 THEN
    IF EXISTS(SELECT 1 FROM public.payroll_run_results r JOIN public.payroll_result_lines l ON l.result_id=r.id
        WHERE r.run_id=p_run.id AND l.amount<>0) THEN
      RAISE EXCEPTION 'payroll_finance_snapshot_mismatch' USING ERRCODE='23514';
    END IF;
    RETURN;
  END IF;
  SELECT * INTO policy FROM public.institutional_policy_settings s
    WHERE s.setting_key='payroll.accounting_mappings'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('payroll.accounting_mappings',p_date) effective) AND s.value_type='json' AND s.approved_at IS NOT NULL
      AND s.status IN ('active','superseded') AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
    ORDER BY s.effective_from DESC,s.version DESC LIMIT 1 FOR SHARE;
  config:=policy.value_text::jsonb;
  SELECT m INTO mapping FROM jsonb_array_elements(config->'mappings') m
    WHERE (m->>'organizational_unit_id')::uuid=p_run.org_unit_id AND m->>'currency'=p_run.currency_code;
  IF mapping IS NULL THEN
    RAISE EXCEPTION 'payroll_finance_mapping_required' USING ERRCODE='23514';
  END IF;
  IF p_run.currency_code<>config->>'ledger_currency' THEN
    SELECT * INTO rate FROM public.exchange_rates WHERE id=(mapping->>'exchange_rate_id')::uuid FOR SHARE;
    IF rate.id IS NULL OR rate.currency_code<>p_run.currency_code OR rate.effective_date>p_date OR rate.rate_to_iqd<=0 THEN
      RAISE EXCEPTION 'payroll_finance_rate_required' USING ERRCODE='23514';
    END IF;
    rate_amount:=rate.rate_to_iqd;
  END IF;
  INSERT INTO private.financial_journal_currency(currency) VALUES(config->>'ledger_currency') ON CONFLICT DO NOTHING;
  IF EXISTS (SELECT 1 FROM private.financial_journal_currency WHERE currency<>config->>'ledger_currency') THEN
    RAISE EXCEPTION 'payroll_finance_ledger_currency' USING ERRCODE='23514';
  END IF;
  IF EXISTS(SELECT 1 FROM public.payroll_run_results r JOIN public.payroll_result_lines l ON l.result_id=r.id
    WHERE r.run_id=p_run.id AND (l.amount<0 OR l.amount<>trunc(l.amount,2))) THEN
    RAISE EXCEPTION 'payroll_finance_currency_precision' USING ERRCODE='23514';
  END IF;
  FOR component IN SELECT l.component_code,l.component_kind,sum(l.amount) AS amount
    FROM public.payroll_run_results r JOIN public.payroll_result_lines l ON l.result_id=r.id
    WHERE r.run_id=p_run.id AND l.amount>0 GROUP BY l.component_code,l.component_kind ORDER BY l.component_code,l.component_kind
  LOOP
    category:=(mapping->'components')->component.component_code;
    IF category IS NULL OR category->>'kind' IS DISTINCT FROM component.component_kind THEN
      RAISE EXCEPTION 'payroll_finance_component_mapping' USING ERRCODE='23514';
    END IF;
    dr:=(category->>'expense_account_id')::uuid;
    cr:=(category->>'liability_account_id')::uuid;
    booked:=private.payroll_finance_book_amount(component.amount,rate_amount,mapping->>'rounding');
    IF component.component_kind='earning' THEN earned_inputs:=earned_inputs+component.amount;
    ELSIF component.component_kind='deduction' THEN deducted_inputs:=deducted_inputs+component.amount;
    ELSIF component.component_kind='employer_contribution' THEN employer_inputs:=employer_inputs+component.amount;
    ELSE RAISE EXCEPTION 'payroll_finance_component_mapping' USING ERRCODE='23514';
    END IF;
    IF dr IS NOT NULL THEN
      lines:=lines||jsonb_build_array(jsonb_build_object('account_id',dr,'debit',booked,'credit',0));
      buckets:=jsonb_set(buckets,ARRAY[dr::text],to_jsonb(COALESCE((buckets->>dr::text)::numeric,0)+component.amount));
    END IF;
    IF cr IS NOT NULL THEN
      lines:=lines||jsonb_build_array(jsonb_build_object('account_id',cr,'debit',0,'credit',booked));
    END IF;
  END LOOP;
  IF (gross,deductions,employer) IS DISTINCT FROM (earned_inputs,deducted_inputs,employer_inputs) THEN
    RAISE EXCEPTION 'payroll_finance_snapshot_mismatch' USING ERRCODE='23514';
  END IF;
  net_booked:=private.payroll_finance_book_amount(net,rate_amount,mapping->>'rounding');
  IF net_booked>0 THEN
    lines:=lines||jsonb_build_array(jsonb_build_object('account_id',(mapping->>'net_payable_account_id')::uuid,'debit',0,'credit',net_booked));
  END IF;
  SELECT jsonb_agg(jsonb_build_object('account_id',account,'debit',debit,'credit',credit) ORDER BY account,credit),
    sum(debit),sum(credit) INTO lines,debits,credits FROM (
      SELECT (x->>'account_id')::uuid AS account,sum((x->>'debit')::numeric) AS debit,sum((x->>'credit')::numeric) AS credit
      FROM jsonb_array_elements(lines) x GROUP BY (x->>'account_id')::uuid,((x->>'debit')::numeric>0)
    ) aggregated;
  IF debits IS DISTINCT FROM credits OR debits IS NULL OR debits<=0 OR debits>=1000000000000000000
      OR gross+employer>=1000000000000000000 THEN
    RAISE EXCEPTION 'payroll_finance_unbalanced_conversion' USING ERRCODE='23514';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_array_elements(lines) x WHERE NOT EXISTS (
    SELECT 1 FROM public.chart_of_accounts a WHERE a.id=(x->>'account_id')::uuid AND a.is_postable AND a.is_active)) THEN
    RAISE EXCEPTION 'payroll_finance_account_unavailable' USING ERRCODE='23514';
  END IF;

  INSERT INTO private.payroll_finance_runs(run_id,policy_id,source_currency,ledger_currency,posting_date_rule,
    exchange_rate_id,cash_account_id,payable_account_id,net_source,net_ledger)
  VALUES(p_run.id,policy.id,p_run.currency_code,config->>'ledger_currency',config->>'posting_date_rule',rate.id,
    (mapping->>'cash_account_id')::uuid,(mapping->>'net_payable_account_id')::uuid,net,net_booked);
  INSERT INTO private.payroll_financial_events(run_id,kind,event_date,source_amount,journal_amount,lines)
    VALUES(p_run.id,'payroll_accrual',p_date,gross+employer,debits,lines);
  IF mapping->>'budget_control'='disabled' THEN RETURN; END IF;
  IF mapping->>'budget_control' IS DISTINCT FROM 'required' THEN
    RAISE EXCEPTION 'payroll_finance_budget_policy' USING ERRCODE='23514';
  END IF;

  budget_policy:=private.budget_policy(p_date);
  opts:=budget_policy.value_text::jsonb;
  fiscal_month:=(opts->>'fiscal_start_month')::integer;
  budget_scope:=opts->>'allocation_scope';
  IF budget_policy.id IS NULL OR COALESCE(budget_scope,'') NOT IN ('account','account_unit') OR fiscal_month IS NULL
    OR NOT COALESCE((opts->'currencies') ? p_run.currency_code,false) THEN
    RAISE EXCEPTION 'payroll_finance_budget_policy' USING ERRCODE='23514';
  END IF;
  budget_year:=extract(year FROM p_date)::int-CASE WHEN extract(month FROM p_date)<fiscal_month THEN 1 ELSE 0 END;
  FOR bucket IN SELECT key,value FROM jsonb_each_text(buckets) ORDER BY key LOOP
    SELECT b.id INTO alloc FROM private.budget_allocations b WHERE b.fiscal_year=budget_year
      AND b.account_id=bucket.key::uuid AND b.currency=p_run.currency_code
      AND b.unit_id IS NOT DISTINCT FROM (CASE WHEN budget_scope='account_unit' THEN p_run.org_unit_id ELSE NULL END);
    IF alloc IS NULL THEN RAISE EXCEPTION 'payroll_finance_budget_allocation' USING ERRCODE='23514'; END IF;
    INSERT INTO private.payroll_budget_effects(run_id,account_id,allocation_id,amount)
      VALUES(p_run.id,bucket.key::uuid,alloc,bucket.value::numeric) RETURNING id INTO effect;
    UPDATE private.payroll_budget_effects SET reserve_id=private.record_payroll_budget_event(effect,'reserve',p_date) WHERE id=effect;
  END LOOP;
END;
$$;

-- private.other_income_policy
CREATE OR REPLACE FUNCTION private.other_income_policy(p_date date)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $$
 SELECT jsonb_build_object('account_ids',COALESCE((
   SELECT jsonb_agg((x.value::uuid)::text)
   FROM jsonb_array_elements_text(s.value_text::jsonb->'account_ids') x(value)
 ),'[]'::jsonb))
 FROM public.institutional_policy_settings s
 WHERE s.setting_key='reports.other_income'
   AND s.id=(SELECT effective.id FROM private.effective_institutional_policy('reports.other_income',p_date) effective) AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
   AND s.value_type='json' AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

-- Return declared dates separately from the operational coverage, so reviewers
-- can inspect the exact approved record and the effect of a later replacement.
CREATE OR REPLACE FUNCTION private.policy_settings_list()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $policy$
DECLARE result jsonb;
BEGIN
 IF NOT public.has_permission('policy_settings','view')
    AND NOT public.has_permission('policy_settings','manage')
    AND NOT public.has_permission('policy_settings','approve') THEN
  RAISE EXCEPTION 'You do not have permission to view institutional settings.';
 END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
   'id',s.id,'setting_key',s.setting_key,'category',s.category,'label',s.label,'description',s.description,
   'value_text',s.value_text,'value_type',s.value_type,'effective_from',s.effective_from,'effective_to',s.effective_to,
   'version',s.version,'status',s.status,'created_by',s.created_by,'created_at',s.created_at,
   'approved_by',s.approved_by,'approved_at',s.approved_at,'approval_reference',s.approval_reference,
   'operational_effective_to',CASE WHEN s.status IN ('active','superseded') THEN LEAST(s.effective_to,n.starts-1) END,
   'has_operational_interval',CASE WHEN s.status IN ('active','superseded') AND s.effective_from IS NOT NULL
                                 THEN n.starts IS NULL OR n.starts>s.effective_from ELSE false END
 ) ORDER BY s.setting_key,s.version DESC),'[]'::jsonb)
 INTO result
 FROM public.institutional_policy_settings s
 LEFT JOIN LATERAL (
   SELECT min(newer.effective_from) AS starts FROM public.institutional_policy_settings newer
   WHERE s.status IN ('active','superseded') AND newer.setting_key=s.setting_key
    AND newer.status IN ('active','superseded') AND newer.approved_at IS NOT NULL
    AND newer.approved_by IS NOT NULL AND newer.approved_by<>newer.created_by
    AND (newer.approved_at,newer.version)>(s.approved_at,s.version)
 ) n ON true;
 RETURN result;
END
$policy$;
