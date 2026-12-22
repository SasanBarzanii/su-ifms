-- Apply each approved rounding method at impact creation. Existing immutable records are not revised.
CREATE TRIGGER attendance_financial_impact_apply_rounding
 BEFORE INSERT ON public.attendance_financial_impacts
 FOR EACH ROW EXECUTE FUNCTION private.round_attendance_financial_impact();

-- Keep the calculation response consistent with the exact amount persisted by the trigger.
-- Apart from returning proposed_amount after the insert, this preserves the existing RPC.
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
 v_top_priority integer; v_null_priority_count integer; v_top_count integer; v_other_event_reason text;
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
 FROM public.attendance_financial_other_events e JOIN public.attendance_financial_other_event_decisions ed ON ed.other_event_id=e.id AND ed.decision='approved'
 WHERE e.calculation_run_id=p_calculation_run_id;
 v_event_types:=v_event_types||v_custom_events;
 IF cardinality(v_event_types)=0 THEN RETURN jsonb_build_array(jsonb_build_object('status','no_impact','reason','No approved financial event is associated with this Attendance calculation.')); END IF;
 SELECT count(*) INTO v_class_count FROM public.attendance_employee_financial_classifications a
 JOIN public.attendance_employee_financial_classification_decisions d ON d.assignment_id=a.id AND d.decision='approved'
 WHERE a.employee_id=v_run.employee_id AND a.effective_from<=v_run.attendance_date AND (a.effective_to IS NULL OR a.effective_to>=v_run.attendance_date);
 FOR v_event_index IN 1..cardinality(v_event_types) LOOP
  v_event:=v_event_types[v_event_index];v_method:=NULL;v_other_event_reason:=NULL;v_status:='needs_configuration';v_reason:='No approved employee financial classification or matching policy is configured.';v_amount:=NULL;v_currency:=NULL;v_policy.id:=NULL;v_class_id:=NULL;v_rule:='{}'::jsonb;v_quantity:=NULL;v_unit:=NULL;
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
      SELECT e.quantity,e.quantity_unit,e.event_reason INTO v_quantity,v_unit,v_other_event_reason FROM public.attendance_financial_other_events e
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
    v_amount,v_currency,v_status,jsonb_build_object('method',v_method,'quantity',v_quantity,'quantity_unit',v_unit,'rule',v_rule,'source_event_reason',v_other_event_reason),CASE WHEN v_other_event_reason IS NULL THEN v_reason ELSE v_reason||' '||v_other_event_reason END,auth.uid())
   RETURNING id,proposed_amount INTO v_impact_id,v_amount;
  END IF;
  v_result:=v_result||jsonb_build_array(jsonb_build_object('id',v_impact_id,'event_type',v_event,'status',v_status,'amount',v_amount,'currency_code',v_currency,'reason',v_reason));
 END LOOP;
 RETURN v_result;
END $$;
ALTER FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.attendance_calculate_financial_impacts(uuid,numeric,text,varchar) TO authenticated;
