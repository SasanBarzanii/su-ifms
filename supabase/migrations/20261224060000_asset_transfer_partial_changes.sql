-- A missing or legacy null transfer field preserves custody; clearing requires explicit intent.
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
 new_location text:=NULLIF(btrim(p_payload->>'location'),'');
 new_custodian text:=NULLIF(btrim(p_payload->>'custodian'),'');
 clear_location boolean:=COALESCE(p_payload->'clear_location'='true'::jsonb,false);
 clear_custodian boolean:=COALESCE(p_payload->'clear_custodian'='true'::jsonb,false);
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
   IF (p_payload ? 'clear_location' AND jsonb_typeof(p_payload->'clear_location')<>'boolean')
      OR (p_payload ? 'clear_custodian' AND jsonb_typeof(p_payload->'clear_custodian')<>'boolean')
      OR (p_payload ? 'location' AND jsonb_typeof(p_payload->'location') NOT IN ('string','null'))
      OR (p_payload ? 'custodian' AND jsonb_typeof(p_payload->'custodian') NOT IN ('string','null'))
      OR (clear_location AND new_location IS NOT NULL) OR (clear_custodian AND new_custodian IS NOT NULL)
      OR (NOT clear_location AND NOT clear_custodian AND new_location IS NULL AND new_custodian IS NULL)
      OR length(new_location)>200 OR length(new_custodian)>200 THEN
     RAISE EXCEPTION 'asset_invalid' USING ERRCODE='22023';
   END IF;
   fields:=jsonb_strip_nulls(jsonb_build_object('location',new_location,'custodian',new_custodian,'evidence',evidence,
     'clear_location',CASE WHEN clear_location THEN true END,'clear_custodian',CASE WHEN clear_custodian THEN true END));
 ELSE
   fields:=jsonb_build_object('evidence',evidence);
 END IF;
 SELECT * INTO existing FROM private.asset_lifecycle_requests r WHERE r.requested_by=actor AND r.token=request_token;
 IF FOUND THEN
   IF existing.asset_id=p_asset AND existing.action=p_action AND existing.event_date=on_date AND
      (CASE WHEN p_action='transfer' THEN jsonb_strip_nulls(existing.payload)=fields ELSE existing.payload=fields END)
      THEN RETURN existing.id; END IF;
   RAISE EXCEPTION 'asset_request_conflict' USING ERRCODE='23505';
 END IF;
 SELECT * INTO cap FROM private.asset_capitalizations WHERE asset_id=p_asset;
 IF asset.status<>'active' OR on_date<asset.acquisition_date OR (p_action='capitalize') IS DISTINCT FROM (cap.asset_id IS NULL) THEN
   RAISE EXCEPTION 'asset_transition' USING ERRCODE='23514';
 END IF;
 IF p_action='capitalize' THEN
   SELECT * INTO policy FROM private.effective_institutional_policy('assets.lifecycle',asset.acquisition_date);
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

CREATE OR REPLACE FUNCTION private.decide_asset_lifecycle(p_asset uuid,p_request uuid,p_decision text,p_reference text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 job private.asset_lifecycle_requests%ROWTYPE;
 asset public.fixed_assets%ROWTYPE;
 cap private.asset_capitalizations%ROWTYPE;
 options jsonb;
 start_month date;
 previous_custody jsonb;
 resulting_custody jsonb;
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
     previous_custody:=jsonb_build_object('location',asset.location,'custodian',asset.custodian_name);
     UPDATE public.fixed_assets
     SET location=CASE WHEN job.payload->'clear_location'='true'::jsonb THEN NULL
                       ELSE COALESCE(job.payload->>'location',asset.location) END,
       custodian_name=CASE WHEN job.payload->'clear_custodian'='true'::jsonb THEN NULL
                           ELSE COALESCE(job.payload->>'custodian',asset.custodian_name) END,
       approved_change_id=job.id
     WHERE id=p_asset
     RETURNING jsonb_build_object('location',location,'custodian',custodian_name) INTO resulting_custody;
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
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,old_values,new_values)
 VALUES(actor,job.action||'_'||p_decision,'assets','fixed_assets',p_asset,'Decided a fixed asset lifecycle request.',previous_custody,
   jsonb_build_object('request_id',job.id,'policy_id',job.policy_id,'reference',btrim(p_reference),'event_date',job.event_date)
     || COALESCE(resulting_custody,'{}'::jsonb));
 RETURN job.id;
END
$$;
