-- A precision failure is reviewable at calculation but cannot enter the approval queue.
CREATE FUNCTION private.payroll_validate_financial_readiness()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status IN ('submitted','approved')
  AND (EXISTS(SELECT 1 FROM public.payroll_run_results r JOIN public.payroll_result_lines l ON l.result_id=r.id
    WHERE r.run_id=NEW.id AND (l.amount<0 OR l.amount<>trunc(l.amount,2)))
   OR (SELECT sum(r.gross_pay+r.employer_contributions)>=1000000000000000000
       FROM public.payroll_run_results r WHERE r.run_id=NEW.id)) THEN
   RAISE EXCEPTION 'payroll_finance_currency_precision' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.payroll_validate_financial_readiness() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER payroll_validate_financial_readiness BEFORE UPDATE OF status ON public.payroll_runs
 FOR EACH ROW EXECUTE FUNCTION private.payroll_validate_financial_readiness();

CREATE OR REPLACE FUNCTION private.payroll_move_workflow(p_org uuid,p_action text,p_payload jsonb,p_actor uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
 r public.payroll_runs%ROWTYPE; per public.payroll_periods%ROWTYPE; pay public.payroll_payments%ROWTYPE;
 id uuid; policy uuid; x record; rec record;
 run_id_ uuid:=(p_payload->>'run_id')::uuid; period_id_ uuid:=(p_payload->>'period_id')::uuid;
 employee uuid:=(p_payload->>'employee_id')::uuid; batch uuid:=(p_payload->>'batch_id')::uuid;
 asof date:=(p_payload->>'effective_on')::date; code text:=btrim(p_payload->>'component_code');
 cur text:=btrim(p_payload->>'currency_code'); kind_ text:=p_payload->>'kind';
 ref text:=btrim(p_payload->>'reference'); reason text:=btrim(p_payload->>'reason');
 next_ text; prior_period uuid:=(p_payload->>'historical_period_id')::uuid;
BEGIN
 IF length(ref)>240 OR length(reason)>1000 THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
 IF p_action='open_period' THEN
  IF COALESCE(length(btrim(p_payload->>'name')),0) NOT BETWEEN 1 AND 160 OR p_payload->>'starts_on' IS NULL
     OR p_payload->>'ends_on' IS NULL OR
     ((p_payload->>'ends_on')::date-(p_payload->>'starts_on')::date) NOT BETWEEN 0 AND 365 THEN
    RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
  END IF;
  IF EXISTS(SELECT 1 FROM public.payroll_periods pp WHERE pp.org_unit_id=p_org
     AND pp.starts_on<=(p_payload->>'ends_on')::date AND pp.ends_on>=(p_payload->>'starts_on')::date) THEN
    RAISE EXCEPTION 'payroll_conflict' USING ERRCODE='23505';
  END IF;
  INSERT INTO public.payroll_periods(org_unit_id,name,starts_on,ends_on,created_by)
  VALUES(p_org,btrim(p_payload->>'name'),(p_payload->>'starts_on')::date,(p_payload->>'ends_on')::date,p_actor) RETURNING payroll_periods.id INTO id;
  RETURN jsonb_build_object('id',id,'status','open');
 END IF;
 IF run_id_ IS NOT NULL THEN
  SELECT * INTO r FROM public.payroll_runs pr WHERE pr.id=run_id_ AND pr.org_unit_id=p_org FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501'; END IF;
  period_id_:=r.period_id;
 END IF;
 SELECT * INTO per FROM public.payroll_periods pp WHERE pp.id=period_id_ AND pp.org_unit_id=p_org FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501'; END IF;
 IF p_action IN ('close_period','reopen_period') THEN
  IF COALESCE(reason,'')='' OR per.created_by=p_actor OR
   (p_action='close_period' AND (per.status<>'open' OR EXISTS(SELECT 1 FROM public.payroll_runs pr
     WHERE pr.period_id=per.id AND pr.status NOT IN ('reconciled','payment_cancelled','reversed','rejected'))))
   OR (p_action='reopen_period' AND per.status<>'closed') THEN
      RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514';
  END IF;
  next_:=CASE WHEN p_action='close_period' THEN 'closed' ELSE 'open' END;
  UPDATE public.payroll_periods SET status=next_ WHERE payroll_periods.id=per.id;
  RETURN jsonb_build_object('id',per.id,'status',next_);
 END IF;
 IF per.status<>'open' THEN RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514'; END IF;
 IF p_action='create_run' THEN
   IF COALESCE(kind_,'') NOT IN ('regular','supplementary','correction','final') OR NOT EXISTS(
      SELECT 1 FROM public.currencies cv WHERE cv.currency_code=cur)
      OR ((kind_='correction')<>(p_payload->>'replaces_run_id' IS NOT NULL)) THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
   IF kind_='correction' AND NOT EXISTS(SELECT 1 FROM public.payroll_runs rr WHERE rr.id=(p_payload->>'replaces_run_id')::uuid
        AND rr.org_unit_id=p_org AND rr.period_id=per.id AND rr.status IN ('reversed','payment_cancelled') AND rr.currency_code=cur) THEN
     RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514';
   END IF;
   INSERT INTO public.payroll_runs(org_unit_id,period_id,currency_code,kind,replaces_run_id,created_by)
   VALUES(p_org,per.id,cur,kind_,(p_payload->>'replaces_run_id')::uuid,p_actor) RETURNING payroll_runs.id INTO id;
   RETURN jsonb_build_object('id',id,'status','draft');
 END IF;
 IF r.id IS NULL THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
 IF p_action IN ('add_input','approve_input','void_input','attach_attendance','detach_attendance') THEN
   IF r.status NOT IN ('draft','calculated','rejected') THEN RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514'; END IF;
   IF p_action='add_input' THEN
     IF code IS NULL OR code !~ '^[A-Za-z0-9_.-]{1,80}$' OR COALESCE(ref,'')='' OR ref LIKE 'SU-IFMS-RECOVERY:%' OR asof IS NULL
        OR asof NOT BETWEEN per.starts_on AND per.ends_on OR private.payroll_employee_unit(employee,asof) IS DISTINCT FROM p_org
        OR ((p_payload->>'amount' IS NULL)=(p_payload->>'quantity' IS NULL)) THEN
       RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
     END IF;
     IF prior_period IS NOT NULL AND NOT EXISTS(
       SELECT 1 FROM public.payroll_periods pp JOIN public.payroll_runs prev ON prev.period_id=pp.id
       JOIN public.payroll_run_results pr ON pr.run_id=prev.id
       WHERE pp.id=prior_period AND pp.org_unit_id=p_org AND pp.ends_on<per.starts_on AND pr.employee_id=employee
        AND prev.currency_code=r.currency_code AND prev.status IN ('finalized','payment_prepared','payment_authorized','settled','reconciled')
     ) THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
     INSERT INTO public.payroll_run_inputs(run_id,employee_id,component_code,effective_on,amount,quantity,reference,created_by,historical_period_id)
     VALUES(r.id,employee,code,asof,CASE WHEN p_payload->>'amount' IS NOT NULL THEN private.payroll_decimal(p_payload->>'amount') END,
         CASE WHEN p_payload->>'quantity' IS NOT NULL THEN private.payroll_decimal(p_payload->>'quantity') END,ref,p_actor,prior_period)
     RETURNING payroll_run_inputs.id INTO id;
   ELSIF p_action='approve_input' THEN
     UPDATE public.payroll_run_inputs q SET approved_by=p_actor,approved_at=now() WHERE q.id=(p_payload->>'input_id')::uuid
       AND q.run_id=r.id AND q.voided_at IS NULL AND q.approved_by IS NULL AND q.created_by<>p_actor RETURNING q.id INTO id;
     IF id IS NULL THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
   ELSIF p_action='void_input' THEN
     IF COALESCE(reason,'')='' THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
     UPDATE public.payroll_run_inputs q SET voided_at=now(),voided_by=p_actor,void_reason=reason
      WHERE q.id=(p_payload->>'input_id')::uuid AND q.run_id=r.id AND q.voided_at IS NULL AND q.created_by<>p_actor RETURNING q.id INTO id;
     IF id IS NULL THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
   ELSIF p_action='detach_attendance' THEN
     DELETE FROM private.payroll_attendance_links al WHERE al.run_id=r.id AND al.batch_id=batch;
     IF NOT FOUND THEN RAISE EXCEPTION 'payroll_attendance_unready' USING ERRCODE='23514'; END IF;
     id:=batch;
   ELSE
     INSERT INTO private.payroll_attendance_links(run_id,handoff_period_id,batch_id,employee_id,created_by)
     SELECT r.id,h.id,h.batch_id,fp.employee_id,p_actor
     FROM public.attendance_payroll_handoff_periods h
     JOIN public.attendance_financial_impact_periods fp ON fp.id=h.period_id
     JOIN public.attendance_financial_impact_period_decisions dec ON dec.id=h.period_decision_id AND dec.decision='approved' AND dec.period_id=fp.id
     WHERE h.batch_id=batch AND h.period_start>=per.starts_on AND h.period_end<=per.ends_on
      AND (h.period_status='no_impact' OR h.currency_code=r.currency_code)
      AND private.payroll_employee_unit(fp.employee_id,h.period_start)=p_org
      AND NOT EXISTS(SELECT 1 FROM generate_series(0,h.period_end-h.period_start) dy(n)
        WHERE private.payroll_employee_unit(fp.employee_id,h.period_start+dy.n) IS DISTINCT FROM p_org)
      AND NOT EXISTS(SELECT 1 FROM private.payroll_attendance_links other
        JOIN public.attendance_payroll_handoff_periods hp ON hp.id=other.handoff_period_id
        WHERE other.run_id=r.id AND other.employee_id=fp.employee_id AND other.handoff_period_id<>h.id
          AND hp.period_start<=h.period_end AND hp.period_end>=h.period_start)
     ON CONFLICT DO NOTHING;
     IF NOT FOUND AND NOT EXISTS(SELECT 1 FROM private.payroll_attendance_links al WHERE al.run_id=r.id AND al.batch_id=batch)
       THEN RAISE EXCEPTION 'payroll_attendance_unready' USING ERRCODE='23514'; END IF;
     PERFORM private.payroll_assert_attendance(r.id);
     id:=batch;
   END IF;
   UPDATE public.payroll_runs SET status='draft' WHERE payroll_runs.id=r.id AND status<>'draft';
   RETURN jsonb_build_object('id',id,'run_id',r.id,'status','draft');
 END IF;
 IF p_action='calculate_run' AND r.status IN ('draft','calculated','rejected') THEN
  PERFORM private.payroll_calculate(r,per);
  UPDATE public.payroll_runs SET status='calculated',prepared_by=p_actor,submitted_by=NULL,approved_by=NULL WHERE payroll_runs.id=r.id;
  RETURN jsonb_build_object('id',r.id,'status','calculated');
 END IF;
 IF p_action='submit_run' AND r.status='calculated' THEN
   PERFORM private.payroll_assert_attendance(r.id);
   UPDATE public.payroll_runs SET status='submitted',submitted_by=p_actor WHERE payroll_runs.id=r.id;
   RETURN jsonb_build_object('id',r.id,'status','submitted');
 END IF;
 IF p_action IN ('approve_run','reject_run','return_run','finalize_run') THEN
  IF p_actor IN (r.created_by,r.prepared_by,r.submitted_by) OR EXISTS(
     SELECT 1 FROM public.payroll_run_inputs q WHERE q.run_id=r.id AND q.voided_at IS NULL AND q.created_by=p_actor)
    THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
  IF (p_action IN ('approve_run','reject_run') AND r.status<>'submitted')
     OR (p_action='return_run' AND r.status NOT IN ('submitted','approved'))
     OR (p_action='finalize_run' AND r.status<>'approved')
     OR (p_action IN ('reject_run','return_run') AND COALESCE(reason,'')='') THEN
      RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514';
  END IF;
  IF p_action='return_run' AND r.status='approved' THEN
    IF p_actor=r.approved_by THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
    IF EXISTS(SELECT 1 FROM private.payroll_finance_runs f WHERE f.run_id=r.id) THEN
      RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514';
    END IF;
  END IF;
  IF p_action IN ('approve_run','finalize_run') THEN PERFORM private.payroll_assert_attendance(r.id); END IF;
  IF p_action='finalize_run' THEN
    IF EXISTS(SELECT 1 FROM public.payroll_run_inputs q JOIN private.payroll_input_consumption prior
       ON (prior.employee_id,prior.component_code,prior.reference)=(q.employee_id,q.component_code,q.reference)
       WHERE q.run_id=r.id AND q.voided_at IS NULL AND (prior.retired_at IS NULL OR NOT private.payroll_predecessor(r.id,prior.run_id))) THEN
      RAISE EXCEPTION 'payroll_conflict' USING ERRCODE='23505';
    END IF;
    INSERT INTO private.payroll_input_consumption(employee_id,component_code,reference,run_id,input_id)
      SELECT q.employee_id,q.component_code,q.reference,r.id,q.id FROM public.payroll_run_inputs q WHERE q.run_id=r.id AND q.voided_at IS NULL
      ORDER BY q.employee_id,q.component_code,q.reference;
    INSERT INTO private.payroll_attendance_consumption(handoff_period_id,run_id)
      SELECT l.handoff_period_id,r.id FROM private.payroll_attendance_links l WHERE l.run_id=r.id ORDER BY l.handoff_period_id;
    -- Only acknowledge a complete batch; a mixed-unit batch is not accepted until all slices have been consumed.
    FOR rec IN SELECT DISTINCT l.batch_id FROM private.payroll_attendance_links l WHERE l.run_id=r.id ORDER BY l.batch_id LOOP
      PERFORM 1 FROM public.attendance_payroll_handoff_batches b WHERE b.id=rec.batch_id FOR UPDATE;
      IF NOT EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_periods hp
         LEFT JOIN private.payroll_attendance_consumption ac ON ac.handoff_period_id=hp.id AND ac.retired_at IS NULL
         WHERE hp.batch_id=rec.batch_id AND ac.run_id IS NULL)
       AND NOT EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_acknowledgements a WHERE a.batch_id=rec.batch_id) THEN
        IF EXISTS(SELECT 1 FROM public.attendance_payroll_handoff_batches b WHERE b.id=rec.batch_id AND b.created_by=p_actor)
          THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
        INSERT INTO public.attendance_payroll_handoff_acknowledgements(batch_id,outcome,external_reference,response_payload,acknowledged_by)
        VALUES(rec.batch_id,'accepted','SU-IFMS-PAYROLL:'||rec.batch_id,jsonb_build_object('consumer','SU-IFMS-PAYROLL'),p_actor);
      END IF;
    END LOOP;
  END IF;
  next_:=CASE p_action WHEN 'approve_run' THEN 'approved' WHEN 'finalize_run' THEN 'finalized'
          WHEN 'reject_run' THEN 'rejected' ELSE 'draft' END;
  UPDATE public.payroll_runs SET status=next_,
   approved_by=CASE WHEN p_action='approve_run' THEN p_actor WHEN next_='finalized' THEN r.approved_by ELSE NULL END,
   finalized_at=CASE WHEN next_='finalized' THEN now() END
  WHERE payroll_runs.id=r.id;
  RETURN jsonb_build_object('id',r.id,'status',next_);
 END IF;
 IF p_action='prepare_payment' AND r.status='finalized' AND COALESCE(ref,'')<>'' THEN
   PERFORM private.payroll_assert_attendance(r.id);
   INSERT INTO public.payroll_payments(run_id,preparation_reference,prepared_by) VALUES(r.id,ref,p_actor);
   next_:='payment_prepared';
 ELSE
   SELECT * INTO pay FROM public.payroll_payments z WHERE z.run_id=r.id FOR UPDATE;
   CASE p_action
    WHEN 'authorize_payment' THEN
      IF r.status<>'payment_prepared' OR pay.id IS NULL OR p_actor IN (pay.prepared_by,r.created_by,r.prepared_by,r.submitted_by)
        THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
      PERFORM private.payroll_assert_attendance(r.id);
      UPDATE public.payroll_payments SET authorized_by=p_actor,authorized_at=now() WHERE payroll_payments.id=pay.id;
      next_:='payment_authorized';
    WHEN 'confirm_settlement' THEN
      IF r.status<>'payment_authorized' OR COALESCE(ref,'')='' THEN RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514'; END IF;
      IF p_actor IN (pay.prepared_by,pay.authorized_by) THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
      UPDATE public.payroll_payments SET settlement_reference=ref,settled_by=p_actor,settled_at=now() WHERE payroll_payments.id=pay.id;
      next_:='settled';
    WHEN 'reconcile_run' THEN
      IF r.status<>'settled' OR COALESCE(ref,'')='' THEN RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514'; END IF;
      IF p_actor=pay.settled_by THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
      UPDATE public.payroll_payments SET reconciliation_reference=ref,reconciled_by=p_actor WHERE payroll_payments.id=pay.id;
      next_:='reconciled';
    WHEN 'request_reversal' THEN
      IF r.status NOT IN ('settled','reconciled') OR COALESCE(reason,'')='' OR r.reversal_requested_by IS NOT NULL
        THEN RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514'; END IF;
      UPDATE public.payroll_runs SET reversal_requested_by=p_actor,reversal_reason=reason WHERE payroll_runs.id=r.id;
      RETURN jsonb_build_object('id',r.id,'status',r.status,'reversal_requested',true);
    WHEN 'reverse_run' THEN
      IF r.status NOT IN ('settled','reconciled') OR COALESCE(ref,'')='' OR r.reversal_requested_by IS NULL
        THEN RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514'; END IF;
      IF p_actor IN (r.reversal_requested_by,pay.settled_by) THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
      UPDATE public.payroll_payments SET reversal_reference=ref,reversed_by=p_actor WHERE payroll_payments.id=pay.id;
      next_:='reversed';
    WHEN 'request_cancel_payment' THEN
      IF r.status NOT IN ('finalized','payment_prepared','payment_authorized') OR COALESCE(reason,'')='' OR r.cancellation_requested_by IS NOT NULL
        THEN RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514'; END IF;
      UPDATE public.payroll_runs SET cancellation_requested_by=p_actor,cancellation_reason=reason WHERE payroll_runs.id=r.id;
      RETURN jsonb_build_object('id',r.id,'status',r.status,'cancellation_requested',true);
    WHEN 'cancel_payment' THEN
      IF r.status NOT IN ('finalized','payment_prepared','payment_authorized') OR COALESCE(ref,'')='' OR r.cancellation_requested_by IS NULL
        THEN RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514'; END IF;
      IF p_actor IN (r.cancellation_requested_by,pay.prepared_by,pay.authorized_by)
        THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
      UPDATE public.payroll_payments SET cancellation_reference=ref,cancelled_by=p_actor WHERE payroll_payments.id=pay.id;
      next_:='payment_cancelled';
    ELSE RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514';
   END CASE;
 END IF;
 IF r.cancellation_requested_by IS NOT NULL AND next_<>'payment_cancelled' THEN
   RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514';
 END IF;
 UPDATE public.payroll_runs SET status=next_,settled_at=CASE WHEN next_='settled' THEN now() ELSE r.settled_at END,
   reversed_at=CASE WHEN next_='reversed' THEN now() ELSE r.reversed_at END,
   cancelled_at=CASE WHEN next_='payment_cancelled' THEN now() ELSE r.cancelled_at END WHERE payroll_runs.id=r.id;
 IF next_ IN ('reversed','payment_cancelled') THEN
   UPDATE private.payroll_attendance_consumption SET retired_at=now() WHERE run_id=r.id AND retired_at IS NULL;
   UPDATE private.payroll_input_consumption SET retired_at=now() WHERE run_id=r.id AND retired_at IS NULL;
 END IF;
 RETURN jsonb_build_object('id',r.id,'status',next_);
END $$;
