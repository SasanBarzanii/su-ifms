-- Student Grants: immutable policy-defined award periods. Existing payment evidence is not rewritten.
CREATE TABLE private.student_grant_entitlement_periods (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 award_id uuid NOT NULL REFERENCES public.student_grant_awards(id) ON DELETE RESTRICT,
 start_date date NOT NULL,
 end_date date NOT NULL,
 policy_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 CHECK (start_date <= end_date),
 UNIQUE (award_id,start_date,end_date),
 UNIQUE (award_id,id,start_date,end_date)
);
ALTER TABLE private.student_grant_entitlement_periods ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.student_grant_entitlement_periods FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.student_grant_entitlement_periods FROM PUBLIC,anon,authenticated,service_role;

-- The write lock provides a real tuple conflict even at REPEATABLE READ, rather than
-- relying only on SELECT FOR UPDATE to make aggregate reads safe.
CREATE TABLE private.student_grant_award_payment_locks (
 award_id uuid PRIMARY KEY REFERENCES public.student_grant_awards(id) ON DELETE RESTRICT,
 touched_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
ALTER TABLE private.student_grant_award_payment_locks ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.student_grant_award_payment_locks FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.student_grant_award_payment_locks FROM PUBLIC,anon,authenticated,service_role;

ALTER TABLE public.student_grant_disbursements
 ADD COLUMN entitlement_period_id uuid,
 ADD COLUMN disbursement_policy_id uuid REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 ADD CONSTRAINT student_grant_payment_entitlement_required_dates CHECK (
  entitlement_period_id IS NULL OR (period_start IS NOT NULL AND period_end IS NOT NULL)
 ),
 ADD CONSTRAINT student_grant_payment_entitlement_fk
 FOREIGN KEY (award_id,entitlement_period_id,period_start,period_end)
 REFERENCES private.student_grant_entitlement_periods(award_id,id,start_date,end_date)
 ON DELETE RESTRICT;

CREATE OR REPLACE FUNCTION private.student_grant_entitlement_calendar(p_options jsonb,p_frequency text)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path=''
AS $$
DECLARE v_frequency jsonb; v_calendar jsonb; v_period jsonb; v_start date; v_end date; v_count integer;
BEGIN
 IF jsonb_typeof(p_options->'payment_frequencies') IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 SELECT count(*), (array_agg(x))[1] INTO v_count,v_frequency
 FROM jsonb_array_elements(p_options->'payment_frequencies') x
 WHERE x->>'value'=p_frequency;
 IF v_count<>1 OR (v_frequency->'requires_period') IS DISTINCT FROM 'true'::jsonb THEN RETURN NULL; END IF;
 v_calendar:=v_frequency->'entitlement_periods';
 IF jsonb_typeof(v_calendar) IS DISTINCT FROM 'array' THEN RETURN NULL; END IF;
 IF jsonb_array_length(v_calendar) NOT BETWEEN 1 AND 1000 THEN RETURN NULL; END IF;
 FOR v_period IN SELECT x FROM jsonb_array_elements(v_calendar) x LOOP
  IF jsonb_typeof(v_period) IS DISTINCT FROM 'object'
  OR COALESCE(v_period->>'start_date','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'
  OR COALESCE(v_period->>'end_date','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN RETURN NULL; END IF;
  v_start:=(v_period->>'start_date')::date;
  v_end:=(v_period->>'end_date')::date;
  IF v_start>v_end THEN RETURN NULL; END IF;
 END LOOP;
 -- Dates are inclusive. Sorting by start and checking the previous maximum detects all overlaps.
 IF EXISTS (
  SELECT FROM (
   SELECT (x->>'start_date')::date AS starts,
    max((x->>'end_date')::date) OVER (
     ORDER BY (x->>'start_date')::date,(x->>'end_date')::date
     ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
    ) AS previous_end
   FROM jsonb_array_elements(v_calendar) x
  ) sorted WHERE starts<=previous_end
 ) THEN RETURN NULL; END IF;
 RETURN v_calendar;
EXCEPTION WHEN invalid_datetime_format OR datetime_field_overflow THEN RETURN NULL;
END;
$$;
ALTER FUNCTION private.student_grant_entitlement_calendar(jsonb,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.student_grant_entitlement_calendar(jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION private.validate_student_grant_entitlement_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE config jsonb; frequency jsonb;
BEGIN
 IF NEW.setting_key<>'student_grants.options' OR NEW.status<>'active'
   OR (TG_OP='UPDATE' AND OLD.status='active' AND OLD.value_text=NEW.value_text) THEN RETURN NEW; END IF;
 IF NEW.value_type<>'json' THEN RETURN NEW; END IF;
 config:=NEW.value_text::jsonb;
 IF jsonb_typeof(config->'payment_frequencies') IS DISTINCT FROM 'array' THEN RETURN NEW; END IF;
 FOR frequency IN SELECT * FROM jsonb_array_elements(config->'payment_frequencies') LOOP
  IF (frequency->'requires_period')='true'::jsonb AND
    private.student_grant_entitlement_calendar(config,frequency->>'value') IS NULL THEN
   RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Recurring grant frequencies need distinct, approved entitlement periods with valid, non-overlapping dates.';
  END IF;
 END LOOP;
 RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION private.validate_student_grant_entitlement_policy() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER validate_student_grant_entitlement_policy
BEFORE INSERT OR UPDATE ON public.institutional_policy_settings
FOR EACH ROW EXECUTE FUNCTION private.validate_student_grant_entitlement_policy();

CREATE OR REPLACE FUNCTION public.record_student_grant_disbursement(
 p_award_id uuid,p_period_start date,p_period_end date,p_amount numeric,p_currency text,p_payment_date date,
 p_payer_type text,p_payment_channel text,p_payment_reference text,p_source_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid; v_award public.student_grant_awards%ROWTYPE; v_program public.student_grant_programs%ROWTYPE;
 v_paid numeric; v_requires_period boolean; v_payer_allowed boolean;
 v_policy_id uuid; v_policy jsonb; v_calendar jsonb; v_period_id uuid; v_frequency_count integer;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','record_disbursements') THEN
  RAISE EXCEPTION 'Grant disbursement recording permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_award_id IS NULL OR p_amount IS NULL OR p_amount<=0 OR p_amount>=10000000000000000 OR trunc(p_amount,2)<>p_amount
  OR p_currency IS NULL OR p_currency !~ '^[A-Z]{3}$' OR p_payment_date IS NULL OR NOT isfinite(p_payment_date)
  OR p_payment_reference IS NULL OR length(btrim(p_payment_reference)) NOT BETWEEN 1 AND 120
  OR p_source_reference IS NULL OR length(btrim(p_source_reference)) NOT BETWEEN 1 AND 1000
  OR ((p_period_start IS NULL)<>(p_period_end IS NULL)) OR (p_period_end IS NOT NULL AND p_period_end<p_period_start)
 THEN RAISE EXCEPTION 'Invalid grant payment record.' USING ERRCODE='22023'; END IF;
 SELECT a.* INTO v_award FROM public.student_grant_awards a WHERE a.id=p_award_id AND a.status='approved' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Approved student grant award not found.' USING ERRCODE='P0002'; END IF;
 INSERT INTO private.student_grant_award_payment_locks(award_id)
 VALUES(p_award_id) ON CONFLICT (award_id) DO UPDATE SET touched_at=clock_timestamp();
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
 INSERT INTO public.student_grant_disbursements(award_id,entitlement_period_id,disbursement_policy_id,period_start,period_end,amount,currency,payment_date,payer_type,
  payment_channel,payment_reference,source_reference,recorded_by)
 VALUES(p_award_id,v_period_id,v_policy_id,p_period_start,p_period_end,p_amount,p_currency,p_payment_date,p_payer_type,p_payment_channel,
  btrim(p_payment_reference),btrim(p_source_reference),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;
