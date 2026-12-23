-- Surface a historical eligibility exclusion and a stale Attendance evidence warning in the scoped run.
CREATE TABLE private.payroll_run_exclusions (
 run_id uuid NOT NULL REFERENCES public.payroll_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 code text NOT NULL CHECK (code IN ('payroll_excluded_employment_dates','payroll_excluded_org_assignment','payroll_excluded_policy_eligibility')),
 PRIMARY KEY (run_id,employee_id)
);
ALTER TABLE private.payroll_run_exclusions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.payroll_run_exclusions FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.payroll_guard_snapshot()
RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $$
DECLARE old_run uuid; new_run uuid;
BEGIN
 IF TG_TABLE_NAME IN ('payroll_run_results','payroll_run_exclusions') THEN
   IF TG_OP<>'INSERT' THEN old_run:=OLD.run_id; END IF;
   IF TG_OP<>'DELETE' THEN new_run:=NEW.run_id; END IF;
 ELSE
   IF TG_OP<>'INSERT' THEN SELECT r.run_id INTO old_run FROM public.payroll_run_results r WHERE r.id=OLD.result_id; END IF;
   IF TG_OP<>'DELETE' THEN SELECT r.run_id INTO new_run FROM public.payroll_run_results r WHERE r.id=NEW.result_id; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM public.payroll_runs p WHERE p.id IN (old_run,new_run) AND p.status NOT IN ('draft','calculated','rejected')) THEN
   RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514';
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; ELSE RETURN NEW; END IF;
END $$;

CREATE TRIGGER payroll_exclusions_snapshot_guard BEFORE INSERT OR UPDATE OR DELETE ON private.payroll_run_exclusions
 FOR EACH ROW EXECUTE FUNCTION private.payroll_guard_snapshot();

CREATE OR REPLACE FUNCTION private.payroll_calculate(p_run public.payroll_runs,p_period public.payroll_periods)
RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
 e public.hr_employees%ROWTYPE; p public.payroll_policy_versions%ROWTYPE; c public.payroll_compensations%ROWTYPE;
 s record; i record; x jsonb; r uuid; n numeric; base numeric; base_code text; partial numeric;
 g numeric; d numeric; ec numeric; aid uuid; segments integer; done integer:=0; span integer:=p_period.ends_on-p_period.starts_on+1;
 root_kind text:=private.payroll_root_kind(p_run.id);
 recurring boolean:=root_kind='regular';
BEGIN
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
          count(*) FILTER (WHERE NOT attendance_covered) AS uncovered
   FROM slices GROUP BY policy_id,comp_id,comp_currency ORDER BY min(dt)
  LOOP
   IF s.comp_id IS NULL THEN
     RAISE EXCEPTION 'payroll_compensation_missing' USING ERRCODE='23514',DETAIL=e.employee_number;
   END IF;
   -- A later approved compensation can switch currency, but one employee-day is never paid twice.
   IF s.comp_currency<>p_run.currency_code THEN CONTINUE; END IF;
   SELECT * INTO STRICT p FROM public.payroll_policy_versions WHERE id=s.policy_id;
   SELECT * INTO STRICT c FROM public.payroll_compensations WHERE id=s.comp_id;
   IF p.configuration->>'attendance'='required' AND recurring AND s.uncovered>0 THEN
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
END $$;

CREATE OR REPLACE FUNCTION private.payroll_read(p_org uuid,p_period uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER STABLE SET search_path='' AS $$
DECLARE actor uuid:=auth.uid(); admin boolean; allowed boolean; choices jsonb; result jsonb; per public.payroll_periods%ROWTYPE;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('payroll','view') THEN RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501'; END IF;
 admin:=public.has_permission('payroll','scope_admin');
 SELECT COALESCE(jsonb_agg(to_jsonb(visible) ORDER BY visible.name),'[]') INTO choices FROM (
   SELECT DISTINCT ON (uv.organizational_unit_id) uv.organizational_unit_id AS id,uv.unit_name AS name,uv.unit_code AS code,
     private.payroll_permitted(uv.organizational_unit_id,'view') AS can_read
   FROM public.organizational_unit_versions uv
   WHERE admin OR private.payroll_permitted(uv.organizational_unit_id,'view')
   ORDER BY uv.organizational_unit_id,uv.recorded_at DESC,uv.id
 ) visible;
 result:=jsonb_build_object('units',choices,'actor',actor);
 IF p_org IS NULL THEN
  IF p_period IS NOT NULL THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
  RETURN result;
 END IF;
 allowed:=private.payroll_permitted(p_org,'view');
 IF NOT allowed AND NOT admin THEN RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501'; END IF;
 IF admin THEN
  result:=result||jsonb_build_object(
    'scope_grants',COALESCE((SELECT jsonb_agg(to_jsonb(g) ORDER BY g.created_at DESC)
       FROM private.payroll_scope_grants g WHERE g.org_unit_id=p_org),'[]'),
    'unit_mappings',COALESCE((SELECT jsonb_agg(to_jsonb(m) ORDER BY m.created_at DESC)
       FROM private.payroll_unit_mappings m WHERE m.org_unit_id=p_org),'[]'),
    'hr_units',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',h.id,'name',h.name,'code',h.unit_code) ORDER BY h.name)
       FROM public.hr_organisational_units h),'[]')
  );
 END IF;
 IF NOT allowed THEN
  IF p_period IS NOT NULL THEN RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501'; END IF;
  RETURN result;
 END IF;
 IF p_period IS NOT NULL THEN
  SELECT * INTO per FROM public.payroll_periods pp WHERE pp.id=p_period AND pp.org_unit_id=p_org;
  IF NOT FOUND THEN RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501'; END IF;
 END IF;
 RETURN result||jsonb_build_object(
  'employees',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',e.id,'name',e.full_name,'employee_number',e.employee_number) ORDER BY e.full_name,e.id)
    FROM public.hr_employees e WHERE private.payroll_employee_unit(e.id,COALESCE(per.ends_on,CURRENT_DATE))=p_org
      OR (p_period IS NOT NULL AND private.payroll_employee_unit(e.id,per.starts_on)=p_org)),'[]'),
  'currencies',COALESCE((SELECT jsonb_agg(jsonb_build_object('code',v.currency_code,'name',v.currency_name) ORDER BY v.currency_code)
     FROM public.currencies v),'[]'),
  'policies',COALESCE((SELECT jsonb_agg(to_jsonb(v)||jsonb_build_object('status',CASE WHEN v.approved_by IS NOT NULL THEN 'approved' ELSE 'draft' END) ORDER BY v.version DESC)
     FROM public.payroll_policy_versions v WHERE v.org_unit_id=p_org),'[]'),
  'compensation',COALESCE((SELECT jsonb_agg(to_jsonb(v)||jsonb_build_object('status',CASE WHEN v.approved_by IS NOT NULL THEN 'approved' ELSE 'draft' END) ORDER BY v.effective_from DESC)
     FROM public.payroll_compensations v WHERE v.org_unit_id=p_org),'[]'),
  'scales',COALESCE((SELECT jsonb_agg(to_jsonb(v)||jsonb_build_object('status',CASE WHEN v.approved_by IS NOT NULL THEN 'approved' ELSE 'draft' END) ORDER BY v.effective_from DESC)
     FROM public.payroll_salary_scales v WHERE v.org_unit_id=p_org),'[]'),
  'recovery_plans',COALESCE((SELECT jsonb_agg(to_jsonb(rp)||jsonb_build_object('principal',rp.principal::text,
     'status',CASE WHEN rp.approved_by IS NULL THEN 'draft' ELSE 'approved' END,
     'installments',COALESCE((SELECT jsonb_agg(to_jsonb(ri)||jsonb_build_object('amount',ri.amount::text,'status',
       CASE WHEN EXISTS (SELECT 1 FROM public.payroll_run_inputs inp JOIN public.payroll_runs rr ON rr.id=inp.run_id
          WHERE inp.recovery_installment_id=ri.id AND inp.voided_at IS NULL AND rr.status IN ('settled','reconciled')) THEN 'recovered'
        WHEN EXISTS (SELECT 1 FROM public.payroll_run_inputs inp JOIN public.payroll_runs rr ON rr.id=inp.run_id
          WHERE inp.recovery_installment_id=ri.id AND inp.voided_at IS NULL AND rr.status NOT IN ('payment_cancelled','reversed')) THEN 'attached'
        ELSE 'scheduled' END)
       ORDER BY ri.due_on) FROM private.payroll_recovery_installments ri WHERE ri.plan_id=rp.id),'[]'))
       ORDER BY rp.created_at DESC) FROM private.payroll_recovery_plans rp WHERE rp.org_unit_id=p_org),'[]'),
  'periods',COALESCE((SELECT jsonb_agg(to_jsonb(v) ORDER BY v.starts_on DESC)
     FROM public.payroll_periods v WHERE v.org_unit_id=p_org),'[]'),
  'runs',COALESCE((SELECT jsonb_agg(to_jsonb(v) ORDER BY v.created_at DESC)
     FROM public.payroll_runs v WHERE v.org_unit_id=p_org AND v.period_id=p_period),'[]'),
  'inputs',COALESCE((SELECT jsonb_agg(to_jsonb(v)||jsonb_build_object('amount',v.amount::text,'quantity',v.quantity::text,
        'status',CASE WHEN v.voided_at IS NOT NULL THEN 'voided' WHEN v.approved_by IS NOT NULL THEN 'approved' ELSE 'draft' END) ORDER BY v.created_at DESC)
     FROM public.payroll_run_inputs v JOIN public.payroll_runs rr ON rr.id=v.run_id WHERE rr.org_unit_id=p_org AND rr.period_id=p_period),'[]'),
  'results',COALESCE((SELECT jsonb_agg(to_jsonb(v)||jsonb_build_object('gross_pay',v.gross_pay::text,'deductions',v.deductions::text,
       'net_pay',v.net_pay::text,'employer_contributions',v.employer_contributions::text,
       'lines',COALESCE((SELECT jsonb_agg(to_jsonb(ln)||jsonb_build_object('amount',ln.amount::text,'policy_version',pv.version) ORDER BY ln.component_code,ln.id)
        FROM public.payroll_result_lines ln JOIN public.payroll_policy_versions pv ON pv.id=ln.policy_id WHERE ln.result_id=v.id),'[]'))
       ORDER BY v.employee_name,v.id)
     FROM public.payroll_run_results v JOIN public.payroll_runs rr ON rr.id=v.run_id WHERE rr.org_unit_id=p_org AND rr.period_id=p_period),'[]'),
  'payments',COALESCE((SELECT jsonb_agg(to_jsonb(v) ORDER BY v.id)
     FROM public.payroll_payments v JOIN public.payroll_runs rr ON rr.id=v.run_id WHERE rr.org_unit_id=p_org AND rr.period_id=p_period),'[]'),
  'attendance_batches',COALESCE((SELECT jsonb_agg(z ORDER BY z->>'reference') FROM (
    SELECT DISTINCT jsonb_build_object('id',b.id,'reference',b.batch_reference,'action',b.handoff_action,
      'status',COALESCE(a.outcome,'pending')) z FROM public.attendance_payroll_handoff_batches b
    JOIN public.attendance_payroll_handoff_periods hp ON hp.batch_id=b.id
    JOIN public.attendance_financial_impact_periods fp ON fp.id=hp.period_id
    LEFT JOIN public.attendance_payroll_handoff_acknowledgements a ON a.batch_id=b.id
    WHERE hp.period_start>=per.starts_on AND hp.period_end<=per.ends_on AND private.payroll_employee_unit(fp.employee_id,hp.period_start)=p_org
  ) batches),'[]'),
  'attendance_links',COALESCE((SELECT jsonb_agg(to_jsonb(z) ORDER BY z.run_id,z.batch_id) FROM (
      SELECT DISTINCT al.run_id,al.batch_id FROM private.payroll_attendance_links al
      JOIN public.payroll_runs rr ON rr.id=al.run_id WHERE rr.org_unit_id=p_org AND rr.period_id=p_period
    ) z),'[]'),
  'attendance_no_impact',COALESCE((SELECT jsonb_agg(to_jsonb(z) ORDER BY z.employee_id)
     FROM private.payroll_no_impact_coverage z JOIN public.payroll_runs rr ON rr.id=z.run_id
     WHERE rr.org_unit_id=p_org AND rr.period_id=p_period),'[]'),
  'exceptions',COALESCE((SELECT jsonb_agg(to_jsonb(v) ORDER BY v.run_id,v.employee_id,v.code) FROM (
     SELECT x.run_id,x.employee_id,x.code FROM private.payroll_run_exclusions x JOIN public.payroll_runs r ON r.id=x.run_id
     WHERE r.org_unit_id=p_org AND r.period_id=p_period
     UNION
     SELECT a.run_id,a.employee_id,
       CASE WHEN r.status IN ('payment_authorized','settled','reconciled') THEN 'payroll_attendance_correction_required'
         ELSE 'payroll_attendance_replacement_required' END
     FROM (
      SELECT l.run_id,l.employee_id,h.period_id AS attendance_period_id FROM private.payroll_attendance_links l
       JOIN public.attendance_payroll_handoff_periods h ON h.id=l.handoff_period_id
      UNION
      SELECT c.run_id,c.employee_id,c.attendance_period_id FROM private.payroll_no_impact_coverage c
     ) a JOIN public.payroll_runs r ON r.id=a.run_id
     JOIN public.attendance_financial_impact_periods f ON f.id=a.attendance_period_id
     WHERE r.org_unit_id=p_org AND r.period_id=p_period AND r.status NOT IN ('reversed','payment_cancelled')
      AND NOT private.attendance_period_evidence_is_current(f)
   ) v),'[]'),
  'audit',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',g.id,'actor',g.actor,'action',g.action,'result',g.result,
        'reason',CASE WHEN g.action='return_run' THEN g.request->>'reason' END,
        'created_at',g.created_at) ORDER BY g.created_at DESC)
     FROM (SELECT * FROM private.payroll_command_log l WHERE l.org_unit_id=p_org
       AND (l.request->>'period_id'=p_period::text OR l.result->>'id'=p_period::text OR EXISTS (
         SELECT 1 FROM public.payroll_runs rr WHERE rr.period_id=p_period AND rr.org_unit_id=p_org
          AND (rr.id::text=l.request->>'run_id' OR rr.id::text=l.result->>'id')))
       ORDER BY l.created_at DESC LIMIT 500) g),'[]')
 );
END $$;
