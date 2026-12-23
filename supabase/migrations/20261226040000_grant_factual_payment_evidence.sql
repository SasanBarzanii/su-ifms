-- Actual grant payment evidence is not a forecast. Preserve legacy facts and original
-- timestamps; a prematurely recorded date requires explicit, independent evidence review.
-- Use UTC for the recording day, the same boundary as browser ISO (YYYY-MM-DD) dates.
-- The generated marker never disappears simply because the calendar catches up.
ALTER TABLE public.student_grant_disbursements
 ADD COLUMN recorded_before_payment_date boolean GENERATED ALWAYS AS (
   payment_date>(recorded_at AT TIME ZONE 'UTC')::date
 ) STORED,
 ADD COLUMN evidence_reviewed_by uuid REFERENCES auth.users(id),
 ADD COLUMN evidence_reviewed_at timestamptz,
 ADD COLUMN evidence_review_reference text,
 ADD CONSTRAINT student_grant_payment_evidence_review_integrity CHECK (
   (evidence_reviewed_by IS NULL AND evidence_reviewed_at IS NULL AND evidence_review_reference IS NULL)
   OR (recorded_before_payment_date AND evidence_reviewed_by IS NOT NULL
    AND evidence_reviewed_by<>recorded_by AND evidence_reviewed_at IS NOT NULL
    AND evidence_review_reference IS NOT NULL
    AND length(btrim(evidence_review_reference)) BETWEEN 1 AND 1000
    AND payment_date<=(evidence_reviewed_at AT TIME ZONE 'UTC')::date)
 );
CREATE INDEX student_grant_unreviewed_date_evidence_idx
 ON public.student_grant_disbursements(award_id,payment_date)
 WHERE recorded_before_payment_date AND evidence_reviewed_at IS NULL;

INSERT INTO public.permissions(module,action,description) VALUES
 ('student_grants','approve_payment_evidence','Independently verify historical prematurely recorded grant payment evidence')
ON CONFLICT(module,action) DO NOTHING;

CREATE FUNCTION private.student_grant_payment_evidence_ready(p_id uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT COALESCE((SELECT isfinite(d.payment_date)
  AND d.payment_date<=(now() AT TIME ZONE 'UTC')::date
  AND (NOT d.recorded_before_payment_date OR d.evidence_reviewed_at IS NOT NULL)
  FROM public.student_grant_disbursements d WHERE d.id=p_id),false)
$$;
ALTER FUNCTION private.student_grant_payment_evidence_ready(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.student_grant_payment_evidence_ready(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION public.approve_student_grant_payment_evidence(p_payment_id uuid,p_evidence text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_actor uuid:=auth.uid(); v_payment public.student_grant_disbursements%ROWTYPE;
BEGIN
 IF v_actor IS NULL OR NOT public.has_permission('student_grants','view')
   OR NOT public.has_permission('student_finance','view')
   OR NOT public.has_permission('student_grants','approve_payment_evidence') THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='GRANT_PAYMENT_EVIDENCE_REVIEW_FORBIDDEN';
 END IF;
 IF p_payment_id IS NULL OR p_evidence IS NULL OR length(btrim(p_evidence)) NOT BETWEEN 1 AND 1000 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='GRANT_PAYMENT_EVIDENCE_REVIEW_INVALID';
 END IF;
 SELECT * INTO v_payment FROM public.student_grant_disbursements WHERE id=p_payment_id;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='GRANT_PAYMENT_EVIDENCE_REVIEW_NOT_FOUND'; END IF;
 -- Use the same write lock as payment and recovery workflows.
 INSERT INTO private.student_grant_award_payment_locks(award_id)
 VALUES(v_payment.award_id) ON CONFLICT(award_id) DO UPDATE SET touched_at=clock_timestamp();
 SELECT * INTO v_payment FROM public.student_grant_disbursements WHERE id=p_payment_id FOR UPDATE;
 IF v_payment.recorded_by=v_actor THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='GRANT_PAYMENT_EVIDENCE_REVIEW_FORBIDDEN';
 END IF;
 IF v_payment.evidence_reviewed_by=v_actor AND v_payment.evidence_review_reference=btrim(p_evidence) THEN
  RETURN p_payment_id;
 END IF;
 IF NOT v_payment.recorded_before_payment_date OR v_payment.evidence_reviewed_at IS NOT NULL THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='GRANT_PAYMENT_EVIDENCE_REVIEW_UNAVAILABLE';
 END IF;
 IF NOT isfinite(v_payment.payment_date) OR v_payment.payment_date>(now() AT TIME ZONE 'UTC')::date THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='GRANT_PAYMENT_FUTURE_DATE';
 END IF;
 -- This verifies actual payment-date evidence. It does not edit old rows' amounts,
 -- classify funding, reverse a ledger entry or reinstate entitlement.
 UPDATE public.student_grant_disbursements SET evidence_reviewed_by=v_actor,
   evidence_reviewed_at=now(),evidence_review_reference=btrim(p_evidence) WHERE id=p_payment_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(v_actor,'GRANT_PAYMENT_EVIDENCE_APPROVED','student_grants','student_grant_disbursements',p_payment_id,
   'Independently verified historical grant payment evidence recorded before its payment date.',
   jsonb_build_object('payment_date',v_payment.payment_date,'evidence_reference',btrim(p_evidence)));
 RETURN p_payment_id;
END $$;
ALTER FUNCTION public.approve_student_grant_payment_evidence(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.approve_student_grant_payment_evidence(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.approve_student_grant_payment_evidence(uuid,text) TO authenticated;

-- Preserve a non-journal source register for held university-funded records, so
-- reconciliations show an evidence-review status rather than inviting another posting or hiding
-- an already generated/posted journal. Do not use this view for journal generation.
CREATE OR REPLACE VIEW private.grant_journal_events AS
SELECT 'grant_disbursement'::text AS kind,d.id AS event_id,d.payment_date AS event_date,
 d.currency,d.amount::numeric,d.payment_channel AS dimension,d.payment_reference::text AS reference,NULL::uuid AS receipt_id
FROM public.student_grant_disbursements d
WHERE private.student_grant_payment_funding(d.id)='university_funds'
 AND private.student_grant_payment_evidence_ready(d.id);
CREATE VIEW private.grant_evidence_review_events AS
SELECT 'grant_disbursement'::text AS kind,d.id AS event_id,d.payment_date AS event_date,
 d.currency,d.amount::numeric,d.payment_channel AS dimension,d.payment_reference::text AS reference,NULL::uuid AS receipt_id
FROM public.student_grant_disbursements d
WHERE private.student_grant_payment_funding(d.id)='university_funds'
 AND NOT private.student_grant_payment_evidence_ready(d.id);
REVOKE ALL ON private.grant_evidence_review_events FROM PUBLIC,anon,authenticated,service_role;

DO $grant_report_and_reconcile$
DECLARE original text; changed text;
BEGIN
 SELECT pg_get_functiondef('private.operational_report_rows_pre_payroll_history(integer,date,date,integer,uuid)'::regprocedure) INTO original;
 changed:=replace(original,
  'AND private.student_grant_payment_funding(d.id)=''university_funds'';',
  'AND private.student_grant_payment_funding(d.id)=''university_funds'' AND private.student_grant_payment_evidence_ready(d.id);');
 IF changed=original THEN RAISE EXCEPTION 'Expected Report 18 predicate was not found'; END IF;
 EXECUTE changed;
 SELECT pg_get_functiondef('private.reconcile_source_journals(text,date,date,integer)'::regprocedure) INTO original;
 changed:=replace(original,
  'FROM private.financial_journal_events e',
  'FROM (SELECT * FROM private.financial_journal_events UNION ALL SELECT * FROM private.tuition_held_journal_events UNION ALL SELECT * FROM private.grant_evidence_review_events) e');
 IF changed=original THEN RAISE EXCEPTION 'Expected source reconciliation view was not found'; END IF;
 original:=changed;
 changed:=replace(original,
  '''status'', CASE WHEN ',
  '''status'', CASE WHEN (EXISTS(SELECT 1 FROM private.tuition_held_journal_events h WHERE h.kind=e.kind AND h.event_id=e.event_id) OR EXISTS(SELECT 1 FROM private.grant_evidence_review_events h WHERE h.kind=e.kind AND h.event_id=e.event_id)) THEN ''evidence_review'' WHEN ');
 IF changed=original THEN RAISE EXCEPTION 'Expected reconciliation status case was not found'; END IF;
 EXECUTE changed;
 SELECT pg_get_functiondef('private.generate_source_journal(text,uuid,date)'::regprocedure) INTO original;
 changed:=replace(original,
  'PERFORM pg_advisory_xact_lock(hashtextextended(p_kind || '':'' || p_event_id::text, 0));',
  'IF EXISTS(SELECT 1 FROM private.tuition_held_journal_events h WHERE h.kind=p_kind AND h.event_id=p_event_id)
    OR EXISTS(SELECT 1 FROM private.grant_evidence_review_events h WHERE h.kind=p_kind AND h.event_id=p_event_id) THEN
    RAISE EXCEPTION USING ERRCODE=''23514'',MESSAGE=''source_evidence_review_required'';
   END IF;
   PERFORM pg_advisory_xact_lock(hashtextextended(p_kind || '':'' || p_event_id::text, 0));');
 IF changed=original THEN RAISE EXCEPTION 'Expected source generation lock was not found'; END IF;
 EXECUTE changed;
END;
$grant_report_and_reconcile$;

-- Historical draft/queued journals cannot be posted for held evidence. Already
-- posted journal history remains immutable and is reported for reconciliation.
CREATE FUNCTION private.guard_unverified_grant_journal_post()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF NEW.status='posted' AND OLD.status IS DISTINCT FROM NEW.status AND EXISTS(
   SELECT 1 FROM private.financial_journal_links l
   WHERE l.journal_id=NEW.id AND (
    (l.kind='grant_disbursement' AND NOT private.student_grant_payment_evidence_ready(l.event_id))
    OR (l.kind='grant_recovery' AND EXISTS(
      SELECT 1 FROM private.student_grant_recoveries r WHERE r.id=l.event_id
       AND NOT private.student_grant_payment_evidence_ready(r.disbursement_id)))
   )
 ) THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.guard_unverified_grant_journal_post() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.guard_unverified_grant_journal_post() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER guard_unverified_grant_journal_post
 BEFORE UPDATE OF status ON public.journal_entries
 FOR EACH ROW EXECUTE FUNCTION private.guard_unverified_grant_journal_post();

-- A held payment is not proof of a cash disbursement. Existing independent
-- evidence-only third-party correction is still available; do not invent a
-- reversal or receipt to make the anomaly disappear.
DO $hold_cash_recovery$
DECLARE original text; changed text;
BEGIN
 SELECT pg_get_functiondef('public.transition_student_grant_correction(text,uuid,numeric,text,text,date,text)'::regprocedure) INTO original;
 changed:=replace(original,
  'IF p_action=''request'' THEN
  IF p_amount IS NULL',
  'IF p_action=''request'' THEN
  IF p_mode=''cash_recovery'' AND NOT private.student_grant_payment_evidence_ready(d.id) THEN
   RAISE EXCEPTION USING ERRCODE=''23514'',MESSAGE=''GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED'';
  END IF;
  IF p_amount IS NULL');
 IF changed=original THEN RAISE EXCEPTION 'Expected grant cash recovery request validation was not found'; END IF;
 original:=changed;
 changed:=replace(original,
  'IF c.status=''confirmed'' AND c.confirmed_by=actor',
  'IF c.mode=''cash_recovery'' AND NOT private.student_grant_payment_evidence_ready(d.id) THEN
    RAISE EXCEPTION USING ERRCODE=''23514'',MESSAGE=''GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED'';
   END IF;
   IF c.status=''confirmed'' AND c.confirmed_by=actor');
 IF changed=original THEN RAISE EXCEPTION 'Expected grant cash recovery confirmation was not found'; END IF;
 EXECUTE changed;
 SELECT pg_get_functiondef('public.generate_student_grant_recovery_journal(uuid,date)'::regprocedure) INTO original;
 changed:=replace(original,
  'IF private.student_grant_payment_funding(d.id) IS DISTINCT FROM ''university_funds'' THEN',
  'IF NOT private.student_grant_payment_evidence_ready(d.id) THEN
   RAISE EXCEPTION USING ERRCODE=''23514'',MESSAGE=''GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED'';
  END IF;
  IF private.student_grant_payment_funding(d.id) IS DISTINCT FROM ''university_funds'' THEN');
 IF changed=original THEN RAISE EXCEPTION 'Expected grant cash recovery journal guard was not found'; END IF;
 EXECUTE changed;
END;
$hold_cash_recovery$;

-- Validate default amounts at the callable database boundary before numeric(18,2)
-- can round overprecision or store the special NaN numeric value.
CREATE OR REPLACE FUNCTION public.create_student_grant_program(
 p_code text,p_name text,p_name_ku text,p_name_ar text,p_grant_type text,p_funding_source text,
 p_funding_organization text,p_administration_mode text,p_academic_year text,p_payment_frequency text,
 p_default_amount numeric,p_currency text,p_effective_from date,p_effective_to date,p_source_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','manage_programs') THEN
  RAISE EXCEPTION 'Grant programme management permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_code IS NULL OR length(btrim(p_code)) NOT BETWEEN 1 AND 40
  OR p_name IS NULL OR length(btrim(p_name)) NOT BETWEEN 1 AND 200
  OR (p_name_ku IS NOT NULL AND length(p_name_ku)>200) OR (p_name_ar IS NOT NULL AND length(p_name_ar)>200)
  OR p_funding_organization IS NULL OR length(btrim(p_funding_organization)) NOT BETWEEN 1 AND 200
  OR (p_academic_year IS NOT NULL AND (p_academic_year !~ '^[0-9]{4}-[0-9]{4}$' OR substring(p_academic_year,6,4)::int<>substring(p_academic_year,1,4)::int+1))
  OR (p_default_amount IS NOT NULL AND (
    p_default_amount::text IN ('NaN','Infinity','-Infinity')
    OR p_default_amount<=0 OR p_default_amount>=10000000000000000 OR scale(p_default_amount)>2))
  OR p_currency IS NULL OR p_currency !~ '^[A-Z]{3}$'
  OR p_effective_from IS NULL OR NOT isfinite(p_effective_from)
  OR (p_effective_to IS NOT NULL AND (p_effective_to<p_effective_from OR NOT isfinite(p_effective_to)))
  OR p_source_reference IS NULL OR length(btrim(p_source_reference)) NOT BETWEEN 1 AND 1000
 THEN RAISE EXCEPTION 'Invalid grant programme details.' USING ERRCODE='22023'; END IF;
 IF NOT private.student_grant_policy_option_allowed('grant_types',p_grant_type,p_effective_from)
  OR NOT private.student_grant_policy_option_allowed('funding_sources',p_funding_source,p_effective_from)
  OR NOT private.student_grant_policy_option_allowed('administration_modes',p_administration_mode,p_effective_from)
  OR NOT private.student_grant_policy_option_allowed('payment_frequencies',p_payment_frequency,p_effective_from)
  OR private.student_grant_frequency_requires_period(p_payment_frequency,p_effective_from) IS NULL
  OR NOT private.student_grant_policy_option_allowed('currencies',p_currency,p_effective_from) THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 INSERT INTO public.student_grant_programs(program_code,name,name_ku,name_ar,grant_type,funding_source,funding_organization,
  administration_mode,academic_year,payment_frequency,default_amount,currency,effective_from,effective_to,source_reference,created_by)
 VALUES(btrim(p_code),btrim(p_name),NULLIF(btrim(p_name_ku),''),NULLIF(btrim(p_name_ar),''),p_grant_type,p_funding_source,
  btrim(p_funding_organization),p_administration_mode,NULLIF(p_academic_year,''),p_payment_frequency,p_default_amount,
  p_currency,p_effective_from,p_effective_to,btrim(p_source_reference),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;


-- Reuse an identical business payment reference even if the award is fully used.
CREATE OR REPLACE FUNCTION public.record_student_grant_disbursement(
 p_award_id uuid,p_period_start date,p_period_end date,p_amount numeric,p_currency text,p_payment_date date,
 p_payer_type text,p_payment_channel text,p_payment_reference text,p_source_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid; v_award public.student_grant_awards%ROWTYPE; v_program public.student_grant_programs%ROWTYPE;
 v_paid numeric; v_requires_period boolean; v_payer_allowed boolean;
 v_existing public.student_grant_disbursements%ROWTYPE;
 v_policy_id uuid; v_policy jsonb; v_funding text; v_calendar jsonb; v_period_id uuid; v_frequency_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','record_disbursements') THEN
  RAISE EXCEPTION 'Grant disbursement recording permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_award_id IS NULL OR p_amount IS NULL OR p_amount::text IN ('NaN','Infinity','-Infinity')
  OR p_amount<=0 OR p_amount>=10000000000000000 OR scale(p_amount)>2
  OR p_currency IS NULL OR p_currency !~ '^[A-Z]{3}$' OR p_payment_date IS NULL OR NOT isfinite(p_payment_date)
  OR p_payment_reference IS NULL OR length(btrim(p_payment_reference)) NOT BETWEEN 1 AND 120
  OR p_source_reference IS NULL OR length(btrim(p_source_reference)) NOT BETWEEN 1 AND 1000
  OR ((p_period_start IS NULL)<>(p_period_end IS NULL)) OR (p_period_end IS NOT NULL AND p_period_end<p_period_start)
 THEN RAISE EXCEPTION 'Invalid grant payment record.' USING ERRCODE='22023'; END IF;
 -- Actual payment evidence is never a schedule or forecast. UTC matches browser ISO dates.
 IF p_payment_date>(now() AT TIME ZONE 'UTC')::date THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='GRANT_PAYMENT_FUTURE_DATE';
 END IF;
 SELECT a.* INTO v_award FROM public.student_grant_awards a WHERE a.id=p_award_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Approved student grant award not found.' USING ERRCODE='P0002'; END IF;
 -- Serialize replays and all new payments of the same award across isolation levels.
 INSERT INTO private.student_grant_award_payment_locks(award_id)
 VALUES(p_award_id) ON CONFLICT (award_id) DO UPDATE SET touched_at=clock_timestamp();
 SELECT * INTO v_existing FROM public.student_grant_disbursements d
 WHERE d.award_id=p_award_id AND lower(btrim(d.payment_reference))=lower(btrim(p_payment_reference));
 IF FOUND THEN
  IF ROW(v_existing.period_start,v_existing.period_end,v_existing.amount,v_existing.currency,
      v_existing.payment_date,v_existing.payer_type,v_existing.payment_channel,v_existing.source_reference)
     IS DISTINCT FROM ROW(p_period_start,p_period_end,p_amount,p_currency,
      p_payment_date,p_payer_type,p_payment_channel,btrim(p_source_reference)) THEN
   RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='GRANT_PAYMENT_REFERENCE_CONFLICT';
  END IF;
  IF NOT private.student_grant_payment_evidence_ready(v_existing.id) THEN
   RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED';
  END IF;
  RETURN v_existing.id;
 END IF;
 IF v_award.status<>'approved' THEN
  RAISE EXCEPTION 'Approved student grant award not found.' USING ERRCODE='P0002';
 END IF;
 IF EXISTS(SELECT 1 FROM public.student_grant_disbursements d WHERE d.award_id=p_award_id
     AND NOT private.student_grant_payment_evidence_ready(d.id)) THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='GRANT_PAYMENT_EVIDENCE_REVIEW_REQUIRED';
 END IF;
 IF EXISTS(SELECT 1 FROM public.student_grant_awards w WHERE w.id<>v_award.id AND w.program_id=v_award.program_id
    AND w.student_id=v_award.student_id AND w.status IN ('approved','suspended','completed')
    AND daterange(w.start_date,w.end_date,'[]') && daterange(v_award.start_date,v_award.end_date,'[]')) THEN
   RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='GRANT_AWARD_LEGACY_DUPLICATES_REQUIRE_REVIEW';
 END IF;
 SELECT * INTO v_program FROM public.student_grant_programs WHERE id=v_award.program_id;
 SELECT s.id,s.value_text::jsonb INTO v_policy_id,v_policy
 FROM private.effective_institutional_policy('student_grants.options',p_payment_date) s
 WHERE s.value_type='json';
 IF v_policy_id IS NULL OR jsonb_typeof(v_policy->'payment_frequencies') IS DISTINCT FROM 'array' THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 SELECT count(*) INTO v_frequency_count FROM jsonb_array_elements(v_policy->'payment_frequencies') f
 WHERE f->>'value'=v_program.payment_frequency;
 IF v_frequency_count<>1 THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 IF NOT private.student_grant_policy_option_allowed('currencies',p_currency,p_payment_date)
  OR NOT private.student_grant_policy_option_allowed('payer_types',p_payer_type,p_payment_date)
  OR NOT private.student_grant_policy_option_allowed('payment_channels',p_payment_channel,p_payment_date) THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 v_funding:=private.student_grant_payer_funding(v_policy,p_payer_type);
 IF v_funding IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='P0001',MESSAGE='GRANT_PAYER_FUNDING_REQUIRED';
 END IF;
 v_requires_period:=private.student_grant_frequency_requires_period(v_program.payment_frequency,p_payment_date);
 v_payer_allowed:=private.student_grant_payer_allowed(v_program.administration_mode,v_program.funding_source,p_payer_type,p_payment_date);
 IF v_requires_period IS NULL OR v_payer_allowed IS NULL THEN
  RAISE EXCEPTION 'GRANT_POLICY_NOT_CONFIGURED_OR_OPTION_NOT_ALLOWED' USING ERRCODE='P0001';
 END IF;
 IF v_requires_period AND p_period_start IS NULL THEN RAISE EXCEPTION 'A covered period is required for this grant programme.' USING ERRCODE='22023'; END IF;
 IF NOT v_requires_period AND p_period_start IS NOT NULL THEN RAISE EXCEPTION 'A covered period is not used for this grant programme.' USING ERRCODE='22023'; END IF;
 IF NOT v_payer_allowed THEN RAISE EXCEPTION 'Payer type is not allowed by the configured grant policy.' USING ERRCODE='22023'; END IF;
 IF p_currency<>v_award.currency OR p_payment_date<v_award.start_date OR (v_award.end_date IS NOT NULL AND p_payment_date>v_award.end_date)
  OR (p_period_start IS NOT NULL AND (p_period_start<v_award.start_date OR p_period_end>p_payment_date OR p_period_start>p_payment_date OR (v_award.end_date IS NOT NULL AND p_period_end>v_award.end_date))) THEN
  RAISE EXCEPTION 'Payment currency or date does not match the award.' USING ERRCODE='22023';
 END IF;
 IF v_requires_period THEN
  v_calendar:=private.student_grant_entitlement_calendar(v_policy,v_program.payment_frequency);
  IF v_calendar IS NULL THEN RAISE EXCEPTION 'GRANT_ENTITLEMENT_CALENDAR_REQUIRED' USING ERRCODE='P0001'; END IF;
  IF NOT EXISTS (
   SELECT FROM jsonb_array_elements(v_calendar) p
   WHERE (p->>'start_date')::date=p_period_start AND (p->>'end_date')::date=p_period_end
  ) THEN RAISE EXCEPTION 'GRANT_ENTITLEMENT_PERIOD_NOT_APPROVED' USING ERRCODE='22023'; END IF;

  -- Reject altered boundaries on policy replacement and any unresolved legacy overlap.
  -- Exact matches to historic payments are counted without changing their stored evidence.
  IF EXISTS (SELECT 1 FROM private.student_grant_entitlement_periods x
    WHERE x.award_id=p_award_id AND x.start_date<=p_period_end AND x.end_date>=p_period_start
      AND (x.start_date,x.end_date)<>(p_period_start,p_period_end))
   OR EXISTS (SELECT 1 FROM public.student_grant_disbursements d
    WHERE d.award_id=p_award_id AND (
     d.period_start IS NULL OR (d.period_start<=p_period_end AND d.period_end>=p_period_start
       AND (d.period_start,d.period_end)<>(p_period_start,p_period_end)))) THEN
   RAISE EXCEPTION 'GRANT_ENTITLEMENT_HISTORY_REQUIRES_REVIEW' USING ERRCODE='22023';
  END IF;
  SELECT id INTO v_period_id FROM private.student_grant_entitlement_periods
  WHERE award_id=p_award_id AND start_date=p_period_start AND end_date=p_period_end;
  IF v_period_id IS NULL THEN
   INSERT INTO private.student_grant_entitlement_periods(award_id,start_date,end_date,policy_id)
   VALUES(p_award_id,p_period_start,p_period_end,v_policy_id) RETURNING id INTO v_period_id;
  END IF;
  SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.student_grant_disbursements
   WHERE award_id=p_award_id AND period_start=p_period_start AND period_end=p_period_end;
 ELSE
  SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.student_grant_disbursements WHERE award_id=p_award_id;
 END IF;
 IF v_paid+p_amount>v_award.award_amount THEN RAISE EXCEPTION 'Payment exceeds the remaining approved amount for this award period.' USING ERRCODE='22023'; END IF;
 INSERT INTO public.student_grant_disbursements(award_id,entitlement_period_id,disbursement_policy_id,funding_responsibility,period_start,period_end,amount,currency,payment_date,payer_type,
  payment_channel,payment_reference,source_reference,recorded_by)
 VALUES(p_award_id,v_period_id,v_policy_id,v_funding,p_period_start,p_period_end,p_amount,p_currency,p_payment_date,p_payer_type,p_payment_channel,
  btrim(p_payment_reference),btrim(p_source_reference),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;
