-- Scope is institution configured: no Payroll run kind is implicitly enabled.
CREATE FUNCTION private.payroll_required_attendance_kinds(p_configuration jsonb)
RETURNS text[] LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE v_kinds jsonb:=p_configuration->'attendance_required_run_kinds'; v text[];
BEGIN
 IF p_configuration->>'attendance'='optional' AND (v_kinds IS NULL OR v_kinds='[]'::jsonb) THEN
  RETURN ARRAY[]::text[];
 END IF;
 IF p_configuration->>'attendance' IS DISTINCT FROM 'required' OR jsonb_typeof(v_kinds) IS DISTINCT FROM 'array' THEN
  RAISE EXCEPTION 'payroll_attendance_scope_required' USING ERRCODE='23514';
 END IF;
 IF jsonb_array_length(v_kinds) NOT BETWEEN 1 AND 3 THEN
  RAISE EXCEPTION 'payroll_attendance_scope_required' USING ERRCODE='23514';
 END IF;
 SELECT array_agg(DISTINCT kind ORDER BY kind) INTO v FROM jsonb_array_elements_text(v_kinds) e(kind);
 IF cardinality(v)<>jsonb_array_length(v_kinds) OR array_position(v,NULL) IS NOT NULL
  OR NOT (v <@ ARRAY['regular','supplementary','final']) THEN
  RAISE EXCEPTION 'payroll_attendance_scope_required' USING ERRCODE='23514';
 END IF;
 RETURN v;
END $$;
REVOKE ALL ON FUNCTION private.payroll_required_attendance_kinds(jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.payroll_validate_attendance_policy_scope()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF NEW.approved_by IS NOT NULL
    AND (TG_OP='INSERT' OR OLD.approved_by IS DISTINCT FROM NEW.approved_by OR OLD.configuration IS DISTINCT FROM NEW.configuration) THEN
  PERFORM private.payroll_required_attendance_kinds(NEW.configuration);
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.payroll_validate_attendance_policy_scope() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER payroll_validate_attendance_policy_scope BEFORE INSERT OR UPDATE OF configuration,approved_by ON public.payroll_policy_versions
 FOR EACH ROW EXECUTE FUNCTION private.payroll_validate_attendance_policy_scope();

CREATE TABLE private.payroll_attendance_scope_validation (
 run_id uuid PRIMARY KEY REFERENCES public.payroll_runs(id) ON DELETE RESTRICT,
 root_kind text NOT NULL CHECK(root_kind IN ('regular','supplementary','final')),
 validated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE private.payroll_attendance_scope_validation ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.payroll_attendance_scope_validation FROM PUBLIC,anon,authenticated,service_role;

-- Old in-flight calculations hold no evidence of review against an explicit lineage scope.
-- Route them back for recalculation; the independent return path preserves their audit history.
CREATE FUNCTION private.payroll_require_attendance_scope_validation()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status IN ('submitted','approved','finalized')
  AND NOT EXISTS(SELECT 1 FROM private.payroll_attendance_scope_validation WHERE run_id=NEW.id
     AND root_kind=private.payroll_root_kind(NEW.id)) THEN
  RAISE EXCEPTION 'payroll_attendance_scope_recalculate' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.payroll_require_attendance_scope_validation() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER payroll_require_attendance_scope_validation BEFORE UPDATE OF status ON public.payroll_runs
 FOR EACH ROW EXECUTE FUNCTION private.payroll_require_attendance_scope_validation();

CREATE OR REPLACE FUNCTION private.payroll_calculate(p_run public.payroll_runs,p_period public.payroll_periods)
RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
 e public.hr_employees%ROWTYPE; p public.payroll_policy_versions%ROWTYPE; c public.payroll_compensations%ROWTYPE;
 s record; i record; x jsonb; r uuid; n numeric; base numeric; base_code text; partial numeric;
 g numeric; d numeric; ec numeric; aid uuid; segments integer; done integer:=0; span integer:=p_period.ends_on-p_period.starts_on+1;
 root_kind text:=private.payroll_root_kind(p_run.id);
 recurring boolean:=root_kind='regular';
BEGIN
 DELETE FROM private.payroll_attendance_scope_validation WHERE run_id=p_run.id;
 DELETE FROM private.payroll_run_exclusions WHERE run_id=p_run.id;
 DELETE FROM private.payroll_no_impact_coverage WHERE run_id=p_run.id;
 PERFORM private.payroll_assert_attendance(p_run.id);
 IF EXISTS(SELECT 1 FROM generate_series(0,span-1) a(n)
   WHERE NOT EXISTS(SELECT 1 FROM public.payroll_policy_versions pp WHERE pp.org_unit_id=p_run.org_unit_id
      AND pp.currency_code=p_run.currency_code AND pp.approved_by IS NOT NULL
      AND pp.effective_from<=p_period.starts_on+a.n AND (pp.effective_to IS NULL OR pp.effective_to>=p_period.starts_on+a.n))) THEN
   RAISE EXCEPTION 'payroll_policy_missing' USING ERRCODE='23514';
 END IF;
 IF EXISTS(SELECT 1 FROM public.payroll_run_inputs q WHERE q.run_id=p_run.id AND q.approved_by IS NULL AND q.voided_at IS NULL) THEN
   RAISE EXCEPTION 'payroll_inputs_unapproved' USING ERRCODE='23514';
 END IF;
 DELETE FROM public.payroll_result_lines q USING public.payroll_run_results pr
 WHERE q.result_id=pr.id AND pr.run_id=p_run.id;
 DELETE FROM public.payroll_run_results WHERE run_id=p_run.id;
 FOR e IN
  SELECT he.* FROM public.hr_employees he WHERE
    (recurring AND EXISTS(SELECT 1 FROM public.hr_employee_assignments a
         JOIN private.payroll_unit_mappings m ON m.hr_unit_id=a.organisational_unit_id
         WHERE a.employee_id=he.id AND a.effective_from<=p_period.ends_on AND m.org_unit_id=p_run.org_unit_id AND m.approved_by IS NOT NULL))
    OR EXISTS(SELECT 1 FROM public.payroll_run_inputs q WHERE q.run_id=p_run.id AND q.employee_id=he.id AND q.voided_at IS NULL)
    OR EXISTS(SELECT 1 FROM private.payroll_attendance_links al WHERE al.run_id=p_run.id AND al.employee_id=he.id)
  ORDER BY he.id
 LOOP
  r:=NULL;
  segments:=0;
  aid:=private.payroll_no_impact_period(e.id,p_period.starts_on,p_period.ends_on);
  IF root_kind='final' AND (e.separation_date IS NULL OR e.separation_date>p_period.ends_on) THEN
    RAISE EXCEPTION 'payroll_ineligible' USING ERRCODE='23514';
  END IF;
  FOR s IN
   WITH days AS (SELECT p_period.starts_on+a.n AS dt FROM generate_series(0,span-1) a(n)),
   slices AS (
     SELECT dy.dt,pp.id AS policy_id,cp.id AS comp_id,cp.currency_code AS comp_currency,pp.configuration,
       (aid IS NOT NULL OR EXISTS(SELECT 1 FROM private.payroll_attendance_links al JOIN public.attendance_payroll_handoff_periods hp
              ON hp.id=al.handoff_period_id WHERE al.run_id=p_run.id AND al.employee_id=e.id
              AND dy.dt BETWEEN hp.period_start AND hp.period_end)) AS attendance_covered
     FROM days dy
     CROSS JOIN LATERAL (SELECT pv.id,pv.configuration FROM public.payroll_policy_versions pv WHERE pv.org_unit_id=p_run.org_unit_id
       AND pv.currency_code=p_run.currency_code AND pv.approved_by IS NOT NULL AND pv.effective_from<=dy.dt
       AND (pv.effective_to IS NULL OR pv.effective_to>=dy.dt) ORDER BY pv.effective_from DESC,pv.version DESC LIMIT 1) pp
     LEFT JOIN LATERAL (SELECT pc.id,pc.currency_code FROM public.payroll_compensations pc WHERE pc.org_unit_id=p_run.org_unit_id
       AND pc.employee_id=e.id AND pc.approved_by IS NOT NULL
       AND pc.effective_from<=dy.dt AND (pc.effective_to IS NULL OR pc.effective_to>=dy.dt)
       ORDER BY pc.effective_from DESC LIMIT 1) cp ON true
     WHERE private.payroll_employee_unit(e.id,dy.dt)=p_run.org_unit_id
       AND private.payroll_eligible(e,dy.dt,pp.configuration,root_kind='final')
   )
   SELECT policy_id,comp_id,comp_currency,count(*)::integer AS days, min(dt) AS start_on,max(dt) AS end_on,
          count(*) FILTER (WHERE NOT attendance_covered AND (e.separation_date IS NULL OR dt<=e.separation_date)) AS uncovered
   FROM slices GROUP BY policy_id,comp_id,comp_currency ORDER BY min(dt)
  LOOP
   IF s.comp_id IS NULL THEN
     RAISE EXCEPTION 'payroll_compensation_missing' USING ERRCODE='23514',DETAIL=e.employee_number;
   END IF;
   -- A later approved compensation can switch currency, but one employee-day is never paid twice.
   IF s.comp_currency<>p_run.currency_code THEN CONTINUE; END IF;
   SELECT * INTO STRICT p FROM public.payroll_policy_versions WHERE id=s.policy_id;
   SELECT * INTO STRICT c FROM public.payroll_compensations WHERE id=s.comp_id;
   IF root_kind=ANY(private.payroll_required_attendance_kinds(p.configuration)) AND s.uncovered>0 THEN
     RAISE EXCEPTION 'payroll_attendance_unready' USING ERRCODE='23514',DETAIL=e.employee_number;
   END IF;
   IF r IS NULL THEN
    INSERT INTO public.payroll_run_results(run_id,employee_id,employee_number,employee_name)
      VALUES(p_run.id,e.id,e.employee_number,e.full_name) RETURNING id INTO r;
    IF aid IS NOT NULL THEN
      INSERT INTO private.payroll_no_impact_coverage(run_id,employee_id,attendance_period_id) VALUES(p_run.id,e.id,aid);
    END IF;
   END IF;
   IF NOT recurring THEN CONTINUE; END IF;
   segments:=segments+1;
   IF segments>1 AND (p.configuration->>'proration'='none' OR EXISTS (
      SELECT 1 FROM public.payroll_result_lines rl JOIN public.payroll_policy_versions pv ON pv.id=rl.policy_id
      WHERE rl.result_id=r AND pv.configuration->>'proration'='none'
   )) THEN RAISE EXCEPTION 'payroll_policy_missing' USING ERRCODE='23514',DETAIL='proration_required_for_multiple_effective_versions'; END IF;
   IF p.configuration->>'proration'='none' AND EXISTS(
      SELECT 1 FROM generate_series(0,span-1) dy(n) WHERE private.payroll_employee_unit(e.id,p_period.starts_on+dy.n)<>p_run.org_unit_id
   ) THEN RAISE EXCEPTION 'payroll_policy_missing' USING ERRCODE='23514',DETAIL='proration_required_for_cross_unit_transfer'; END IF;
   partial:=CASE WHEN p.configuration->>'proration'='none' THEN span ELSE s.days END;
   base_code:=p.configuration->>'base_component_code';
   SELECT private.payroll_decimal(v->>'amount') INTO base FROM jsonb_array_elements(c.components) v WHERE v->>'code'=base_code;
   IF base IS NULL THEN RAISE EXCEPTION 'payroll_compensation_missing' USING ERRCODE='23514',DETAIL=e.employee_number; END IF;
   FOR x IN SELECT value FROM jsonb_array_elements(p.configuration->'components') WHERE value->>'method' IN ('fixed','rate_base','progressive') LOOP
    CASE x->>'method'
     WHEN 'fixed' THEN
        SELECT private.payroll_decimal(v->>'amount') INTO n FROM jsonb_array_elements(c.components) v WHERE v->>'code'=x->>'code';
        IF n IS NULL THEN RAISE EXCEPTION 'payroll_compensation_missing' USING ERRCODE='23514',DETAIL=e.employee_number; END IF;
        n:=(n*partial)/span;
     WHEN 'rate_base' THEN n:=(base*private.payroll_decimal(x->>'rate')*partial)/span;
     WHEN 'progressive' THEN n:=private.payroll_progressive((base*partial)/span,x->'brackets');
    END CASE;
    INSERT INTO public.payroll_result_lines(result_id,component_code,component_kind,amount,policy_id,compensation_id,detail)
     VALUES(r,x->>'code',x->>'kind',private.payroll_round(n,p.configuration),p.id,c.id,
       jsonb_build_object('eligible_days',s.days,'period_days',span,'effective_from',s.start_on,'effective_to',s.end_on,'method',x->>'method'));
   END LOOP;
  END LOOP;
  IF r IS NULL THEN
   IF EXISTS(SELECT 1 FROM public.payroll_run_inputs q WHERE q.run_id=p_run.id AND q.employee_id=e.id AND q.voided_at IS NULL)
       OR EXISTS(SELECT 1 FROM private.payroll_attendance_links al WHERE al.run_id=p_run.id AND al.employee_id=e.id) THEN
     RAISE EXCEPTION 'payroll_ineligible' USING ERRCODE='23514',DETAIL=e.employee_number;
   END IF;
   INSERT INTO private.payroll_run_exclusions(run_id,employee_id,code)
   VALUES(p_run.id,e.id,CASE WHEN e.appointment_date>p_period.ends_on OR (e.separation_date<p_period.starts_on AND root_kind<>'final')
        THEN 'payroll_excluded_employment_dates'
      WHEN NOT EXISTS(SELECT 1 FROM generate_series(0,span-1) x(day_offset)
        WHERE private.payroll_employee_unit(e.id,p_period.starts_on+x.day_offset)=p_run.org_unit_id)
        THEN 'payroll_excluded_org_assignment'
      ELSE 'payroll_excluded_policy_eligibility' END);
   CONTINUE;
  END IF;
  FOR i IN
   SELECT q.id,q.component_code,q.amount,q.quantity,q.effective_on,NULL::uuid AS item_id,NULL::text AS event_type,NULL::text AS source_mode,q.recovery_installment_id,q.historical_period_id
   FROM public.payroll_run_inputs q WHERE q.run_id=p_run.id AND q.employee_id=e.id AND q.voided_at IS NULL
   UNION ALL
   SELECT NULL::uuid,NULL::text,ai.proposed_amount,NULL::numeric,ai.attendance_date,ai.id,ai.event_type,ai.source_mode,NULL::uuid,NULL::uuid
   FROM private.payroll_attendance_links al JOIN public.attendance_payroll_handoff_periods hp ON hp.id=al.handoff_period_id
   JOIN public.attendance_payroll_handoff_items ai ON ai.batch_id=al.batch_id AND ai.period_id=hp.period_id
   WHERE al.run_id=p_run.id AND ai.employee_id=e.id AND ai.currency_code=p_run.currency_code
  LOOP
   SELECT * INTO STRICT p FROM public.payroll_policy_versions pp WHERE pp.org_unit_id=p_run.org_unit_id
     AND pp.currency_code=p_run.currency_code AND pp.approved_by IS NOT NULL AND pp.effective_from<=i.effective_on
     AND (pp.effective_to IS NULL OR pp.effective_to>=i.effective_on) ORDER BY pp.effective_from DESC,pp.version DESC LIMIT 1;
   IF NOT private.payroll_eligible(e,i.effective_on,p.configuration,root_kind='final')
      OR private.payroll_employee_unit(e.id,i.effective_on) IS DISTINCT FROM p_run.org_unit_id
      OR p_run.currency_code IS DISTINCT FROM (SELECT cp.currency_code FROM public.payroll_compensations cp
       WHERE cp.employee_id=e.id AND cp.org_unit_id=p_run.org_unit_id AND cp.approved_by IS NOT NULL
       AND cp.effective_from<=i.effective_on AND (cp.effective_to IS NULL OR cp.effective_to>=i.effective_on)
       ORDER BY cp.effective_from DESC LIMIT 1) THEN
     RAISE EXCEPTION 'payroll_ineligible' USING ERRCODE='23514',DETAIL=e.employee_number;
   END IF;
   SELECT v INTO x FROM jsonb_array_elements(p.configuration->'components') v
     WHERE (i.item_id IS NULL AND v->>'code'=i.component_code AND v->>'method' IN ('entered','quantity_rate','recovery'))
        OR (i.item_id IS NOT NULL AND v->>'method'='attendance' AND v->>'event_type'=i.event_type);
   IF x IS NULL OR (x->>'method' IN ('entered','recovery') AND i.amount IS NULL) OR (x->>'method'='quantity_rate' AND i.quantity IS NULL) THEN
     RAISE EXCEPTION 'payroll_policy_missing' USING ERRCODE='23514',DETAIL=COALESCE(i.component_code,i.event_type);
   END IF;
   IF (x->>'method'='recovery')<>(i.recovery_installment_id IS NOT NULL)
      OR (i.recovery_installment_id IS NOT NULL AND ((p.configuration->>'allow_recovery')::boolean IS DISTINCT FROM true
       OR x->>'kind'<>'deduction' OR private.payroll_round(i.amount,p.configuration)<>i.amount))
      THEN RAISE EXCEPTION 'payroll_policy_missing' USING ERRCODE='23514',DETAIL='recovery_rule_required'; END IF;
   n:=CASE WHEN x->>'method'='quantity_rate' THEN i.quantity*private.payroll_decimal(x->>'rate') ELSE i.amount END;
   INSERT INTO public.payroll_result_lines(result_id,component_code,component_kind,amount,policy_id,source_input_id,attendance_item_id,detail)
   VALUES(r,x->>'code',x->>'kind',CASE WHEN i.item_id IS NOT NULL THEN n ELSE private.payroll_round(n,p.configuration) END,p.id,i.id,i.item_id,
       jsonb_build_object('effective_on',i.effective_on,'source_mode',i.source_mode,'method',x->>'method','recovery_installment_id',i.recovery_installment_id,
         'historical_period_id',i.historical_period_id));
  END LOOP;
  SELECT COALESCE(sum(amount) FILTER (WHERE component_kind='earning'),0),
         COALESCE(sum(amount) FILTER (WHERE component_kind='deduction'),0),
         COALESCE(sum(amount) FILTER (WHERE component_kind='employer_contribution'),0)
  INTO g,d,ec FROM public.payroll_result_lines WHERE result_id=r;
  IF g<d THEN RAISE EXCEPTION 'payroll_negative_net' USING ERRCODE='23514',DETAIL=e.employee_number; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.payroll_result_lines WHERE result_id=r) THEN
    RAISE EXCEPTION 'payroll_no_inputs' USING ERRCODE='23514',DETAIL=e.employee_number;
  END IF;
  UPDATE public.payroll_run_results SET gross_pay=g,deductions=d,employer_contributions=ec,net_pay=g-d WHERE id=r;
  done:=done+1;
 END LOOP;
 IF done=0 THEN RAISE EXCEPTION 'payroll_no_eligible_employees' USING ERRCODE='23514'; END IF;
 INSERT INTO private.payroll_attendance_scope_validation(run_id,root_kind)
 VALUES(p_run.id,root_kind);
END $$;
