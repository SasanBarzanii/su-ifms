INSERT INTO public.permissions(module,action,description) VALUES
 ('assets','manage_lifecycle','Request capitalization, transfer and depreciation of fixed assets'),
 ('assets','approve_lifecycle','Independently decide fixed asset lifecycle requests')
ON CONFLICT (module,action) DO NOTHING;

ALTER TABLE public.fixed_assets ADD COLUMN approved_change_id uuid;

CREATE TABLE private.asset_lifecycle_requests (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 asset_id uuid NOT NULL REFERENCES public.fixed_assets(id),
 action text NOT NULL CHECK(action IN ('capitalize','transfer','depreciate','dispose')),
 event_date date NOT NULL,
 payload jsonb NOT NULL,
 policy_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id),
 token uuid NOT NULL,
 requested_by uuid NOT NULL REFERENCES auth.users(id),
 requested_at timestamptz NOT NULL DEFAULT now(),
 decision text CHECK (decision IN ('approved','rejected')),
 decision_reference text,
 decided_by uuid REFERENCES auth.users(id),
 decided_at timestamptz,
 CHECK (decided_by IS NULL OR decided_by<>requested_by),
 UNIQUE(requested_by,token)
);
CREATE INDEX asset_lifecycle_requests_asset_idx ON private.asset_lifecycle_requests(asset_id,requested_at DESC);
CREATE UNIQUE INDEX asset_lifecycle_one_open_request ON private.asset_lifecycle_requests(asset_id)
 WHERE decision IS NULL;
ALTER TABLE public.fixed_assets ADD CONSTRAINT approved_asset_change_fkey
 FOREIGN KEY(approved_change_id) REFERENCES private.asset_lifecycle_requests(id);

CREATE TABLE private.asset_capitalizations (
 asset_id uuid PRIMARY KEY REFERENCES public.fixed_assets(id),
 request_id uuid NOT NULL UNIQUE REFERENCES private.asset_lifecycle_requests(id),
 policy_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id),
 category text NOT NULL,
 depreciate_from date NOT NULL
);
CREATE TABLE private.asset_depreciation_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 asset_id uuid NOT NULL REFERENCES private.asset_capitalizations(asset_id),
 request_id uuid NOT NULL REFERENCES private.asset_lifecycle_requests(id),
 month date NOT NULL,
 event_date date NOT NULL,
 amount numeric(20,2) NOT NULL CHECK(amount>=0),
 accumulated numeric(20,2) NOT NULL CHECK(accumulated>=amount),
 UNIQUE(asset_id,month)
);
CREATE TABLE private.asset_disposals (
 asset_id uuid PRIMARY KEY REFERENCES private.asset_capitalizations(asset_id),
 request_id uuid NOT NULL UNIQUE REFERENCES private.asset_lifecycle_requests(id),
 proceeds numeric(20,2) NOT NULL CHECK(proceeds>=0),
 disposed_on date NOT NULL
);
ALTER TABLE private.asset_lifecycle_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.asset_lifecycle_requests FORCE ROW LEVEL SECURITY;
ALTER TABLE private.asset_capitalizations ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.asset_capitalizations FORCE ROW LEVEL SECURITY;
ALTER TABLE private.asset_depreciation_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.asset_depreciation_events FORCE ROW LEVEL SECURITY;
ALTER TABLE private.asset_disposals ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.asset_disposals FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.asset_lifecycle_requests,private.asset_capitalizations,private.asset_depreciation_events,private.asset_disposals
 FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.validate_asset_lifecycle_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE config jsonb; currency record;
BEGIN
 config:=NEW.value_text::jsonb;
 IF NEW.value_type<>'json' OR COALESCE(config->>'method','')<>'straight_line'
    OR COALESCE(config->>'start_convention','') NOT IN ('entered_month','acquisition_month','following_month')
    OR COALESCE(config->>'disposal_month','') NOT IN ('include','exclude')
    OR COALESCE(config->>'rounding','')<>'cumulative_2'
    OR COALESCE(config->>'depreciation_fx','')<>'historical_cost'
    OR jsonb_typeof(config->'require_evidence') IS DISTINCT FROM 'boolean'
    OR jsonb_typeof(config->'capitalization_minimums') IS DISTINCT FROM 'object'
    OR config->'capitalization_minimums'='{}'::jsonb THEN
   RAISE EXCEPTION 'asset_policy_required' USING ERRCODE='23514';
 END IF;
 FOR currency IN SELECT key,value FROM jsonb_each_text(config->'capitalization_minimums') LOOP
   IF NOT EXISTS(SELECT 1 FROM public.currencies WHERE currency_code=currency.key)
     OR COALESCE(currency.value,'') !~ '^[0-9]{1,18}([.][0-9]{1,2})?$' THEN
     RAISE EXCEPTION 'asset_policy_required' USING ERRCODE='23514';
   END IF;
 END LOOP;
 RETURN NEW;
END
$$;
CREATE TRIGGER validate_asset_lifecycle_policy BEFORE INSERT OR UPDATE OF status ON public.institutional_policy_settings
FOR EACH ROW WHEN (NEW.setting_key='assets.lifecycle' AND NEW.status='active')
EXECUTE FUNCTION private.validate_asset_lifecycle_policy();

CREATE FUNCTION private.guard_capitalized_asset()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF NEW.status IS DISTINCT FROM OLD.status AND NEW.approved_change_id IS NOT DISTINCT FROM OLD.approved_change_id THEN
   RAISE EXCEPTION 'asset_independent' USING ERRCODE='42501';
 END IF;
 IF EXISTS(SELECT 1 FROM private.asset_capitalizations WHERE asset_id=OLD.id) THEN
   IF ROW(NEW.category,NEW.depreciation_start_date,NEW.residual_value,NEW.useful_life_months)
      IS DISTINCT FROM ROW(OLD.category,OLD.depreciation_start_date,OLD.residual_value,OLD.useful_life_months) THEN
     RAISE EXCEPTION 'asset_financial_terms_locked' USING ERRCODE='23514';
   END IF;
   IF ROW(NEW.location,NEW.custodian_name) IS DISTINCT FROM ROW(OLD.location,OLD.custodian_name)
      AND NEW.approved_change_id IS NOT DISTINCT FROM OLD.approved_change_id THEN
     RAISE EXCEPTION 'asset_independent' USING ERRCODE='42501';
   END IF;
 END IF;
 RETURN NEW;
END
$$;
CREATE TRIGGER guard_capitalized_asset BEFORE UPDATE ON public.fixed_assets
FOR EACH ROW EXECUTE FUNCTION private.guard_capitalized_asset();

CREATE FUNCTION private.request_asset_lifecycle(p_asset uuid,p_action text,p_payload jsonb)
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

CREATE FUNCTION private.record_asset_depreciation(p_asset public.fixed_assets,p_cap private.asset_capitalizations,
 p_request uuid,p_date date,p_disposal_rule text)
RETURNS void LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
 end_month date:=date_trunc('month',p_date)::date;
 prior private.asset_depreciation_events%ROWTYPE;
 next_month date;
 periods int;
 accumulated numeric;
BEGIN
 IF p_disposal_rule='exclude' THEN end_month:=(end_month-interval '1 month')::date; END IF;
 SELECT * INTO prior FROM private.asset_depreciation_events WHERE asset_id=p_asset.id ORDER BY month DESC LIMIT 1;
 next_month:=COALESCE((prior.month+interval '1 month')::date,p_cap.depreciate_from);
 IF p_disposal_rule IS NOT NULL AND prior.month>end_month THEN RAISE EXCEPTION 'asset_depreciation_period' USING ERRCODE='23514'; END IF;
 IF end_month<next_month
    OR next_month>=(p_cap.depreciate_from+make_interval(months=>p_asset.useful_life_months))::date THEN
   IF p_disposal_rule IS NOT NULL THEN RETURN; END IF;
   RAISE EXCEPTION 'asset_depreciation_period' USING ERRCODE='23514';
 END IF;
 IF next_month<>end_month OR p_disposal_rule='exclude' THEN RAISE EXCEPTION 'asset_depreciation_period' USING ERRCODE='23514'; END IF;
 periods:=(extract(year FROM next_month)::int-extract(year FROM p_cap.depreciate_from)::int)*12
   +extract(month FROM next_month)::int-extract(month FROM p_cap.depreciate_from)::int+1;
 accumulated:=round((p_asset.acquisition_cost-p_asset.residual_value)*periods/p_asset.useful_life_months,2);
 INSERT INTO private.asset_depreciation_events(asset_id,request_id,month,event_date,amount,accumulated)
 VALUES(p_asset.id,p_request,next_month,p_date,accumulated-COALESCE(prior.accumulated,0),accumulated);
END
$$;

CREATE FUNCTION private.decide_asset_lifecycle(p_asset uuid,p_request uuid,p_decision text,p_reference text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 job private.asset_lifecycle_requests%ROWTYPE;
 asset public.fixed_assets%ROWTYPE;
 cap private.asset_capitalizations%ROWTYPE;
 options jsonb;
 start_month date;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('assets','view') OR NOT public.has_permission('assets','approve_lifecycle') THEN
   RAISE EXCEPTION 'asset_forbidden' USING ERRCODE='42501';
 END IF;
 IF COALESCE(p_decision,'') NOT IN ('approved','rejected') OR NULLIF(btrim(p_reference),'') IS NULL OR length(p_reference)>200 THEN
   RAISE EXCEPTION 'asset_invalid' USING ERRCODE='22023';
 END IF;
 SELECT * INTO asset FROM public.fixed_assets WHERE id=p_asset FOR UPDATE;
 SELECT * INTO job FROM private.asset_lifecycle_requests WHERE asset_id=p_asset AND id=p_request FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'asset_missing' USING ERRCODE='P0002'; END IF;
 IF actor=job.requested_by OR (job.action IN ('capitalize','dispose') AND actor=asset.created_by) THEN
   RAISE EXCEPTION 'asset_independent' USING ERRCODE='42501';
 END IF;
 IF job.decision IS NOT NULL THEN
   IF job.decision=p_decision AND job.decided_by=actor AND job.decision_reference=btrim(p_reference) THEN RETURN job.id; END IF;
   RAISE EXCEPTION 'asset_request_conflict' USING ERRCODE='23505';
 END IF;
 IF p_decision='approved' THEN
   SELECT * INTO cap FROM private.asset_capitalizations WHERE asset_id=p_asset;
   SELECT s.value_text::jsonb INTO options FROM public.institutional_policy_settings s WHERE id=job.policy_id
    AND s.status IN ('active','superseded');
   IF asset.status<>'active' OR options IS NULL OR (job.action='capitalize') IS DISTINCT FROM (cap.asset_id IS NULL) THEN
     RAISE EXCEPTION 'asset_transition' USING ERRCODE='23514';
   END IF;
   IF job.action='capitalize' THEN
     IF asset.acquisition_cost<(options->'capitalization_minimums'->>asset.currency_code)::numeric THEN
       RAISE EXCEPTION 'asset_capitalization_limit' USING ERRCODE='23514';
     END IF;
     start_month:=date_trunc('month',CASE options->>'start_convention'
       WHEN 'acquisition_month' THEN asset.acquisition_date
       WHEN 'following_month' THEN (date_trunc('month',asset.acquisition_date)+interval '1 month')::date
       ELSE asset.depreciation_start_date END)::date;
     INSERT INTO private.asset_capitalizations(asset_id,request_id,policy_id,category,depreciate_from)
     VALUES(p_asset,job.id,job.policy_id,asset.category,start_month);
   ELSIF job.action='transfer' THEN
     IF EXISTS (SELECT 1 FROM private.asset_lifecycle_requests r WHERE r.asset_id=p_asset
                 AND r.action='transfer' AND r.decision='approved' AND r.event_date>job.event_date) THEN
       RAISE EXCEPTION 'asset_transition' USING ERRCODE='23514';
     END IF;
     UPDATE public.fixed_assets SET location=job.payload->>'location',custodian_name=job.payload->>'custodian',approved_change_id=job.id
     WHERE id=p_asset;
   ELSIF job.action='depreciate' THEN
     PERFORM private.record_asset_depreciation(asset,cap,job.id,job.event_date,NULL);
   ELSIF job.action='dispose' THEN
     PERFORM private.record_asset_depreciation(asset,cap,job.id,job.event_date,options->>'disposal_month');
     INSERT INTO private.asset_disposals(asset_id,request_id,proceeds,disposed_on)
     VALUES(p_asset,job.id,(job.payload->>'proceeds')::numeric,job.event_date);
     UPDATE public.fixed_assets SET status='disposed',disposal_date=job.event_date,disposal_proceeds=(job.payload->>'proceeds')::numeric,
       disposal_reason=job.payload->>'reason',approved_change_id=job.id WHERE id=p_asset;
   END IF;
 END IF;
 UPDATE private.asset_lifecycle_requests
 SET decision=p_decision,decision_reference=btrim(p_reference),decided_by=actor,decided_at=now() WHERE id=job.id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,job.action||'_'||p_decision,'assets','fixed_assets',p_asset,'Decided a fixed asset lifecycle request.',
   jsonb_build_object('request_id',job.id,'policy_id',job.policy_id,'reference',btrim(p_reference),'event_date',job.event_date));
 RETURN job.id;
END
$$;

CREATE FUNCTION private.read_asset_lifecycle(p_asset uuid)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE response jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('assets','view') THEN
   RAISE EXCEPTION 'asset_forbidden' USING ERRCODE='42501';
 END IF;
 SELECT jsonb_build_object('id',a.id,'tag',a.asset_tag,'currency',a.currency_code,'status',a.status,'capitalized',c.asset_id IS NOT NULL,
    'acquisition_date',a.acquisition_date,'depreciate_from',c.depreciate_from,'acquisition_cost',a.acquisition_cost::text,
    'accumulated',COALESCE((SELECT sum(amount) FROM private.asset_depreciation_events WHERE asset_id=a.id),0)::text,
    'requests',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
      SELECT r.id,r.action,r.event_date,r.decision,r.decision_reference,r.payload,r.requested_by=auth.uid() AS mine,
        (r.action IN ('capitalize','dispose') AND a.created_by=auth.uid()) AS asset_maker,
        s.version AS policy_version
      FROM private.asset_lifecycle_requests r JOIN public.institutional_policy_settings s ON s.id=r.policy_id
      WHERE r.asset_id=a.id ORDER BY r.requested_at DESC LIMIT 100) x),'[]'::jsonb),
    'depreciation',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
      SELECT d.id,d.month,d.event_date,d.amount::text,d.accumulated::text,j.id AS journal_id,j.status AS journal_status
      FROM private.asset_depreciation_events d
      LEFT JOIN private.financial_journal_links l ON l.kind='asset_depreciation' AND l.event_id=d.id
      LEFT JOIN public.journal_entries j ON j.id=l.journal_id AND public.has_permission('accounting','view')
      WHERE d.asset_id=a.id ORDER BY d.month DESC LIMIT 100) x),'[]'::jsonb))
 INTO response FROM public.fixed_assets a LEFT JOIN private.asset_capitalizations c ON c.asset_id=a.id WHERE a.id=p_asset;
 IF response IS NULL THEN RAISE EXCEPTION 'asset_missing' USING ERRCODE='P0002'; END IF;
 RETURN response;
END
$$;

CREATE OR REPLACE VIEW private.asset_journal_events AS
SELECT 'asset_acquisition'::text AS kind,a.id AS event_id,a.acquisition_date AS event_date,a.currency_code::text AS currency,
 a.acquisition_cost::numeric AS amount,c.category AS dimension,a.asset_tag::text AS reference,NULL::uuid AS receipt_id
FROM public.fixed_assets a JOIN private.asset_capitalizations c ON c.asset_id=a.id
UNION ALL
SELECT 'asset_depreciation',d.id,d.event_date,a.currency_code,d.amount,c.category,a.asset_tag,NULL::uuid
FROM private.asset_depreciation_events d JOIN private.asset_capitalizations c ON c.asset_id=d.asset_id
JOIN public.fixed_assets a ON a.id=d.asset_id WHERE d.amount>0
UNION ALL
SELECT 'asset_disposal',d.asset_id,d.disposed_on,a.currency_code,a.acquisition_cost,c.category,a.asset_tag,NULL::uuid
FROM private.asset_disposals d JOIN public.fixed_assets a ON a.id=d.asset_id
JOIN private.asset_capitalizations c ON c.asset_id=a.id;

CREATE FUNCTION public.request_asset_lifecycle(p_asset uuid,p_action text,p_payload jsonb)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.request_asset_lifecycle(p_asset,p_action,p_payload)
$$;
CREATE FUNCTION public.decide_asset_lifecycle(p_asset uuid,p_request uuid,p_decision text,p_reference text)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.decide_asset_lifecycle(p_asset,p_request,p_decision,p_reference)
$$;
CREATE FUNCTION public.read_asset_lifecycle(p_asset uuid)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT private.read_asset_lifecycle(p_asset)
$$;

REVOKE ALL ON FUNCTION public.dispose_fixed_asset(uuid,date,numeric,text),private.validate_asset_lifecycle_policy(),private.guard_capitalized_asset(),
 private.record_asset_depreciation(public.fixed_assets,private.asset_capitalizations,uuid,date,text)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.request_asset_lifecycle(uuid,text,jsonb),private.request_asset_lifecycle(uuid,text,jsonb),
 public.decide_asset_lifecycle(uuid,uuid,text,text),private.decide_asset_lifecycle(uuid,uuid,text,text),
 public.read_asset_lifecycle(uuid),private.read_asset_lifecycle(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.request_asset_lifecycle(uuid,text,jsonb),private.request_asset_lifecycle(uuid,text,jsonb),
 public.decide_asset_lifecycle(uuid,uuid,text,text),private.decide_asset_lifecycle(uuid,uuid,text,text),
 public.read_asset_lifecycle(uuid),private.read_asset_lifecycle(uuid) TO authenticated;

ALTER TABLE private.financial_journal_links ADD COLUMN expected_lines jsonb;

-- Asset depreciation uses the original approved acquisition rate.
-- Disposal uses the posted carrying value and recognizes proceeds separately.
CREATE FUNCTION private.build_asset_journal(p_kind text,p_event uuid,p_date date,p_mapping jsonb,p_ledger_currency text)
RETURNS jsonb LANGUAGE plpgsql SET search_path='' AS $$
DECLARE
 target_asset uuid;
 asset public.fixed_assets%ROWTYPE;
 depreciation private.asset_depreciation_events%ROWTYPE;
 disposition private.asset_disposals%ROWTYPE;
 acquisition private.financial_journal_links%ROWTYPE;
 booked_depreciation numeric;
 earlier_total numeric;
 accrued numeric;
 proceeds numeric;
 gain numeric;
 gain_account uuid;
 debits jsonb;
 credit_account uuid:=(p_mapping->>'credit_account_id')::uuid;
 debit_account uuid:=(p_mapping->>'debit_account_id')::uuid;
 conversion public.exchange_rates%ROWTYPE;
 funding numeric;
 result jsonb;
BEGIN
 IF p_kind='asset_depreciation' THEN
   SELECT * INTO depreciation FROM private.asset_depreciation_events WHERE id=p_event;
   target_asset:=depreciation.asset_id;
 ELSE
   SELECT * INTO disposition FROM private.asset_disposals WHERE asset_id=p_event;
   target_asset:=disposition.asset_id;
 END IF;
 SELECT * INTO asset FROM public.fixed_assets a WHERE a.id=target_asset;
 SELECT l.* INTO acquisition FROM private.financial_journal_links l JOIN public.journal_entries j ON j.id=l.journal_id
 WHERE l.kind='asset_acquisition' AND l.event_id=target_asset AND j.status='posted' AND j.entry_date<=p_date
 FOR UPDATE OF j;
 IF acquisition.journal_id IS NULL OR acquisition.journal_currency<>p_ledger_currency
    OR EXISTS(SELECT 1 FROM public.journal_entries WHERE reversal_of_id=acquisition.journal_id) THEN
   RAISE EXCEPTION 'source_original_required' USING ERRCODE='23514';
 END IF;
 IF EXISTS(
    SELECT 1 FROM private.asset_depreciation_events d
    LEFT JOIN private.financial_journal_links l ON l.kind='asset_depreciation' AND l.event_id=d.id
    LEFT JOIN public.journal_entries j ON j.id=l.journal_id
    WHERE d.asset_id=target_asset AND d.amount>0 AND (p_kind='asset_disposal' OR d.month<depreciation.month)
      AND (j.status IS DISTINCT FROM 'posted' OR j.entry_date>p_date
           OR EXISTS(SELECT 1 FROM public.journal_entries r WHERE r.reversal_of_id=j.id))) THEN
   RAISE EXCEPTION 'source_asset_depreciation_required' USING ERRCODE='23514';
 END IF;
 SELECT COALESCE(sum(l.journal_amount),0) INTO earlier_total
 FROM private.asset_depreciation_events d
 JOIN private.financial_journal_links l ON l.kind='asset_depreciation' AND l.event_id=d.id
 WHERE d.asset_id=target_asset AND (p_kind='asset_disposal' OR d.month<depreciation.month);

 IF p_kind='asset_depreciation' THEN
   booked_depreciation:=round(depreciation.accumulated*acquisition.journal_amount/asset.acquisition_cost,2)-earlier_total;
   IF booked_depreciation<=0 OR booked_depreciation+earlier_total>acquisition.journal_amount
      OR debit_account=acquisition.debit_account_id OR credit_account=acquisition.debit_account_id THEN
     RAISE EXCEPTION 'source_amount_precision' USING ERRCODE='23514';
   END IF;
   RETURN jsonb_build_object('amount',booked_depreciation,'exchange_rate_id',acquisition.exchange_rate_id,
     'parent_id',acquisition.journal_id,'lines',jsonb_build_array(
       jsonb_build_object('account_id',debit_account,'debit',booked_depreciation),
       jsonb_build_object('account_id',credit_account,'credit',booked_depreciation)));
 END IF;

 gain_account:=(p_mapping->>'gain_loss_account_id')::uuid;
 IF gain_account IS NULL OR gain_account IN (debit_account,credit_account)
    OR credit_account<>acquisition.debit_account_id OR earlier_total>acquisition.journal_amount THEN
   RAISE EXCEPTION 'source_mapping_required' USING ERRCODE='23514';
 END IF;
 proceeds:=disposition.proceeds;
 IF proceeds>0 AND asset.currency_code<>p_ledger_currency THEN
   SELECT * INTO conversion FROM public.exchange_rates WHERE id=(p_mapping->>'exchange_rate_id')::uuid;
   IF conversion.id IS NULL OR conversion.currency_code<>asset.currency_code OR p_ledger_currency<>'IQD'
      OR conversion.effective_date>disposition.disposed_on THEN
     RAISE EXCEPTION 'source_rate_required' USING ERRCODE='23514';
   END IF;
   proceeds:=proceeds*conversion.rate_to_iqd;
   IF p_mapping->>'rounding'='round_2' THEN proceeds:=round(proceeds,2);
   ELSIF proceeds<>trunc(proceeds,2) THEN RAISE EXCEPTION 'source_amount_precision' USING ERRCODE='23514'; END IF;
 END IF;
 accrued:=earlier_total;
 gain:=proceeds-(acquisition.journal_amount-accrued);
 SELECT COALESCE(jsonb_agg(jsonb_build_object('account_id',x.account_id,'debit',x.amount) ORDER BY x.account_id),'[]'::jsonb)
 INTO debits FROM (
   SELECT l.credit_account_id AS account_id,sum(l.journal_amount) AS amount
   FROM private.asset_depreciation_events d
   JOIN private.financial_journal_links l ON l.kind='asset_depreciation' AND l.event_id=d.id
   WHERE d.asset_id=target_asset GROUP BY l.credit_account_id
 ) x;
 IF EXISTS(SELECT 1 FROM jsonb_array_elements(debits) l WHERE (l->>'account_id')::uuid IN (debit_account,credit_account,gain_account)) THEN
   RAISE EXCEPTION 'source_mapping_required' USING ERRCODE='23514';
 END IF;
 result:=debits||jsonb_build_array(jsonb_build_object('account_id',credit_account,'credit',acquisition.journal_amount));
 IF proceeds>0 THEN result:=result||jsonb_build_array(jsonb_build_object('account_id',debit_account,'debit',proceeds)); END IF;
 IF gain<>0 THEN result:=result||jsonb_build_array(jsonb_build_object('account_id',gain_account,'debit',GREATEST(-gain,0),'credit',GREATEST(gain,0))); END IF;
 funding:=proceeds+accrued+GREATEST(-gain,0);
 RETURN jsonb_build_object('amount',funding,'exchange_rate_id',conversion.id,'parent_id',acquisition.journal_id,'lines',result);
END
$$;
REVOKE ALL ON FUNCTION private.build_asset_journal(text,uuid,date,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.guard_asset_journal_reversal()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF EXISTS (
   SELECT 1 FROM private.financial_journal_links l JOIN private.asset_depreciation_events d ON d.id=l.event_id
   WHERE l.kind='asset_depreciation' AND l.journal_id=NEW.reversal_of_id
    AND (EXISTS (SELECT 1 FROM private.asset_disposals WHERE asset_id=d.asset_id)
         OR EXISTS (SELECT 1 FROM private.asset_depreciation_events later JOIN private.financial_journal_links linked
            ON linked.kind='asset_depreciation' AND linked.event_id=later.id
            WHERE later.asset_id=d.asset_id AND later.month>d.month))) THEN
   RAISE EXCEPTION 'Unwind later asset accounting activity before reversing depreciation.' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END
$$;
CREATE TRIGGER guard_asset_journal_reversal BEFORE INSERT ON public.journal_entries FOR EACH ROW
WHEN (NEW.reversal_of_id IS NOT NULL) EXECUTE FUNCTION private.guard_asset_journal_reversal();
REVOKE ALL ON FUNCTION private.guard_asset_journal_reversal() FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.validate_financial_journal_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  config jsonb;
  mapping jsonb;
  base text;
  exchange public.exchange_rates%ROWTYPE;
BEGIN
  IF NEW.setting_key NOT IN ('tuition.accounting_mappings', 'expenses.accounting_mappings',
                             'student_grants.accounting_mappings', 'assets.accounting_mappings')
     OR NEW.status <> 'active' OR (TG_OP = 'UPDATE' AND OLD.status = 'active') THEN
    RETURN NEW;
  END IF;
  IF NEW.value_type <> 'json' THEN
    RAISE EXCEPTION 'Accounting mappings must be JSON.' USING ERRCODE = '23514';
  END IF;
  config := NEW.value_text::jsonb;
  base := config->>'ledger_currency';
  IF NOT EXISTS (SELECT 1 FROM public.currencies c WHERE c.currency_code = base)
     OR EXISTS (SELECT 1 FROM private.financial_journal_currency c WHERE c.currency <> base)
     OR jsonb_typeof(config->'mappings') IS DISTINCT FROM 'array'
     OR COALESCE(config->>'posting_date_rule','') NOT IN ('source_date', 'open_period_date') THEN
    RAISE EXCEPTION 'Configure the ledger currency, posting date rule and account mappings.' USING ERRCODE = '23514';
  END IF;
  IF jsonb_array_length(config->'mappings') NOT BETWEEN 1 AND 200 THEN
    RAISE EXCEPTION 'Configure between one and 200 account mappings.' USING ERRCODE = '23514';
  END IF;

  FOR mapping IN SELECT value FROM jsonb_array_elements(config->'mappings') LOOP
    IF private.financial_journal_policy_key(mapping->>'event') IS DISTINCT FROM NEW.setting_key
       OR NOT EXISTS (SELECT 1 FROM public.currencies c WHERE c.currency_code = mapping->>'currency')
       OR (mapping ? 'dimension' AND (jsonb_typeof(mapping->'dimension') <> 'string'
            OR length(btrim(mapping->>'dimension')) NOT BETWEEN 1 AND 120))
       OR (mapping->>'debit_account_id') IS NULL OR (mapping->>'credit_account_id') IS NULL
       OR (mapping->>'debit_account_id')::uuid = (mapping->>'credit_account_id')::uuid THEN
      RAISE EXCEPTION 'Each mapping requires a recognized event, currency and distinct accounts.' USING ERRCODE = '23514';
    END IF;
    PERFORM 1 FROM public.chart_of_accounts WHERE is_active AND is_postable
      AND id IN ((mapping->>'debit_account_id')::uuid, (mapping->>'credit_account_id')::uuid)
      ORDER BY id FOR SHARE;
    IF (SELECT count(*) FROM public.chart_of_accounts WHERE is_active AND is_postable
          AND id IN ((mapping->>'debit_account_id')::uuid, (mapping->>'credit_account_id')::uuid)) <> 2 THEN
      RAISE EXCEPTION 'Accounting mappings require active, postable accounts.' USING ERRCODE = '23514';
    END IF;
    IF mapping->>'event' = 'asset_disposal' AND (
        mapping->>'gain_loss_account_id' IS NULL
        OR (mapping->>'gain_loss_account_id')::uuid IN ((mapping->>'debit_account_id')::uuid,(mapping->>'credit_account_id')::uuid)
        OR NOT EXISTS(SELECT 1 FROM public.chart_of_accounts WHERE id=(mapping->>'gain_loss_account_id')::uuid
                       AND is_active AND is_postable)) THEN
      RAISE EXCEPTION 'Asset disposal mappings require a distinct, postable gain or loss account.' USING ERRCODE = '23514';
    END IF;
    IF mapping->>'currency' <> base AND mapping->>'event' <> 'asset_depreciation' THEN
      SELECT * INTO exchange FROM public.exchange_rates WHERE id = (mapping->>'exchange_rate_id')::uuid;
      IF base <> 'IQD' OR exchange.id IS NULL OR exchange.currency_code <> mapping->>'currency'
         OR exchange.effective_date > NEW.effective_from
         OR COALESCE(mapping->>'rounding','') NOT IN ('exact', 'round_2') THEN
        RAISE EXCEPTION 'Foreign currency mappings require an approved rate and rounding rule.' USING ERRCODE = '23514';
      END IF;
    ELSIF mapping->>'exchange_rate_id' IS NOT NULL OR mapping->>'rounding' IS NOT NULL THEN
      RAISE EXCEPTION 'Do not configure conversion for the ledger currency.' USING ERRCODE = '23514';
    END IF;
  END LOOP;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(config->'mappings') m
    GROUP BY m->>'event', m->>'currency', m->>'dimension' HAVING count(*) > 1) THEN
    RAISE EXCEPTION 'Event, currency and dimension mappings must be unique.' USING ERRCODE = '23514';
  END IF;
  RETURN NEW;
END;
$$;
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

CREATE OR REPLACE FUNCTION private.reconcile_source_journals(p_kind text, p_start date, p_end date, p_offset integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT public.has_permission('accounting','view')
     OR NOT private.financial_journal_can_view(p_kind) THEN
    RAISE EXCEPTION USING ERRCODE = '42501', MESSAGE = 'source_forbidden';
  END IF;
  IF p_start IS NULL OR p_end IS NULL OR p_end NOT BETWEEN p_start AND p_start + 366
     OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 100000 THEN
    RAISE EXCEPTION USING ERRCODE = '22023', MESSAGE = 'source_date_range';
  END IF;
  RETURN (
    WITH events AS (
      SELECT * FROM private.financial_journal_events e
      WHERE e.kind = p_kind AND e.event_date BETWEEN p_start AND p_end
      ORDER BY e.event_date DESC, e.event_id LIMIT 51 OFFSET p_offset
    )
    SELECT COALESCE(jsonb_agg(jsonb_build_object(
      'event_id', e.event_id, 'event_date', e.event_date, 'reference', e.reference,
      'source_amount', e.amount::text, 'source_currency', e.currency,
      'journal_amount', l.journal_amount::text, 'journal_currency', l.journal_currency,
      'journal_id', j.id, 'journal_number', j.entry_number, 'journal_date', j.entry_date,
      'reversal_id', r.id, 'reversal_status', r.status,
      'mapping_version', policy.version,
      'status', CASE WHEN j.id IS NULL THEN 'unlinked'
        WHEN e.amount <> l.source_amount OR e.currency <> l.source_currency OR e.event_date <> l.event_date
          OR CASE WHEN l.expected_lines IS NULL THEN
               totals.line_count <> 2 OR totals.debit IS DISTINCT FROM l.journal_amount OR totals.credit IS DISTINCT FROM l.journal_amount
             ELSE NOT totals.matches_expected END THEN 'mismatch'
        WHEN r.status = 'posted' THEN 'reversed' ELSE j.status END
    ) ORDER BY e.event_date DESC, e.event_id), '[]'::jsonb)
    FROM events e
    LEFT JOIN private.financial_journal_links l ON l.kind = e.kind AND l.event_id = e.event_id
    LEFT JOIN public.journal_entries j ON j.id = l.journal_id
    LEFT JOIN public.journal_entries r ON r.reversal_of_id = j.id
    LEFT JOIN public.institutional_policy_settings policy ON policy.id = l.mapping_id
    LEFT JOIN LATERAL (
      SELECT count(*) AS line_count, sum(line.debit) FILTER (WHERE account_id = l.debit_account_id) AS debit,
        sum(line.credit) FILTER (WHERE account_id = l.credit_account_id) AS credit,
        count(*) = jsonb_array_length(l.expected_lines) AND COALESCE(bool_and(
          EXISTS(SELECT 1 FROM jsonb_array_elements(l.expected_lines) WITH ORDINALITY AS x(item,position)
          WHERE x.position=line.line_number AND (x.item->>'account_id')::uuid=line.account_id
            AND COALESCE((x.item->>'debit')::numeric,0)=line.debit
            AND COALESCE((x.item->>'credit')::numeric,0)=line.credit)),false) AS matches_expected
      FROM public.journal_entry_lines line WHERE line.journal_entry_id = j.id
    ) totals ON true
  );
END;
$$;
