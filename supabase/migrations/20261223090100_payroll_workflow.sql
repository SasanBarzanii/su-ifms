-- Controlled payroll calculation, authorization and versioned workflow.
ALTER TABLE public.payroll_runs ADD COLUMN cancelled_at timestamptz;
CREATE TABLE private.payroll_input_consumption(
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id),
 component_code text NOT NULL, reference text NOT NULL,
 run_id uuid NOT NULL REFERENCES public.payroll_runs(id), input_id uuid NOT NULL UNIQUE REFERENCES public.payroll_run_inputs(id),
 retired_at timestamptz
);
CREATE UNIQUE INDEX payroll_input_one_active ON private.payroll_input_consumption(employee_id,component_code,reference) WHERE retired_at IS NULL;
ALTER TABLE private.payroll_input_consumption ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.payroll_input_consumption FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.payroll_input_consumption FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.payroll_decimal(p_value text)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
BEGIN
 IF p_value IS NULL OR p_value !~ '^[0-9]{1,18}(\.[0-9]{1,8})?$' THEN
   RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
 END IF;
 RETURN p_value::numeric;
END $$;

CREATE FUNCTION private.payroll_round(p_amount numeric,p_configuration jsonb)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE s integer:=(p_configuration->>'rounding_scale')::integer; f numeric;
BEGIN
 f:=power(10::numeric,s);
 CASE p_configuration->>'rounding_method'
  WHEN 'half_up' THEN RETURN round(p_amount,s);
  WHEN 'truncate' THEN RETURN trunc(p_amount,s);
  WHEN 'ceiling' THEN RETURN ceil(p_amount*f)/f;
  WHEN 'floor' THEN RETURN floor(p_amount*f)/f;
  ELSE RAISE EXCEPTION 'payroll_policy_missing' USING ERRCODE='23514';
 END CASE;
END $$;

CREATE FUNCTION private.payroll_validate_config(p_configuration jsonb)
RETURNS void LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE x jsonb; b jsonb; k text; upper_bound numeric; lower_bound numeric;
BEGIN
 IF jsonb_typeof(p_configuration) IS DISTINCT FROM 'object'
 OR COALESCE(p_configuration->>'rounding_scale','') !~ '^[0-8]$'
 OR COALESCE(p_configuration->>'rounding_method','') NOT IN ('half_up','truncate','ceiling','floor')
 OR COALESCE(p_configuration->>'proration','') NOT IN ('calendar_days','none')
 OR COALESCE(p_configuration->>'attendance','') NOT IN ('required','optional')
 OR (p_configuration ? 'allow_recovery' AND jsonb_typeof(p_configuration->'allow_recovery')<>'boolean')
 OR jsonb_typeof(p_configuration->'contract_required') IS DISTINCT FROM 'boolean'
 OR jsonb_typeof(p_configuration->'components') IS DISTINCT FROM 'array'
 OR COALESCE(p_configuration->>'base_component_code','') !~ '^[A-Za-z0-9_.-]{1,80}$' THEN
   RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
 END IF;
 FOREACH k IN ARRAY ARRAY['employment_types','employment_statuses','contract_statuses'] LOOP
  IF jsonb_typeof(p_configuration->k) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
  END IF;
  IF (k<>'contract_statuses' OR (p_configuration->>'contract_required')::boolean)
    AND jsonb_array_length(p_configuration->k)=0 THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(p_configuration->k) v
    WHERE jsonb_typeof(v)<>'string' OR length(btrim(v#>>'{}')) NOT BETWEEN 1 AND 100) THEN
     RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
  END IF;
 END LOOP;
 IF jsonb_array_length(p_configuration->'components') NOT BETWEEN 1 AND 200 OR EXISTS(
   SELECT 1 FROM jsonb_array_elements(p_configuration->'components') a GROUP BY a->>'code' HAVING count(*)>1
 ) OR EXISTS(
   SELECT 1 FROM jsonb_array_elements(p_configuration->'components') a
   WHERE a->>'method'='attendance' GROUP BY a->>'event_type' HAVING count(*)>1
 ) OR NOT EXISTS(SELECT 1 FROM jsonb_array_elements(p_configuration->'components') a
   WHERE a->>'code'=p_configuration->>'base_component_code' AND a->>'kind'='earning' AND a->>'method'='fixed') THEN
     RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
 END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(p_configuration->'components') LOOP
   IF jsonb_typeof(x)<>'object' OR COALESCE(x->>'code','') !~ '^[A-Za-z0-9_.-]{1,80}$'
     OR length(btrim(COALESCE(x->>'label',''))) NOT BETWEEN 1 AND 160
     OR COALESCE(x->>'kind','') NOT IN ('earning','deduction','employer_contribution')
     OR COALESCE(x->>'method','') NOT IN ('fixed','rate_base','entered','quantity_rate','attendance','progressive','recovery') THEN
     RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
   END IF;
   IF x->>'method' IN ('rate_base','quantity_rate') THEN PERFORM private.payroll_decimal(x->>'rate'); END IF;
   IF x->>'method'='recovery' AND x->>'kind'<>'deduction' THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
   IF x->>'method'='attendance' AND length(btrim(COALESCE(x->>'event_type',''))) NOT BETWEEN 1 AND 100 THEN
     RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
   END IF;
   IF x->>'method'='progressive' THEN
    IF jsonb_typeof(x->'brackets') IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
    IF jsonb_array_length(x->'brackets') NOT BETWEEN 1 AND 100 OR NOT (x->'brackets'->-1 ? 'up_to')
       OR x->'brackets'->-1->>'up_to' IS NOT NULL THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
    lower_bound:=0;
    FOR b IN SELECT value FROM jsonb_array_elements(x->'brackets') LOOP
      IF lower_bound IS NULL OR NOT (b ? 'up_to') OR private.payroll_decimal(b->>'rate')>1 THEN
        RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
      END IF;
      upper_bound:=CASE WHEN b->>'up_to' IS NOT NULL THEN private.payroll_decimal(b->>'up_to') END;
      IF upper_bound<=lower_bound THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
      lower_bound:=upper_bound;
    END LOOP;
   END IF;
 END LOOP;
END $$;

CREATE FUNCTION private.payroll_validate_components(p_components jsonb)
RETURNS void LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE x jsonb;
BEGIN
 IF jsonb_typeof(p_components) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
 IF jsonb_array_length(p_components) NOT BETWEEN 1 AND 200 OR EXISTS(
   SELECT 1 FROM jsonb_array_elements(p_components) a GROUP BY a->>'code' HAVING count(*)>1
 ) THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
 FOR x IN SELECT value FROM jsonb_array_elements(p_components) LOOP
   IF jsonb_typeof(x)<>'object' OR COALESCE(x->>'code','') !~ '^[A-Za-z0-9_.-]{1,80}$'
     THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
   PERFORM private.payroll_decimal(x->>'amount');
 END LOOP;
END $$;

CREATE FUNCTION private.payroll_progressive(p_base numeric,p_brackets jsonb)
RETURNS numeric LANGUAGE plpgsql IMMUTABLE SET search_path='' AS $$
DECLARE b jsonb; n numeric:=0; l numeric:=0; h numeric;
BEGIN
 FOR b IN SELECT value FROM jsonb_array_elements(p_brackets) LOOP
  h:=LEAST(p_base,COALESCE((b->>'up_to')::numeric,p_base));
  n:=n+GREATEST(0,h-l)*(b->>'rate')::numeric;
  l:=h;
  EXIT WHEN h>=p_base;
 END LOOP;
 RETURN n;
END $$;

CREATE FUNCTION private.payroll_employee_unit(p_employee uuid,p_date date)
RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT m.org_unit_id
 FROM (SELECT a.organizational_unit_id
       FROM (SELECT ea.organisational_unit_id AS organizational_unit_id
             FROM public.hr_employee_assignments ea
             WHERE ea.employee_id=p_employee AND ea.effective_from<=p_date
             ORDER BY ea.effective_from DESC LIMIT 1) a
       JOIN public.hr_organisational_units hu ON hu.id=a.organizational_unit_id
        AND hu.effective_from<=p_date AND (hu.effective_to IS NULL OR hu.effective_to>=p_date)) u
 JOIN private.payroll_unit_mappings m ON m.hr_unit_id=u.organizational_unit_id AND m.approved_by IS NOT NULL
$$;

CREATE FUNCTION private.payroll_eligible(p_employee public.hr_employees,p_day date,p_config jsonb,p_include_separated boolean)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT (p_employee).appointment_date<=p_day
 AND ((p_employee).separation_date IS NULL OR (p_employee).separation_date>=p_day OR p_include_separated)
 AND ((p_employee).archived_at IS NULL OR (p_employee).archived_at::date>p_day OR p_include_separated)
 AND (p_config->'employment_types') ? ((p_employee).employment_type)
 AND (p_config->'employment_statuses') ? ((p_employee).employment_status)
 AND (NOT (p_config->>'contract_required')::boolean OR EXISTS(
   SELECT 1 FROM public.hr_employment_contracts ec WHERE ec.employee_id=(p_employee).id AND ec.start_date<=p_day
    AND (ec.end_date IS NULL OR ec.end_date>=p_day) AND (p_config->'contract_statuses') ? ec.contract_status))
$$;


CREATE FUNCTION private.payroll_predecessor(p_run uuid,p_ancestor uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 WITH RECURSIVE ancestors AS (
  SELECT r.id,r.replaces_run_id FROM public.payroll_runs r WHERE r.id=(SELECT q.replaces_run_id FROM public.payroll_runs q WHERE q.id=p_run)
  UNION
  SELECT r.id,r.replaces_run_id FROM public.payroll_runs r JOIN ancestors a ON a.replaces_run_id=r.id
 )
 SELECT EXISTS(SELECT 1 FROM ancestors WHERE id=p_ancestor)
$$;

CREATE FUNCTION private.payroll_root_kind(p_run uuid)
RETURNS text LANGUAGE sql STABLE SET search_path='' AS $$
 WITH RECURSIVE predecessors AS (
  SELECT r.id,r.replaces_run_id,r.kind FROM public.payroll_runs r WHERE r.id=p_run
  UNION
  SELECT r.id,r.replaces_run_id,r.kind FROM public.payroll_runs r JOIN predecessors p ON p.replaces_run_id=r.id
 )
 SELECT kind FROM predecessors WHERE replaces_run_id IS NULL
$$;

CREATE FUNCTION private.payroll_no_impact_period(p_employee uuid,p_start date,p_end date)
RETURNS uuid LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT fp.id FROM public.attendance_financial_impact_periods fp
 JOIN public.attendance_financial_impact_period_decisions d ON d.period_id=fp.id AND d.decision='approved'
 WHERE fp.employee_id=p_employee AND fp.period_start=p_start AND fp.period_end=p_end AND fp.period_status='no_impact'
   AND cardinality(fp.impact_ids)=0 AND fp.total_amount IS NULL AND fp.currency_code IS NULL AND d.decided_by<>fp.created_by
   AND NOT EXISTS(SELECT 1 FROM public.attendance_financial_impact_periods newer WHERE newer.employee_id=fp.employee_id
     AND newer.period_start=fp.period_start AND newer.period_end=fp.period_end AND newer.version>fp.version)
$$;

CREATE FUNCTION private.payroll_assert_attendance(p_run uuid)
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
     EXISTS(SELECT 1 FROM public.attendance_financial_impact_periods newer WHERE newer.employee_id=p.employee_id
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

CREATE FUNCTION private.payroll_calculate(p_run public.payroll_runs,p_period public.payroll_periods)
RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
 e public.hr_employees%ROWTYPE; p public.payroll_policy_versions%ROWTYPE; c public.payroll_compensations%ROWTYPE;
 s record; i record; x jsonb; r uuid; n numeric; base numeric; base_code text; partial numeric;
 g numeric; d numeric; ec numeric; aid uuid; segments integer; done integer:=0; span integer:=p_period.ends_on-p_period.starts_on+1;
 recurring boolean:=private.payroll_root_kind(p_run.id)='regular';
BEGIN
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
  IF p_run.kind='final' AND (e.separation_date IS NULL OR e.separation_date>p_period.ends_on) THEN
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
       AND private.payroll_eligible(e,dy.dt,pp.configuration,p_run.kind='final')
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
   IF NOT private.payroll_eligible(e,i.effective_on,p.configuration,p_run.kind='final')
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


CREATE FUNCTION private.payroll_move_workflow(p_org uuid,p_action text,p_payload jsonb,p_actor uuid)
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
  IF (p_action IN ('approve_run','reject_run','return_run') AND r.status<>'submitted')
     OR (p_action='finalize_run' AND r.status<>'approved')
     OR (p_action IN ('reject_run','return_run') AND COALESCE(reason,'')='') THEN
      RAISE EXCEPTION 'payroll_transition_invalid' USING ERRCODE='23514';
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
   INSERT INTO public.payroll_payments(run_id,preparation_reference,prepared_by) VALUES(r.id,ref,p_actor);
   next_:='payment_prepared';
 ELSE
   SELECT * INTO pay FROM public.payroll_payments z WHERE z.run_id=r.id FOR UPDATE;
   CASE p_action
    WHEN 'authorize_payment' THEN
      IF r.status<>'payment_prepared' OR pay.id IS NULL OR p_actor IN (pay.prepared_by,r.created_by,r.prepared_by,r.submitted_by)
        THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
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


CREATE FUNCTION private.payroll_save_configuration(p_org uuid,p_action text,j jsonb,p_actor uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
 out_id uuid; target uuid; sval text:='draft'; cur text:=j->>'currency_code'; date_from date:=(j->>'effective_from')::date;
 date_to date:=(j->>'effective_to')::date; eid uuid:=(j->>'employee_id')::uuid;
 scale public.payroll_salary_scales%ROWTYPE; p public.payroll_policy_versions%ROWTYPE; comp jsonb:=j->'components';
 grade_ text:=btrim(j->>'grade'); rank_ text:=btrim(j->>'rank'); step_ text:=btrim(j->>'step');
BEGIN
 IF p_action LIKE 'draft_%' AND (
  date_from IS NULL OR (date_to IS NOT NULL AND date_to<date_from)
  OR NOT EXISTS(SELECT 1 FROM public.currencies cv WHERE cv.currency_code=cur)
 ) THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
 CASE p_action
 WHEN 'draft_policy' THEN
   IF jsonb_typeof(j->'configuration') IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
   INSERT INTO public.payroll_policy_versions(org_unit_id,currency_code,effective_from,effective_to,version,configuration,created_by)
   SELECT p_org,cur,date_from,date_to,COALESCE(max(pv.version),0)+1,j->'configuration',p_actor FROM public.payroll_policy_versions pv
   WHERE pv.org_unit_id=p_org AND pv.currency_code=cur RETURNING id INTO out_id;
 WHEN 'approve_policy' THEN
   SELECT * INTO p FROM public.payroll_policy_versions pv WHERE pv.id=(j->>'policy_id')::uuid AND pv.org_unit_id=p_org
   AND pv.approved_by IS NULL AND pv.created_by<>p_actor FOR UPDATE;
   IF NOT FOUND THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
   PERFORM private.payroll_validate_config(p.configuration);
   UPDATE public.payroll_policy_versions SET approved_by=p_actor,approved_at=now() WHERE id=p.id RETURNING id INTO out_id;
   sval:='approved';
 WHEN 'draft_scale' THEN
   PERFORM private.payroll_validate_components(comp);
   IF COALESCE(length(grade_),0)=0 THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
   INSERT INTO public.payroll_salary_scales(org_unit_id,currency_code,effective_from,effective_to,grade,rank,step,components,created_by)
   VALUES(p_org,cur,date_from,date_to,grade_,COALESCE(rank_,''),COALESCE(step_,''),comp,p_actor) RETURNING id INTO out_id;
 WHEN 'approve_scale' THEN
   UPDATE public.payroll_salary_scales z SET approved_by=p_actor,approved_at=now()
   WHERE z.id=(j->>'scale_id')::uuid AND z.org_unit_id=p_org AND z.created_by<>p_actor AND z.approved_by IS NULL
   RETURNING z.id INTO out_id;
   sval:='approved';
 WHEN 'draft_compensation' THEN
   IF private.payroll_employee_unit(eid,date_from) IS DISTINCT FROM p_org THEN RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501'; END IF;
   IF j->>'scale_id' IS NOT NULL THEN
     SELECT * INTO scale FROM public.payroll_salary_scales z WHERE z.id=(j->>'scale_id')::uuid AND z.org_unit_id=p_org
     AND z.currency_code=cur AND z.approved_by IS NOT NULL AND z.effective_from<=date_from
     AND (z.effective_to IS NULL OR (date_to IS NOT NULL AND z.effective_to>=date_to));
     IF NOT FOUND THEN RAISE EXCEPTION 'payroll_policy_missing' USING ERRCODE='23514'; END IF;
     comp:=scale.components;grade_:=scale.grade;rank_:=scale.rank;step_:=scale.step;
   END IF;
   PERFORM private.payroll_validate_components(comp);
   IF COALESCE(length(grade_),0)=0 THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
   INSERT INTO public.payroll_compensations(org_unit_id,employee_id,currency_code,effective_from,effective_to,grade,rank,step,components,source_scale_id,created_by)
   VALUES(p_org,eid,cur,date_from,date_to,grade_,rank_,step_,comp,scale.id,p_actor) RETURNING id INTO out_id;
 WHEN 'approve_compensation' THEN
   UPDATE public.payroll_compensations z SET approved_by=p_actor,approved_at=now()
   WHERE z.id=(j->>'compensation_id')::uuid AND z.org_unit_id=p_org AND z.created_by<>p_actor AND z.approved_by IS NULL
    AND private.payroll_employee_unit(z.employee_id,z.effective_from)=p_org
   RETURNING z.id INTO out_id;
   sval:='approved';
 WHEN 'request_scope_grant' THEN
    target:=(j->>'user_id')::uuid;
    IF target=p_actor OR target IS NULL THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
    INSERT INTO private.payroll_scope_grants(org_unit_id,user_id,created_by) VALUES(p_org,target,p_actor) RETURNING id INTO out_id;
 WHEN 'approve_scope_grant' THEN
    UPDATE private.payroll_scope_grants g SET status='approved',approved_at=now(),approved_by=p_actor
      WHERE g.org_unit_id=p_org AND g.id=(j->>'grant_id')::uuid AND g.status='draft' AND g.created_by<>p_actor AND g.user_id<>p_actor
      RETURNING g.id INTO out_id;
    sval:='approved';
 WHEN 'revoke_scope_grant' THEN
    IF COALESCE(length(btrim(j->>'reason')),0) NOT BETWEEN 1 AND 1000 THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
    UPDATE private.payroll_scope_grants g SET status='revoked',revoked_at=now(),revoked_by=p_actor
      WHERE g.org_unit_id=p_org AND g.id=(j->>'grant_id')::uuid AND g.status<>'revoked' RETURNING g.id INTO out_id;
    sval:='revoked';
 WHEN 'request_unit_mapping' THEN
    INSERT INTO private.payroll_unit_mappings(org_unit_id,hr_unit_id,created_by)
    VALUES(p_org,(j->>'hr_unit_id')::uuid,p_actor) RETURNING id INTO out_id;
 WHEN 'approve_unit_mapping' THEN
    UPDATE private.payroll_unit_mappings m SET approved_at=now(),approved_by=p_actor
    WHERE m.org_unit_id=p_org AND m.id=(j->>'mapping_id')::uuid AND m.approved_by IS NULL AND m.created_by<>p_actor RETURNING m.id INTO out_id;
    sval:='approved';
 ELSE RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
 END CASE;
 IF out_id IS NULL THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
 RETURN jsonb_build_object('id',out_id,'status',sval);
END $$;

CREATE FUNCTION private.payroll_recovery(p_org uuid,p_action text,j jsonb,p_actor uuid)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
 rp private.payroll_recovery_plans%ROWTYPE; ri private.payroll_recovery_installments%ROWTYPE;
 r public.payroll_runs%ROWTYPE; pp public.payroll_periods%ROWTYPE; rule public.payroll_policy_versions%ROWTYPE;
 p_id uuid; amount_ numeric; total_ numeric:=0; owed numeric; due_ date; original date:=(j->>'originated_on')::date;
 employee uuid:=(j->>'employee_id')::uuid; cur text:=j->>'currency_code'; kind_ text:=j->>'kind';
 ref text:=btrim(j->>'origination_reference'); code text:=j->>'component_code'; item jsonb;
BEGIN
 IF p_action='draft_recovery_plan' THEN
  IF original IS NULL OR original>CURRENT_DATE OR COALESCE(length(ref),0) NOT BETWEEN 1 AND 240
     OR COALESCE(code,'') !~ '^[A-Za-z0-9_.-]{1,80}$' OR COALESCE(kind_,'') NOT IN ('loan','advance')
     OR private.payroll_employee_unit(employee,original) IS DISTINCT FROM p_org
     OR jsonb_typeof(j->'installments') IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
  END IF;
  IF jsonb_array_length(j->'installments') NOT BETWEEN 1 AND 600 THEN
    RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
  END IF;
  owed:=private.payroll_decimal(j->>'principal');
  IF owed<=0 THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
  INSERT INTO private.payroll_recovery_plans(org_unit_id,employee_id,currency_code,kind,originated_on,origination_reference,principal,component_code,created_by)
  VALUES(p_org,employee,cur,kind_,original,ref,owed,code,p_actor) RETURNING id INTO p_id;
  FOR item IN SELECT value FROM jsonb_array_elements(j->'installments') LOOP
    due_:=(item->>'due_on')::date;
    amount_:=private.payroll_decimal(item->>'amount');
    IF due_ IS NULL OR due_<original OR amount_<=0 THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
    total_:=total_+amount_;
    INSERT INTO private.payroll_recovery_installments(plan_id,due_on,amount) VALUES(p_id,due_,amount_);
  END LOOP;
  IF total_<>owed THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023',DETAIL='repayment_schedule_must_equal_principal'; END IF;
  RETURN jsonb_build_object('id',p_id,'status','draft');
 ELSIF p_action='approve_recovery_plan' THEN
   SELECT * INTO rp FROM private.payroll_recovery_plans z WHERE z.org_unit_id=p_org AND z.id=(j->>'recovery_plan_id')::uuid
     AND z.approved_by IS NULL AND z.created_by<>p_actor FOR UPDATE;
   IF NOT FOUND THEN RAISE EXCEPTION 'payroll_independent_actor_required' USING ERRCODE='23514'; END IF;
   SELECT * INTO rule FROM public.payroll_policy_versions z WHERE z.org_unit_id=p_org
    AND z.currency_code=rp.currency_code AND z.approved_by IS NOT NULL AND z.effective_from<=rp.originated_on
    AND (z.effective_to IS NULL OR z.effective_to>=rp.originated_on)
    ORDER BY z.effective_from DESC,z.version DESC LIMIT 1;
   IF rule.id IS NULL OR (rule.configuration->>'allow_recovery')::boolean IS DISTINCT FROM true OR NOT EXISTS(
      SELECT 1 FROM jsonb_array_elements(rule.configuration->'components') x
      WHERE x->>'code'=rp.component_code AND x->>'kind'='deduction' AND x->>'method'='recovery') THEN
      RAISE EXCEPTION 'payroll_policy_missing' USING ERRCODE='23514',DETAIL='recovery_rule_required';
   END IF;
   UPDATE private.payroll_recovery_plans SET approved_by=p_actor,approved_at=now() WHERE id=rp.id;
   RETURN jsonb_build_object('id',rp.id,'status','approved');
 END IF;
 SELECT * INTO ri FROM private.payroll_recovery_installments z WHERE z.id=(j->>'installment_id')::uuid;
 SELECT * INTO rp FROM private.payroll_recovery_plans z WHERE z.id=ri.plan_id AND z.org_unit_id=p_org AND z.approved_by IS NOT NULL;
 SELECT * INTO r FROM public.payroll_runs z WHERE z.id=(j->>'run_id')::uuid AND z.org_unit_id=p_org AND z.status IN ('draft','calculated','rejected')
 AND z.currency_code=rp.currency_code FOR UPDATE;
 SELECT * INTO pp FROM public.payroll_periods z WHERE z.id=r.period_id AND z.status='open';
 IF ri.id IS NULL OR rp.id IS NULL OR r.id IS NULL OR pp.id IS NULL OR ri.due_on>pp.ends_on THEN
   RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
 END IF;
 due_:=GREATEST(ri.due_on,pp.starts_on);
 IF private.payroll_employee_unit(rp.employee_id,due_) IS DISTINCT FROM p_org THEN RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM public.payroll_run_inputs inp JOIN public.payroll_runs previous ON previous.id=inp.run_id
   WHERE inp.recovery_installment_id=ri.id AND inp.voided_at IS NULL AND inp.run_id<>r.id
    AND (previous.status NOT IN ('payment_cancelled','reversed') OR NOT private.payroll_predecessor(r.id,previous.id))) THEN
    RAISE EXCEPTION 'payroll_conflict' USING ERRCODE='23505';
 END IF;
 -- The installment inherits the two independently authenticated plan actors.
 INSERT INTO public.payroll_run_inputs(run_id,employee_id,component_code,effective_on,amount,reference,created_by,approved_by,approved_at,recovery_installment_id)
 VALUES(r.id,rp.employee_id,rp.component_code,due_,ri.amount,'SU-IFMS-RECOVERY:'||ri.id,rp.created_by,rp.approved_by,rp.approved_at,ri.id)
 ON CONFLICT DO NOTHING RETURNING id INTO p_id;
 SELECT COALESCE(p_id,(SELECT z.id FROM public.payroll_run_inputs z WHERE z.run_id=r.id AND z.recovery_installment_id=ri.id AND z.voided_at IS NULL)) INTO p_id;
 IF p_id IS NULL THEN RAISE EXCEPTION 'payroll_conflict' USING ERRCODE='23505'; END IF;
 UPDATE public.payroll_runs SET status='draft' WHERE id=r.id AND status<>'draft';
 RETURN jsonb_build_object('id',p_id,'run_id',r.id,'status','draft');
END $$;

CREATE FUNCTION private.payroll_execute(p_org uuid,p_action text,p_payload jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid(); token uuid; auth_action text; reg private.payroll_command_log%ROWTYPE;
 out_json jsonb; config_action boolean; audit_row uuid;
BEGIN
 IF actor IS NULL OR p_org IS NULL OR NOT public.has_permission('payroll','view') THEN
  RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501';
 END IF;
 IF jsonb_typeof(p_payload) IS DISTINCT FROM 'object' OR octet_length(p_payload::text)>1048576
  OR COALESCE(p_action,'') !~ '^[a-z_]{1,40}$' THEN
  RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
 END IF;
 token:=(p_payload->>'request_id')::uuid;
 IF token IS NULL THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
 auth_action:=CASE
   WHEN p_action IN ('request_scope_grant','approve_scope_grant','revoke_scope_grant','request_unit_mapping','approve_unit_mapping') THEN 'scope_admin'
   WHEN p_action IN ('draft_policy','draft_compensation','draft_scale','draft_recovery_plan') THEN 'configure'
   WHEN p_action IN ('approve_policy','approve_compensation','approve_scale','approve_input','void_input','approve_run','reject_run','return_run','finalize_run','close_period','reopen_period','reverse_run','cancel_payment','approve_recovery_plan') THEN 'approve'
   WHEN p_action IN ('open_period','create_run','add_input','attach_attendance','detach_attendance','calculate_run','submit_run','attach_recovery_installment') THEN 'prepare'
   WHEN p_action IN ('prepare_payment','authorize_payment','confirm_settlement','reconcile_run','request_reversal','request_cancel_payment') THEN 'settle'
   END;
 config_action:=p_action IN ('request_scope_grant','approve_scope_grant','revoke_scope_grant','request_unit_mapping','approve_unit_mapping',
      'draft_policy','draft_compensation','draft_scale','approve_policy','approve_compensation','approve_scale');
 IF auth_action IS NULL THEN RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023'; END IF;
 IF (auth_action='scope_admin' AND NOT public.has_permission('payroll','scope_admin'))
    OR (auth_action<>'scope_admin' AND NOT private.payroll_permitted(p_org,auth_action))
    OR NOT EXISTS(SELECT 1 FROM public.organizational_units ou WHERE ou.id=p_org) THEN
  RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501';
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('payroll-org:'||p_org::text,0));
 -- Recheck after taking the same unit lock used to revoke scopes.
 IF auth_action<>'scope_admin' AND NOT private.payroll_permitted(p_org,auth_action)
   THEN RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501'; END IF;
 SELECT * INTO reg FROM private.payroll_command_log l WHERE l.org_unit_id=p_org AND l.request_id=token;
 IF FOUND THEN
  IF reg.actor=actor AND reg.action=p_action AND reg.request=p_payload THEN RETURN reg.result; END IF;
  RAISE EXCEPTION 'payroll_conflict' USING ERRCODE='23505';
 END IF;
 IF p_action IN ('draft_recovery_plan','approve_recovery_plan','attach_recovery_installment')
  THEN out_json:=private.payroll_recovery(p_org,p_action,p_payload,actor);
 ELSIF config_action THEN out_json:=private.payroll_save_configuration(p_org,p_action,p_payload,actor);
 ELSE out_json:=private.payroll_move_workflow(p_org,p_action,p_payload,actor); END IF;
 INSERT INTO private.payroll_command_log(org_unit_id,request_id,actor,action,request,result)
 VALUES(p_org,token,actor,p_action,p_payload,out_json) RETURNING id INTO audit_row;
 -- Global audit records carry no salary, policy values, employee data or external payment references.
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,p_action,'payroll','payroll_command_log',audit_row,'Payroll operation recorded',
   jsonb_build_object('organizational_unit_id',p_org,'status',out_json->>'status'));
 RETURN out_json;
END $$;

CREATE FUNCTION private.payroll_read(p_org uuid,p_period uuid)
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
  'audit',COALESCE((SELECT jsonb_agg(jsonb_build_object('id',g.id,'actor',g.actor,'action',g.action,'result',g.result,
        'created_at',g.created_at) ORDER BY g.created_at DESC)
     FROM (SELECT * FROM private.payroll_command_log l WHERE l.org_unit_id=p_org
       AND (l.request->>'period_id'=p_period::text OR l.result->>'id'=p_period::text OR EXISTS (
         SELECT 1 FROM public.payroll_runs rr WHERE rr.period_id=p_period AND rr.org_unit_id=p_org
          AND (rr.id::text=l.request->>'run_id' OR rr.id::text=l.result->>'id')))
       ORDER BY l.created_at DESC LIMIT 500) g),'[]')
 );
END $$;

CREATE FUNCTION public.payroll_workspace(p_org_unit_id uuid,p_period_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT private.payroll_read(p_org_unit_id,p_period_id)
$$;
CREATE FUNCTION public.payroll_workflow(p_org_unit_id uuid,p_action text,p_payload jsonb)
RETURNS jsonb LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$
 SELECT private.payroll_execute(p_org_unit_id,p_action,p_payload)
$$;
REVOKE ALL ON FUNCTION private.payroll_decimal(text),private.payroll_round(numeric,jsonb),
 private.payroll_validate_config(jsonb),private.payroll_validate_components(jsonb),private.payroll_progressive(numeric,jsonb),
 private.payroll_employee_unit(uuid,date),private.payroll_eligible(public.hr_employees,date,jsonb,boolean),
 private.payroll_predecessor(uuid,uuid),private.payroll_root_kind(uuid),private.payroll_no_impact_period(uuid,date,date),private.payroll_assert_attendance(uuid),private.payroll_calculate(public.payroll_runs,public.payroll_periods),
 private.payroll_move_workflow(uuid,text,jsonb,uuid),private.payroll_save_configuration(uuid,text,jsonb,uuid),
 private.payroll_recovery(uuid,text,jsonb,uuid),private.payroll_execute(uuid,text,jsonb),private.payroll_read(uuid,uuid)
FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.payroll_workspace(uuid,uuid),public.payroll_workflow(uuid,text,jsonb)
FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.payroll_workspace(uuid,uuid),public.payroll_workflow(uuid,text,jsonb) TO authenticated;


-- A frozen salary snapshot is never silently changed, even through an internal writer.
CREATE FUNCTION private.payroll_guard_snapshot()
RETURNS trigger LANGUAGE plpgsql SET search_path='' AS $$
DECLARE old_run uuid; new_run uuid;
BEGIN
 IF TG_TABLE_NAME='payroll_run_results' THEN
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
REVOKE ALL ON FUNCTION private.payroll_guard_snapshot() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER payroll_result_snapshot_guard BEFORE INSERT OR UPDATE OR DELETE ON public.payroll_run_results
 FOR EACH ROW EXECUTE FUNCTION private.payroll_guard_snapshot();
CREATE TRIGGER payroll_line_snapshot_guard BEFORE INSERT OR UPDATE OR DELETE ON public.payroll_result_lines
 FOR EACH ROW EXECUTE FUNCTION private.payroll_guard_snapshot();
