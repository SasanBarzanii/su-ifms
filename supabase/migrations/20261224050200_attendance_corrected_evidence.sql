-- Bind Attendance evidence to correction versions, without modifying historical handoffs.
ALTER TABLE public.attendance_calculation_runs
 ADD COLUMN source_correction_id uuid REFERENCES public.attendance_daily_record_correction_requests(id) ON DELETE RESTRICT;
ALTER TABLE public.attendance_financial_impact_periods ADD COLUMN source_correction_ids uuid[];

CREATE FUNCTION private.attendance_run_evidence_is_current(p_run public.attendance_calculation_runs)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT p_run.source_correction_id IS NOT DISTINCT FROM r.latest_correction_id
  AND (p_run.source_mode<>'manual' OR p_run.source_record_id IS NOT DISTINCT FROM r.id)
 FROM (SELECT 1) anchor LEFT JOIN LATERAL (
  SELECT v.id,v.latest_correction_id FROM public.attendance_effective_daily_records v
  WHERE v.employee_id=p_run.employee_id AND v.attendance_date=p_run.attendance_date
  ORDER BY v.version DESC LIMIT 1
 ) r ON true
$$;
CREATE FUNCTION private.attendance_corrections_in_period(p_employee uuid,p_start date,p_end date)
RETURNS uuid[] LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT COALESCE(array_agg(v.latest_correction_id ORDER BY v.latest_correction_id),ARRAY[]::uuid[])
 FROM (
  SELECT DISTINCT ON (r.attendance_date) r.latest_correction_id
  FROM public.attendance_effective_daily_records r
  WHERE r.employee_id=p_employee AND r.attendance_date BETWEEN p_start AND p_end
  ORDER BY r.attendance_date,r.version DESC
 ) v WHERE v.latest_correction_id IS NOT NULL
$$;
CREATE FUNCTION private.attendance_period_evidence_is_current(p_period public.attendance_financial_impact_periods)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT COALESCE(p_period.source_correction_ids,ARRAY[]::uuid[]) =
   private.attendance_corrections_in_period(p_period.employee_id,p_period.period_start,p_period.period_end)
 AND NOT EXISTS (
  SELECT 1 FROM unnest(p_period.calculation_run_ids) saved(id)
  LEFT JOIN public.attendance_calculation_runs r ON r.id=saved.id
  WHERE r.id IS NULL OR NOT private.attendance_run_evidence_is_current(r)
 )
$$;
REVOKE ALL ON FUNCTION private.attendance_run_evidence_is_current(public.attendance_calculation_runs),
 private.attendance_corrections_in_period(uuid,date,date),
 private.attendance_period_evidence_is_current(public.attendance_financial_impact_periods)
 FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_attendance_daily_correction_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_request public.attendance_daily_record_correction_requests%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_corrections') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide attendance corrections.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_request FROM public.attendance_daily_record_correction_requests WHERE id=NEW.correction_request_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Attendance correction request not found.'; END IF;
 IF NEW.decision='approved' THEN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||r.employee_id::text,0))
   FROM public.attendance_daily_records r WHERE r.id=v_request.record_id;
  NEW.decided_at:=clock_timestamp();
 END IF;
 IF v_request.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The correction requester cannot approve or reject their own correction.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_daily_record_correction_decisions d WHERE d.correction_request_id=NEW.correction_request_id) THEN
  RAISE EXCEPTION 'This attendance correction has already been decided.';
 END IF;
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION private.validate_attendance_calculation_evidence()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_record public.attendance_effective_daily_records%ROWTYPE;
 v_policy jsonb;
 v_status jsonb;
 v_timezone text;
 v_event_count integer;
 v_distinct_event_count integer;
 v_expected_sessions jsonb;
 v_expected_shift_count integer;
BEGIN
 -- Bind the correction identity and verify evidence while holding the approval lock.
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||NEW.employee_id::text,0));
 NEW.created_at:=clock_timestamp();
 SELECT * INTO v_record FROM public.attendance_effective_daily_records r
  WHERE r.employee_id=NEW.employee_id AND r.attendance_date=NEW.attendance_date
  ORDER BY r.version DESC LIMIT 1;
 NEW.source_correction_id:=v_record.latest_correction_id;
 IF NEW.source_mode='biometric' AND NEW.source_correction_id IS NOT NULL THEN
  -- Raw biometric pairs are not approved corrected register evidence. Until that evidence has
  -- a compatible approved calculation, this day must remain in review, never as a deduction.
  NEW.classification:='needs_review';
  NEW.reason:='Approved corrected register evidence requires review before biometric financial processing.';
  NEW.metrics:=COALESCE(NEW.metrics,'{}'::jsonb)||jsonb_build_object('reason_code','corrected_biometric_evidence');
 END IF;
 IF NEW.source_mode='manual' THEN
  IF jsonb_array_length(NEW.source_event_ids)>0 THEN
   RAISE EXCEPTION 'Manual calculations cannot include biometric event references.';
  END IF;
  IF v_record.id IS NULL THEN
   RAISE EXCEPTION 'Manual calculations require an approved Attendance Register record for this employee and date.';
  END IF;
  IF NEW.source_sessions IS DISTINCT FROM v_record.sessions THEN
   RAISE EXCEPTION 'Manual calculation sessions must exactly match the approved effective Attendance Register record.';
  END IF;
  NEW.source_record_id:=v_record.id;
  SELECT s.value_text::jsonb INTO v_policy
  FROM public.attendance_daily_records r
  JOIN public.institutional_policy_settings s ON s.id=r.policy_setting_id
  WHERE r.id=v_record.id AND s.setting_key='attendance.options';
  SELECT value INTO v_status FROM jsonb_array_elements(v_policy->'attendance_statuses')
  WHERE value->>'value'=v_record.attendance_status;
  SELECT count(*) INTO v_expected_shift_count
  FROM public.attendance_work_schedules w
  CROSS JOIN LATERAL jsonb_array_elements(w.weekly_pattern) day(value)
  CROSS JOIN LATERAL jsonb_array_elements(day.value->'shifts') shift(value)
  WHERE w.id=NEW.schedule_id AND (day.value->>'weekday')::integer=extract(isodow FROM NEW.attendance_date)::integer;
  IF NEW.classification='full_day_absence' THEN
   IF v_expected_shift_count=0 THEN
    NEW.classification:='non_working_day';
    NEW.reason:='The approved employee schedule defines no shifts for this date; absence is not applicable.';
   ELSIF v_status->>'classification' IS DISTINCT FROM 'full_day_absence' OR jsonb_array_length(v_record.sessions)>0 THEN
    RAISE EXCEPTION 'Full-day absence requires an approved full-day absence status and no recorded sessions.';
   END IF;
  ELSIF NEW.classification='partial_absence' THEN
   IF v_expected_shift_count=0 THEN
    NEW.classification:='non_working_day';
    NEW.reason:='The approved employee schedule defines no shifts for this date; absence is not applicable.';
   ELSIF v_status->>'classification' IS DISTINCT FROM 'partial_absence'
    OR jsonb_array_length(v_record.sessions)=0
    OR jsonb_array_length(v_record.sessions)>=v_expected_shift_count
    OR NOT NEW.evidence_complete THEN
    RAISE EXCEPTION 'Partial absence requires an approved partial-absence status, fewer sessions than scheduled shifts and confirmed evidence.';
   END IF;
  ELSIF NEW.classification IN('holiday_exempt','approved_leave_exempt','non_working_day','needs_review','needs_configuration','rules_not_configured','not_assigned','ambiguous_schedule','mode_not_configured','mode_mismatch','ambiguous_calendar','partial_leave_requires_review') THEN
   NULL;
  ELSIF v_status->>'classification' IN('full_day_absence','partial_absence') THEN
   RAISE EXCEPTION 'The calculation classification does not match the approved manual Attendance Register status.';
  END IF;
 ELSIF NEW.source_mode='biometric' THEN
  IF NEW.source_record_id IS NOT NULL THEN RAISE EXCEPTION 'Biometric calculations cannot reference a manual Attendance Register record.'; END IF;
  SELECT w.time_zone INTO v_timezone
  FROM public.attendance_work_schedules w
  JOIN public.attendance_work_schedule_decisions d ON d.schedule_id=w.id AND d.decision='approved'
  WHERE w.id=NEW.schedule_id;
  IF v_timezone IS NULL THEN RAISE EXCEPTION 'Biometric calculations require an approved schedule timezone.'; END IF;
  SELECT count(*),count(DISTINCT e.id) INTO v_event_count,v_distinct_event_count
  FROM jsonb_array_elements_text(NEW.source_event_ids) ids(value)
  JOIN public.attendance_biometric_events e ON e.id=ids.value::uuid
  JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
  WHERE e.employee_id=NEW.employee_id AND e.event_status='mapped'
   AND (e.occurred_at AT TIME ZONE v_timezone)::date IN(NEW.attendance_date,NEW.attendance_date+1);
  IF v_event_count<>jsonb_array_length(NEW.source_event_ids) OR v_distinct_event_count<>v_event_count THEN
   RAISE EXCEPTION 'Every biometric source event must be unique, accepted, mapped to this employee and within the scheduled work-date window.';
  END IF;
  WITH selected AS(
   SELECT e.id,e.occurred_at,e.event_kind,row_number() OVER(ORDER BY e.occurred_at,e.id) rn
   FROM jsonb_array_elements_text(NEW.source_event_ids) ids(value)
   JOIN public.attendance_biometric_events e ON e.id=ids.value::uuid
   JOIN public.attendance_biometric_event_decisions d ON d.event_id=e.id AND d.decision='accepted'
   WHERE e.employee_id=NEW.employee_id AND e.event_status='mapped'
    AND (e.occurred_at AT TIME ZONE v_timezone)::date IN(NEW.attendance_date,NEW.attendance_date+1)
  )
  SELECT COALESCE(jsonb_agg(jsonb_build_object('check_in_at',a.occurred_at,'check_out_at',b.occurred_at) ORDER BY a.rn),'[]'::jsonb)
  INTO v_expected_sessions
  FROM selected a JOIN selected b ON b.rn=a.rn+1
  WHERE a.rn%2=1 AND a.event_kind='entry' AND b.event_kind='exit';
  IF v_expected_sessions IS DISTINCT FROM NEW.source_sessions THEN
   RAISE EXCEPTION 'Biometric calculation sessions must exactly match the selected accepted entry/exit event pairs.';
  END IF;
  IF NEW.classification='full_day_absence' AND NOT NEW.evidence_complete THEN
   RAISE EXCEPTION 'Biometric full-day absence requires an explicit evidence-completeness confirmation.';
  END IF;
  IF NEW.classification='partial_absence' AND NOT NEW.evidence_complete THEN
   RAISE EXCEPTION 'Biometric partial absence requires an explicit evidence-completeness confirmation.';
  END IF;
 END IF;
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION public.attendance_aggregate_financial_impact_period(p_employee_id uuid,p_period_start date,p_period_end date)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_employee public.hr_employees%ROWTYPE; v_day date; v_schedule jsonb; v_mode jsonb; v_schedule_id uuid; v_shifts integer;
 v_run public.attendance_calculation_runs%ROWTYPE; v_decision text; v_expected_events integer; v_custom_events integer; v_pending_custom_events integer; v_actual_impacts integer;
 v_status text:='calculated'; v_reasons text[]:=ARRAY[]::text[]; v_impact_count integer; v_bad_impacts integer; v_unapproved_impacts integer;
 v_currency_count integer; v_currency varchar(3); v_total numeric; v_impact_ids uuid[]:=ARRAY[]::uuid[]; v_run_ids uuid[]:=ARRAY[]::uuid[];
 v_breakdown jsonb:='{}'::jsonb; v_version integer; v_supersedes uuid; v_period_id uuid; v_period_days integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','aggregate_financial_impact_periods')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial period aggregation and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_employee_id IS NULL OR p_period_start IS NULL OR p_period_end IS NULL OR p_period_end<p_period_start THEN
  RAISE EXCEPTION 'A valid employee and pay-period date range are required.';
 END IF;
 v_period_days:=p_period_end-p_period_start+1;
 IF v_period_days>366 THEN RAISE EXCEPTION 'A financial impact period cannot exceed 366 days.'; END IF;
 SELECT * INTO v_employee FROM public.hr_employees WHERE id=p_employee_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'The employee is not available in the HR register.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||p_employee_id::text,0));
 IF EXISTS(
  SELECT 1 FROM public.attendance_financial_impact_periods p
  WHERE p.employee_id=p_employee_id AND daterange(p.period_start,p.period_end,'[]')&&daterange(p_period_start,p_period_end,'[]')
   AND (p.period_start<>p_period_start OR p.period_end<>p_period_end)
 ) THEN RAISE EXCEPTION 'This employee already has an overlapping financial impact period.'; END IF;
 FOR v_day IN SELECT generate_series(p_period_start,p_period_end,interval '1 day')::date LOOP
  IF v_day<v_employee.appointment_date OR (v_employee.separation_date IS NOT NULL AND v_day>v_employee.separation_date) THEN CONTINUE; END IF;
  v_schedule:=public.attendance_resolved_schedule(p_employee_id,v_day);
  IF v_schedule->>'status'<>'assigned' THEN
   v_status:='needs_configuration';v_reasons:=array_append(v_reasons,'No unambiguous approved schedule is assigned on '||v_day::text||'.');CONTINUE;
  END IF;
  v_schedule_id:=(v_schedule->>'schedule_id')::uuid;
  SELECT count(*) INTO v_shifts FROM public.attendance_work_schedules s
  CROSS JOIN LATERAL jsonb_array_elements(s.weekly_pattern) wd(value)
  CROSS JOIN LATERAL jsonb_array_elements(wd.value->'shifts') sh(value)
  WHERE s.id=v_schedule_id AND (wd.value->>'weekday')::integer=extract(isodow FROM v_day)::integer;
  IF v_shifts=0 THEN CONTINUE; END IF;
  v_mode:=public.attendance_effective_operating_mode(p_employee_id,v_day);
  IF v_mode->>'status'<>'configured' THEN
   v_status:='needs_configuration';v_reasons:=array_append(v_reasons,'No unambiguous approved operating mode is configured on '||v_day::text||'.');CONTINUE;
  END IF;
  SELECT r.* INTO v_run FROM public.attendance_calculation_runs r
  WHERE r.employee_id=p_employee_id AND r.attendance_date=v_day
  ORDER BY r.created_at DESC,r.id DESC LIMIT 1;
  IF NOT FOUND THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'No daily Attendance calculation exists for scheduled work date '||v_day::text||'; absence is not inferred.');CONTINUE;
  END IF;
  SELECT d.decision INTO v_decision FROM public.attendance_calculation_decisions d WHERE d.calculation_run_id=v_run.id;
  IF v_decision IS DISTINCT FROM 'approved' THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'The latest daily Attendance calculation is not approved for '||v_day::text||'.');CONTINUE;
  END IF;
  IF v_run.schedule_id IS DISTINCT FROM v_schedule_id
   OR v_run.schedule_assignment_id IS DISTINCT FROM (v_schedule->>'assignment_id')::uuid
   OR v_run.operating_mode_assignment_id IS DISTINCT FROM (v_mode->>'assignment_id')::uuid
   OR v_run.source_mode IS DISTINCT FROM v_mode->>'operating_mode' THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'The approved daily calculation no longer matches the effective schedule or operating mode on '||v_day::text||'.');CONTINUE;
  END IF;
  IF NOT private.attendance_run_evidence_is_current(v_run) THEN
   v_status:='needs_review';
   v_reasons:=array_append(v_reasons,'Approved register evidence has changed on '||v_day::text||'. Recalculate and independently approve the day.');CONTINUE;
  END IF;
  v_run_ids:=array_append(v_run_ids,v_run.id);
  IF v_run.classification IN('needs_review','needs_configuration','not_assigned','ambiguous_schedule','mode_not_configured','mode_mismatch','rules_not_configured','ambiguous_calendar','partial_leave_requires_review') THEN
   v_status:=CASE WHEN v_run.classification='needs_configuration' OR v_run.classification='not_assigned' OR v_run.classification='ambiguous_schedule' OR v_run.classification='mode_not_configured' OR v_run.classification='rules_not_configured' OR v_run.classification='ambiguous_calendar' THEN 'needs_configuration' ELSE CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END END;
   v_reasons:=array_append(v_reasons,'The daily Attendance calculation requires review or configuration on '||v_day::text||'.');CONTINUE;
  END IF;
  v_expected_events:=CASE v_run.classification WHEN 'full_day_absence' THEN 1 WHEN 'partial_absence' THEN 1 WHEN 'late' THEN 1 WHEN 'early_departure' THEN 1 WHEN 'late_and_early_departure' THEN 2 ELSE 0 END;
  SELECT count(*) FILTER(WHERE d.decision='approved'),count(*) FILTER(WHERE d.decision IS NULL)
  INTO v_custom_events,v_pending_custom_events
  FROM public.attendance_financial_other_events e
  LEFT JOIN public.attendance_financial_other_event_decisions d ON d.other_event_id=e.id
  WHERE e.calculation_run_id=v_run.id;
  IF v_pending_custom_events>0 THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'One or more additional attendance events are awaiting independent approval on '||v_day::text||'.');
  END IF;
  v_expected_events:=v_expected_events+v_custom_events;
  SELECT count(*) INTO v_actual_impacts FROM public.attendance_financial_impacts i WHERE i.calculation_run_id=v_run.id;
  IF v_actual_impacts<v_expected_events THEN
   v_status:='needs_configuration';
   v_reasons:=array_append(v_reasons,'One or more attendance financial events have no calculated policy impact for '||v_day::text||'.');
  ELSIF v_actual_impacts>v_expected_events THEN
   v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
   v_reasons:=array_append(v_reasons,'Unexpected or superseded financial impacts exist for '||v_day::text||'; the period cannot include them automatically.');
  END IF;
 END LOOP;
 SELECT count(*),count(*) FILTER(WHERE i.impact_status<>'calculated' OR i.proposed_amount IS NULL OR i.currency_code IS NULL),
  count(*) FILTER(WHERE d.decision IS DISTINCT FROM 'approved'),
  count(DISTINCT i.currency_code),min(i.currency_code),sum(i.proposed_amount),
  COALESCE(array_agg(i.id ORDER BY i.attendance_date,i.event_type),'{}'::uuid[]),
  COALESCE(jsonb_agg(jsonb_build_object('impact_id',i.id,'calculation_run_id',i.calculation_run_id,'attendance_date',i.attendance_date,'event_type',i.event_type,'quantity',i.quantity,'quantity_unit',i.quantity_unit,'proposed_amount',i.proposed_amount,'currency_code',i.currency_code,'impact_status',i.impact_status,'policy_version_id',i.policy_version_id,'rule_snapshot',i.rule_snapshot,'decision',d.decision) ORDER BY i.attendance_date,i.event_type),'[]'::jsonb)
 INTO v_impact_count,v_bad_impacts,v_unapproved_impacts,v_currency_count,v_currency,v_total,v_impact_ids,v_breakdown
 FROM public.attendance_financial_impacts i
 LEFT JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id
 WHERE i.calculation_run_id=ANY(v_run_ids);
 IF v_bad_impacts>0 THEN
  v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_configuration' END;
  v_reasons:=array_append(v_reasons,'One or more financial event impacts are incomplete or awaiting policy configuration.');
 END IF;
 IF v_unapproved_impacts>0 THEN
  v_status:=CASE WHEN v_status='needs_configuration' THEN v_status ELSE 'needs_review' END;
  v_reasons:=array_append(v_reasons,'Every daily financial impact must be independently approved before period aggregation.');
 END IF;
 IF v_currency_count>1 THEN
  v_status:='needs_review';v_reasons:=array_append(v_reasons,'Financial impacts use more than one currency; conversion must be explicitly configured before aggregation.');
 END IF;
 IF v_impact_count=0 AND v_status='calculated' THEN v_status:='no_impact'; END IF;
 IF v_status<>'calculated' THEN v_total:=NULL; END IF;
 IF v_currency_count<>1 THEN v_currency:=NULL; END IF;
 SELECT COALESCE(max(version),0)+1 INTO v_version FROM public.attendance_financial_impact_periods
 WHERE employee_id=p_employee_id AND period_start=p_period_start AND period_end=p_period_end;
 SELECT id INTO v_supersedes FROM public.attendance_financial_impact_periods
 WHERE employee_id=p_employee_id AND period_start=p_period_start AND period_end=p_period_end ORDER BY version DESC LIMIT 1;
 INSERT INTO public.attendance_financial_impact_periods(employee_id,period_start,period_end,version,supersedes_id,period_status,total_amount,currency_code,impact_ids,calculation_run_ids,breakdown,reason,created_by,source_correction_ids)
 VALUES(p_employee_id,p_period_start,p_period_end,v_version,v_supersedes,v_status,v_total,v_currency,v_impact_ids,v_run_ids,jsonb_build_object('items',v_breakdown),
  CASE WHEN cardinality(v_reasons)=0 THEN 'All scheduled work dates and approved financial impacts are complete.' ELSE array_to_string(v_reasons,' ') END,auth.uid(),private.attendance_corrections_in_period(p_employee_id,p_period_start,p_period_end))
 RETURNING id INTO v_period_id;
 RETURN jsonb_build_object('id',v_period_id,'period_status',v_status,'total_amount',v_total,'currency_code',v_currency,'version',v_version,'reason',CASE WHEN cardinality(v_reasons)=0 THEN 'All scheduled work dates and approved financial impacts are complete.' ELSE array_to_string(v_reasons,' ') END);
END $$;

CREATE OR REPLACE FUNCTION public.attendance_prepare_payroll_handoff(p_period_ids uuid[],p_idempotency_key uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE
 v_period_ids uuid[];v_impact_ids uuid[];v_existing public.attendance_payroll_handoff_batches%ROWTYPE;
 v_batch public.attendance_payroll_handoff_batches%ROWTYPE;v_count integer;v_total integer;v_reference text;v_hash text;v_payload jsonb;
 v_action text;v_supersedes uuid[];v_replacements jsonb;v_pending_replacements integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','export_financial_impacts')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') THEN
  RAISE EXCEPTION 'Attendance financial export and HR view permissions are required.' USING ERRCODE='42501';
 END IF;
 IF p_idempotency_key IS NULL OR p_period_ids IS NULL OR cardinality(p_period_ids)<1 OR cardinality(p_period_ids)>100
  OR array_position(p_period_ids,NULL) IS NOT NULL THEN
  RAISE EXCEPTION 'A unique idempotency key and between one and 100 approved period IDs are required.';
 END IF;
 SELECT array_agg(x ORDER BY x) INTO v_period_ids FROM (SELECT DISTINCT unnest(p_period_ids) AS x) q;
 IF cardinality(v_period_ids)<>cardinality(p_period_ids) THEN RAISE EXCEPTION 'Duplicate period IDs are not allowed in a handoff batch.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||':'||p_idempotency_key::text,0));
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||p.employee_id::text,0))
 FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids) ORDER BY p.employee_id;
 IF EXISTS(SELECT 1 FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids)
  AND NOT private.attendance_period_evidence_is_current(p)) THEN
  RAISE EXCEPTION 'Attendance period evidence changed. Recalculate and approve a replacement period before exporting.';
 END IF;
 SELECT * INTO v_existing FROM public.attendance_payroll_handoff_batches
 WHERE created_by=auth.uid() AND idempotency_key=p_idempotency_key;
 IF FOUND THEN
  IF v_existing.period_ids IS DISTINCT FROM v_period_ids THEN
   RAISE EXCEPTION 'The idempotency key was already used for a different set of Attendance periods.';
  END IF;
  RETURN jsonb_build_object('batch_id',v_existing.id,'batch_reference',v_existing.batch_reference,'contract_version',v_existing.contract_version,
   'handoff_action',v_existing.handoff_action,'supersedes_batch_ids',to_jsonb(v_existing.supersedes_batch_ids),
   'period_count',v_existing.period_count,'item_count',v_existing.item_count,'payload_hash',v_existing.payload_hash,'reused',true);
 END IF;
 PERFORM 1 FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids) ORDER BY p.id FOR UPDATE;
 SELECT count(*) INTO v_count
 FROM unnest(v_period_ids) q(id)
 LEFT JOIN public.attendance_financial_impact_periods p ON p.id=q.id
 LEFT JOIN public.attendance_financial_impact_period_decisions d ON d.period_id=p.id AND d.decision='approved'
 WHERE p.id IS NULL OR p.period_status NOT IN('calculated','no_impact') OR d.id IS NULL
  OR (p.period_status='calculated' AND (COALESCE(cardinality(p.impact_ids),0)=0 OR p.currency_code IS NULL OR p.total_amount IS NULL))
  OR (p.period_status='no_impact' AND (COALESCE(cardinality(p.impact_ids),0)<>0 OR p.currency_code IS NOT NULL OR p.total_amount IS NOT NULL))
  OR EXISTS(
   SELECT 1 FROM public.attendance_financial_impact_periods newer
   WHERE newer.employee_id=p.employee_id AND newer.period_start=p.period_start AND newer.period_end=p.period_end
    AND newer.version>p.version
  );
 IF v_count>0 THEN RAISE EXCEPTION 'Every exported period must be the latest independently approved calculated or no-impact version.'; END IF;
 WITH prior AS (
  SELECT p.id AS current_period_id,older.id AS prior_period_id,older.version AS prior_period_version,
   b.id AS previous_batch_id,a.outcome AS previous_outcome
  FROM public.attendance_financial_impact_periods p
  JOIN public.attendance_financial_impact_periods older
   ON older.employee_id=p.employee_id AND older.period_start=p.period_start AND older.period_end=p.period_end AND older.version<p.version
  JOIN public.attendance_payroll_handoff_periods hp ON hp.period_id=older.id
  JOIN public.attendance_payroll_handoff_batches b ON b.id=hp.batch_id
  LEFT JOIN public.attendance_payroll_handoff_acknowledgements a ON a.batch_id=b.id
  WHERE p.id=ANY(v_period_ids)
  ORDER BY p.id,older.version DESC,b.created_at DESC
 )
 SELECT array_agg(DISTINCT previous_batch_id ORDER BY previous_batch_id),
  COALESCE(jsonb_agg(jsonb_build_object('period_id',current_period_id,'prior_period_id',prior_period_id,
   'prior_period_version',prior_period_version,'supersedes_batch_id',previous_batch_id,'previous_outcome',previous_outcome)
   ORDER BY current_period_id,prior_period_version),'[]'::jsonb),
  count(*) FILTER(WHERE previous_outcome IS NULL)
 INTO v_supersedes,v_replacements,v_pending_replacements FROM prior;
 IF COALESCE(v_pending_replacements,0)>0 THEN
  RAISE EXCEPTION 'A prior Payroll handoff for a superseded period has no acknowledgement; reconcile it before exporting a replacement.';
 END IF;
 IF EXISTS(
  SELECT 1 FROM public.attendance_financial_impact_periods p
  WHERE p.id=ANY(v_period_ids) AND p.period_status='no_impact'
   AND NOT EXISTS(
    SELECT 1 FROM public.attendance_financial_impact_periods older
    JOIN public.attendance_payroll_handoff_periods hp ON hp.period_id=older.id
    JOIN public.attendance_payroll_handoff_batches b ON b.id=hp.batch_id
    WHERE older.employee_id=p.employee_id AND older.period_start=p.period_start
     AND older.period_end=p.period_end AND older.version<p.version
   )
 ) THEN RAISE EXCEPTION 'A no-impact period can be handed off only to replace a previously exported period.'; END IF;
 v_supersedes:=COALESCE(v_supersedes,ARRAY[]::uuid[]);
 v_action:=CASE WHEN cardinality(v_supersedes)>0 THEN 'replacement' ELSE 'initial' END;
 IF EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_periods hp WHERE hp.period_id=ANY(v_period_ids)) THEN
  RAISE EXCEPTION 'One or more exact Attendance period versions have already been handed off.';
 END IF;
 SELECT COALESCE(sum(cardinality(p.impact_ids)),0)::integer INTO v_total
 FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids);
 SELECT COALESCE(array_agg(x ORDER BY x),ARRAY[]::uuid[]) INTO v_impact_ids
 FROM (SELECT DISTINCT unnest(p.impact_ids) AS x FROM public.attendance_financial_impact_periods p WHERE p.id=ANY(v_period_ids)) q;
 IF v_total>500 OR cardinality(v_impact_ids)<>v_total OR (v_total=0 AND cardinality(v_supersedes)=0) THEN
  RAISE EXCEPTION 'Selected periods may contain up to 500 distinct impacts; a zero-impact export is allowed only as a replacement.';
 END IF;
 PERFORM 1 FROM public.attendance_financial_impacts i WHERE i.id=ANY(v_impact_ids) ORDER BY i.id FOR UPDATE;
 SELECT count(*) INTO v_count
 FROM unnest(v_impact_ids) q(id)
 LEFT JOIN public.attendance_financial_impacts i ON i.id=q.id
 LEFT JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 LEFT JOIN public.attendance_financial_policy_decisions pdp ON pdp.policy_version_id=i.policy_version_id AND pdp.decision='approved'
 WHERE i.id IS NULL OR d.id IS NULL OR pdp.id IS NULL OR i.impact_status<>'calculated'
  OR i.proposed_amount IS NULL OR i.proposed_amount<0 OR i.currency_code IS NULL OR i.policy_version_id IS NULL;
 IF v_count>0 THEN RAISE EXCEPTION 'Every period item must have approved policy and impact decisions, a complete calculation and currency.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_items x
  WHERE x.impact_id=ANY(v_impact_ids) AND NOT(x.batch_id=ANY(v_supersedes))) THEN
  RAISE EXCEPTION 'An Attendance impact was already handed off outside the superseded period lineage.';
 END IF;
 v_reference:='SU-IFMS-ATT-'||to_char(clock_timestamp(),'YYYYMMDD')||'-'||upper(replace(gen_random_uuid()::text,'-',''));
 SELECT jsonb_build_object(
  'schema','su-ifms.attendance.payroll-handoff','contract_version','1.0','batch_reference',v_reference,
  'consumer_system','PAYROLL','handoff_action',v_action,'supersedes_batch_ids',to_jsonb(v_supersedes),'replacements',v_replacements,
  'period_count',cardinality(v_period_ids),'period_ids',to_jsonb(v_period_ids),'item_count',cardinality(v_impact_ids),
  'periods',(SELECT COALESCE(jsonb_agg(jsonb_build_object(
   'period_id',p.id,'employee_id',p.employee_id,'period_start',p.period_start,'period_end',p.period_end,
   'period_version',p.version,'period_status',p.period_status,'total_amount',COALESCE(p.total_amount,0),
   'currency_code',p.currency_code,'impact_count',cardinality(p.impact_ids),
   'calculation_run_ids',to_jsonb(p.calculation_run_ids),'breakdown',p.breakdown,'reason',p.reason,
   'period_approval',jsonb_build_object('decision','approved','decision_id',pd.id,'decided_by',pd.decided_by,'decided_at',pd.decided_at)
  ) ORDER BY p.employee_id,p.period_start),'[]'::jsonb)
   FROM public.attendance_financial_impact_periods p
   JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
   WHERE p.id=ANY(v_period_ids)),
  'items',COALESCE(jsonb_agg(jsonb_build_object(
   'source_system','SU-IFMS','source_table','attendance_financial_impacts','source_id',i.id,
   'period_id',p.id,'period_version',p.version,'period_start',p.period_start,'period_end',p.period_end,
   'period_approval',jsonb_build_object('decision','approved','decision_id',pd.id,'decided_by',pd.decided_by,'decided_at',pd.decided_at),
   'calculation_run_id',i.calculation_run_id,'employee_id',i.employee_id,'employee_number',e.employee_number,
   'attendance_date',i.attendance_date,'event_type',i.event_type,'quantity',i.quantity,'quantity_unit',i.quantity_unit,
   'proposed_amount',i.proposed_amount,'currency_code',i.currency_code,
   'classification_value_id',i.classification_value_id,'policy_version_id',i.policy_version_id,
   'policy_approval',jsonb_build_object('decision','approved','decision_id',pdp.id,'decided_by',pdp.decided_by,'decided_at',pdp.decided_at),
   'approval',jsonb_build_object('decision','approved','decision_id',d.id,'decided_by',d.decided_by,'decided_at',d.decided_at),
   'source_snapshot',jsonb_build_object('impact_status',i.impact_status,'base_reference',i.base_reference,
    'rule_snapshot',i.rule_snapshot,'breakdown',i.breakdown,'reason',i.reason,'source_created_at',i.created_at,
    'calculation_source',jsonb_build_object('source_mode',r.source_mode,'source_record_id',r.source_record_id,
     'source_event_ids',r.source_event_ids,'schedule_id',r.schedule_id,'schedule_assignment_id',r.schedule_assignment_id,
     'operating_mode_assignment_id',r.operating_mode_assignment_id))
  ) ORDER BY i.id),'[]'::jsonb)
 ) INTO v_payload
 FROM public.attendance_financial_impacts i
 JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 JOIN public.attendance_financial_policy_decisions pdp ON pdp.policy_version_id=i.policy_version_id AND pdp.decision='approved'
 JOIN public.attendance_financial_impact_periods p ON i.id=ANY(p.impact_ids) AND p.id=ANY(v_period_ids)
 JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
 JOIN public.attendance_calculation_runs r ON r.id=i.calculation_run_id
 JOIN public.hr_employees e ON e.id=i.employee_id
 WHERE i.id=ANY(v_impact_ids);
 v_hash:=md5(v_payload::text);
 INSERT INTO public.attendance_payroll_handoff_batches(batch_reference,idempotency_key,period_ids,handoff_action,supersedes_batch_ids,requested_impact_ids,period_count,item_count,payload_hash,created_by)
 VALUES(v_reference,p_idempotency_key,v_period_ids,v_action,v_supersedes,v_impact_ids,cardinality(v_period_ids),cardinality(v_impact_ids),v_hash,auth.uid())
 RETURNING * INTO v_batch;
 INSERT INTO public.attendance_payroll_handoff_payloads(batch_id,payload,payload_hash,created_by)
 VALUES(v_batch.id,v_payload,v_hash,auth.uid());
 INSERT INTO public.attendance_payroll_handoff_periods(
  batch_id,period_id,period_version,period_start,period_end,period_status,total_amount,currency_code,impact_count,
  period_decision_id,period_approved_by,period_approved_at,period_approval_note
 )
 SELECT v_batch.id,p.id,p.version,p.period_start,p.period_end,p.period_status,p.total_amount,p.currency_code,cardinality(p.impact_ids),
  pd.id,pd.decided_by,pd.decided_at,pd.decision_note
 FROM public.attendance_financial_impact_periods p
 JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
 WHERE p.id=ANY(v_period_ids);
 INSERT INTO public.attendance_payroll_handoff_items(
  batch_id,period_id,period_version,period_start,period_end,period_decision_id,period_approved_by,period_approved_at,period_approval_note,
  impact_id,calculation_run_id,employee_id,employee_number,attendance_date,event_type,quantity,quantity_unit,proposed_amount,currency_code,
  classification_value_id,policy_version_id,policy_decision_id,policy_approved_by,policy_approved_at,
  impact_decision_id,impact_approved_by,impact_approved_at,impact_approval_note,source_record_id,source_event_ids,source_mode,source_snapshot
 )
 SELECT v_batch.id,p.id,p.version,p.period_start,p.period_end,pd.id,pd.decided_by,pd.decided_at,pd.decision_note,
  i.id,i.calculation_run_id,i.employee_id,e.employee_number,i.attendance_date,i.event_type,i.quantity,i.quantity_unit,i.proposed_amount,
  i.currency_code,i.classification_value_id,i.policy_version_id,pdp.id,pdp.decided_by,pdp.decided_at,
  d.id,d.decided_by,d.decided_at,d.decision_note,r.source_record_id,COALESCE(r.source_event_ids,'[]'::jsonb),r.source_mode,
  jsonb_build_object('impact_status',i.impact_status,'base_reference',i.base_reference,'rule_snapshot',i.rule_snapshot,
   'breakdown',i.breakdown,'reason',i.reason,'source_created_at',i.created_at,
   'calculation_source',jsonb_build_object('source_mode',r.source_mode,'source_record_id',r.source_record_id,
    'source_event_ids',r.source_event_ids,'schedule_id',r.schedule_id,'schedule_assignment_id',r.schedule_assignment_id,
    'operating_mode_assignment_id',r.operating_mode_assignment_id))
 FROM public.attendance_financial_impacts i
 JOIN public.attendance_financial_impact_decisions d ON d.impact_id=i.id AND d.decision='approved'
 JOIN public.attendance_financial_policy_decisions pdp ON pdp.policy_version_id=i.policy_version_id AND pdp.decision='approved'
 JOIN public.attendance_financial_impact_periods p ON i.id=ANY(p.impact_ids) AND p.id=ANY(v_period_ids)
 JOIN public.attendance_financial_impact_period_decisions pd ON pd.period_id=p.id AND pd.decision='approved'
 JOIN public.attendance_calculation_runs r ON r.id=i.calculation_run_id
 JOIN public.hr_employees e ON e.id=i.employee_id
 WHERE i.id=ANY(v_impact_ids);
 GET DIAGNOSTICS v_count=ROW_COUNT;
 IF v_count<>cardinality(v_impact_ids) THEN RAISE EXCEPTION 'The complete approved Attendance period set could not be exported.'; END IF;
 RETURN jsonb_build_object('batch_id',v_batch.id,'batch_reference',v_batch.batch_reference,'contract_version',v_batch.contract_version,
  'handoff_action',v_batch.handoff_action,'supersedes_batch_ids',to_jsonb(v_batch.supersedes_batch_ids),
  'period_count',v_batch.period_count,'item_count',v_batch.item_count,'payload_hash',v_batch.payload_hash,'reused',false);
END $$;

CREATE OR REPLACE FUNCTION private.payroll_no_impact_period(p_employee uuid,p_start date,p_end date)
RETURNS uuid LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT fp.id FROM public.attendance_financial_impact_periods fp
 JOIN public.attendance_financial_impact_period_decisions d ON d.period_id=fp.id AND d.decision='approved'
 WHERE fp.employee_id=p_employee AND fp.period_start=p_start AND fp.period_end=p_end AND fp.period_status='no_impact'
   AND private.attendance_period_evidence_is_current(fp)
   AND cardinality(fp.impact_ids)=0 AND fp.total_amount IS NULL AND fp.currency_code IS NULL AND d.decided_by<>fp.created_by
   AND NOT EXISTS(SELECT 1 FROM public.attendance_financial_impact_periods newer WHERE newer.employee_id=fp.employee_id
     AND newer.period_start=fp.period_start AND newer.period_end=fp.period_end AND newer.version>fp.version)
$$;

CREATE OR REPLACE FUNCTION private.payroll_assert_attendance(p_run uuid)
RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
 -- Serialize with Attendance calculation/export for every selected employee.
 PERFORM pg_advisory_xact_lock(hashtextextended('attendance-financial-period:'||a.employee_id::text,0))
 FROM (
   SELECT l.employee_id FROM private.payroll_attendance_links l WHERE l.run_id=p_run
   UNION SELECT z.employee_id FROM private.payroll_no_impact_coverage z WHERE z.run_id=p_run
   ORDER BY employee_id
 ) a;
 IF EXISTS(SELECT 1 FROM private.payroll_no_impact_coverage z
    JOIN public.attendance_financial_impact_periods fp ON fp.id=z.attendance_period_id
    WHERE z.run_id=p_run AND private.payroll_no_impact_period(z.employee_id,fp.period_start,fp.period_end) IS DISTINCT FROM z.attendance_period_id)
   THEN RAISE EXCEPTION 'payroll_attendance_unready' USING ERRCODE='23514'; END IF;
 IF EXISTS(
   SELECT 1 FROM private.payroll_attendance_links l
   JOIN public.attendance_payroll_handoff_periods h ON h.id=l.handoff_period_id
   JOIN public.attendance_financial_impact_periods p ON p.id=h.period_id
   LEFT JOIN public.attendance_payroll_handoff_acknowledgements a ON a.batch_id=l.batch_id
   WHERE l.run_id=p_run AND (
     NOT private.attendance_period_evidence_is_current(p)
     OR EXISTS(SELECT 1 FROM public.attendance_financial_impact_periods newer WHERE newer.employee_id=p.employee_id
       AND newer.period_start=p.period_start AND newer.period_end=p.period_end AND newer.version>p.version)
     OR h.impact_count<>(SELECT count(*) FROM public.attendance_payroll_handoff_items it WHERE it.batch_id=h.batch_id AND it.period_id=h.period_id)
     OR (h.period_status='calculated' AND h.total_amount IS DISTINCT FROM
        (SELECT sum(it.proposed_amount) FROM public.attendance_payroll_handoff_items it WHERE it.batch_id=h.batch_id AND it.period_id=h.period_id))
     OR EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_items it WHERE it.batch_id=h.batch_id AND it.period_id=h.period_id
        AND (it.currency_code IS DISTINCT FROM h.currency_code OR it.employee_id<>l.employee_id))
     OR EXISTS(SELECT 1 FROM private.payroll_attendance_consumption c
        JOIN public.attendance_payroll_handoff_periods old_h ON old_h.id=c.handoff_period_id
        JOIN public.attendance_financial_impact_periods old_p ON old_p.id=old_h.period_id
        WHERE old_p.employee_id=l.employee_id AND old_h.period_end>=h.period_start AND old_h.period_start<=h.period_end
        AND (c.handoff_period_id=l.handoff_period_id OR old_h.period_status='calculated') AND c.run_id<>p_run
        AND (c.retired_at IS NULL OR NOT private.payroll_predecessor(p_run,c.run_id)))
     OR (a.id IS NOT NULL AND (a.outcome<>'accepted' OR a.external_reference<>'SU-IFMS-PAYROLL:'||l.batch_id::text))
   )
 ) THEN RAISE EXCEPTION 'payroll_attendance_unready' USING ERRCODE='23514'; END IF;
END $$;

CREATE OR REPLACE FUNCTION private.validate_attendance_financial_impact_period_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_period public.attendance_financial_impact_periods%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_financial_impact_periods')
  OR NOT public.has_permission('attendance','view') OR NOT public.has_permission('hr','view') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'Attendance financial impact period approval permission is required.' USING ERRCODE='42501';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('attendance-financial-period:'||p.employee_id::text,0))
 FROM public.attendance_financial_impact_periods p WHERE p.id=NEW.period_id;
 SELECT * INTO v_period FROM public.attendance_financial_impact_periods WHERE id=NEW.period_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Financial impact period was not found.'; END IF;
 IF NEW.decision='approved' AND NOT private.attendance_period_evidence_is_current(v_period) THEN
  RAISE EXCEPTION 'Attendance period evidence changed. Recalculate and approve a replacement period.' USING ERRCODE='23514';
 END IF;
 IF v_period.created_by=NEW.decided_by THEN RAISE EXCEPTION 'A financial impact period creator cannot approve their own period.'; END IF;
 IF NEW.decision='approved' THEN
  IF v_period.period_status='calculated' AND (
   cardinality(v_period.impact_ids)<1 OR v_period.total_amount IS NULL OR v_period.currency_code IS NULL
  ) THEN RAISE EXCEPTION 'A calculated period must contain fully resolved impacts, a total and one currency.'; END IF;
  IF v_period.period_status='no_impact' AND (
   cardinality(v_period.impact_ids)<>0
   OR v_period.total_amount IS NOT NULL OR v_period.currency_code IS NOT NULL
  ) THEN RAISE EXCEPTION 'A no-impact period must contain no financial impacts, total or currency.'; END IF;
  IF v_period.period_status NOT IN('calculated','no_impact') THEN
   RAISE EXCEPTION 'Only a fully calculated or reviewed no-impact period can be approved.';
  END IF;
 END IF;
 RETURN NEW;
END $$;
