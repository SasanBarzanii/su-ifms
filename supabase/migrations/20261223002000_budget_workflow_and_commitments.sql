INSERT INTO public.permissions(module, action, description) VALUES
 ('budget','approve','Decide budget allocation, revision, transfer and close requests'),
 ('budget','approve_high','Decide budget requests at the higher configured approval level')
ON CONFLICT (module, action) DO NOTHING;

CREATE TABLE private.budget_allocations (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 fiscal_year int NOT NULL CHECK (fiscal_year BETWEEN 1 AND 9998),
 account_id uuid NOT NULL REFERENCES public.chart_of_accounts(id),
 unit_id uuid REFERENCES public.organizational_units(id),
 currency varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
 allocated numeric(20,2) NOT NULL DEFAULT 0,
 reserved numeric(20,2) NOT NULL DEFAULT 0 CHECK (reserved >= 0),
 committed numeric(20,2) NOT NULL DEFAULT 0 CHECK (committed >= 0),
 spent numeric(20,2) NOT NULL DEFAULT 0 CHECK (spent >= 0),
 revision int NOT NULL DEFAULT 0,
 closed boolean NOT NULL DEFAULT false,
 CHECK (allocated >= 0),
 UNIQUE NULLS NOT DISTINCT (fiscal_year, account_id, unit_id, currency)
);
CREATE TABLE private.budget_requests (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 action text NOT NULL CHECK (action IN ('allocate','revise','transfer','close')),
 allocation_id uuid NOT NULL REFERENCES private.budget_allocations(id),
 destination_id uuid REFERENCES private.budget_allocations(id),
 revision int NOT NULL,
 destination_revision int,
 amount numeric(20,2),
 effective_date date NOT NULL,
 reference text NOT NULL CHECK (length(btrim(reference)) BETWEEN 1 AND 200),
 request_id uuid NOT NULL,
 policy_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id),
 approval_action text NOT NULL CHECK (approval_action IN ('approve','approve_high')),
 created_by uuid NOT NULL REFERENCES auth.users(id),
 created_at timestamptz NOT NULL DEFAULT now(),
 decision text CHECK (decision IN ('approved','rejected')),
 decided_by uuid REFERENCES auth.users(id),
 decided_at timestamptz,
 decision_reference text,
 CHECK (decided_by IS NULL OR created_by <> decided_by),
 UNIQUE (created_by, request_id)
);
CREATE INDEX budget_requests_allocation_idx ON private.budget_requests(allocation_id,created_at DESC);

CREATE TABLE private.budget_source_events (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 allocation_id uuid NOT NULL REFERENCES private.budget_allocations(id),
 source_type text NOT NULL,
 source_id uuid NOT NULL,
 action text NOT NULL CHECK (action IN ('reserve','commit','release_reservation','release_commitment','spend','spend_direct')),
 amount numeric(20,2) NOT NULL CHECK (amount > 0),
 event_date date NOT NULL,
 policy_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id),
 parent_event_id uuid REFERENCES private.budget_source_events(id),
 created_by uuid NOT NULL REFERENCES auth.users(id),
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE (source_type,source_id,action)
);
CREATE INDEX budget_source_events_parent_idx ON private.budget_source_events(parent_event_id);
CREATE INDEX budget_source_events_allocation_idx ON private.budget_source_events(allocation_id,event_date,id);

ALTER TABLE private.budget_allocations ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.budget_allocations FORCE ROW LEVEL SECURITY;
ALTER TABLE private.budget_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.budget_requests FORCE ROW LEVEL SECURITY;
ALTER TABLE private.budget_source_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.budget_source_events FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.budget_allocations, private.budget_requests, private.budget_source_events
FROM PUBLIC, anon, authenticated, service_role;

CREATE FUNCTION private.budget_policy(p_date date)
RETURNS public.institutional_policy_settings LANGUAGE sql STABLE SET search_path = '' AS $$
 SELECT s FROM public.institutional_policy_settings s
 WHERE s.setting_key = 'budget.options' AND s.value_type = 'json' AND s.approved_at IS NOT NULL
   AND s.status IN ('active','superseded')
   AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

CREATE FUNCTION private.validate_budget_workflow_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE options jsonb; currency jsonb;
BEGIN
 options := NEW.value_text::jsonb;
 IF NEW.value_type <> 'json'
    OR COALESCE(options->>'fiscal_start_month','') !~ '^([1-9]|1[0-2])$'
    OR COALESCE(options->>'allocation_scope','') NOT IN ('account','account_unit')
    OR COALESCE(options->>'procurement_control','') NOT IN ('required','disabled')
    OR COALESCE(options->>'expense_control','') NOT IN ('required','disabled')
    OR jsonb_typeof(options->'allow_transfers') IS DISTINCT FROM 'boolean'
    OR jsonb_typeof(options->'allow_cross_unit_transfers') IS DISTINCT FROM 'boolean'
    OR jsonb_typeof(options->'allow_carry_forward') IS DISTINCT FROM 'boolean'
    OR jsonb_typeof(options->'enforce_spending_limit') IS DISTINCT FROM 'boolean'
    OR jsonb_typeof(options->'currencies') IS DISTINCT FROM 'object'
    OR options->'currencies' = '{}'::jsonb THEN
   RAISE EXCEPTION 'budget_policy_required' USING ERRCODE = '23514';
 END IF;
 FOR currency IN SELECT value FROM jsonb_each(options->'currencies') LOOP
   IF jsonb_typeof(currency) <> 'object' OR NOT currency ? 'high_approval_from'
      OR (currency->'high_approval_from' <> 'null'::jsonb
       AND (COALESCE(currency->>'high_approval_from','') !~ '^[0-9]{1,18}([.][0-9]{1,2})?$'
            OR (currency->>'high_approval_from')::numeric <= 0)) THEN
     RAISE EXCEPTION 'budget_policy_required' USING ERRCODE = '23514';
   END IF;
 END LOOP;
 IF EXISTS (SELECT 1 FROM jsonb_object_keys(options->'currencies') code
             WHERE NOT EXISTS (SELECT 1 FROM public.currencies c WHERE c.currency_code = code))
    OR (options->>'allow_carry_forward'='true' AND options->>'allow_transfers'<>'true') THEN
   RAISE EXCEPTION 'budget_policy_required' USING ERRCODE = '23514';
 END IF;
 RETURN NEW;
END
$$;
CREATE TRIGGER validate_budget_workflow_policy BEFORE INSERT OR UPDATE OF status ON public.institutional_policy_settings
FOR EACH ROW WHEN (NEW.setting_key = 'budget.options' AND NEW.status = 'active')
EXECUTE FUNCTION private.validate_budget_workflow_policy();

CREATE FUNCTION private.budget_get_allocation(p_year int, p_account uuid, p_unit uuid, p_currency text, p_options jsonb)
RETURNS uuid LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE result uuid;
BEGIN
 IF NOT EXISTS (SELECT 1 FROM public.chart_of_accounts WHERE id=p_account AND is_active AND is_postable)
    OR NOT COALESCE((p_options->'currencies') ? p_currency,false)
    OR NOT COALESCE((p_options->>'allocation_scope'='account' AND p_unit IS NULL)
      OR (p_options->>'allocation_scope'='account_unit' AND p_unit IS NOT NULL
        AND EXISTS (SELECT 1 FROM public.organizational_unit_versions WHERE organizational_unit_id=p_unit)),false) THEN
   RAISE EXCEPTION 'budget_dimensions' USING ERRCODE = '23514';
 END IF;
 INSERT INTO private.budget_allocations(fiscal_year,account_id,unit_id,currency)
 VALUES(p_year,p_account,p_unit,p_currency) ON CONFLICT DO NOTHING;
 SELECT id INTO result FROM private.budget_allocations
 WHERE fiscal_year=p_year AND account_id=p_account AND unit_id IS NOT DISTINCT FROM p_unit AND currency=p_currency;
 RETURN result;
END
$$;

CREATE FUNCTION private.submit_budget_request(p_input jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
 actor uuid := auth.uid();
 operation text := p_input->>'action';
 event_date date := (p_input->>'effective_date')::date;
 policy public.institutional_policy_settings%ROWTYPE;
 options jsonb;
 item private.budget_allocations%ROWTYPE;
 target private.budget_allocations%ROWTYPE;
 existing private.budget_requests%ROWTYPE;
 request_token uuid := (p_input->>'request_id')::uuid;
 item_id uuid := (p_input->>'allocation_id')::uuid;
 target_id uuid := (p_input->>'destination_id')::uuid;
 amount numeric := (p_input->>'amount')::numeric;
 threshold numeric;
 approval_action text := 'approve';
 result uuid;
BEGIN
 IF actor IS NULL OR NOT public.has_permission('budget','edit') THEN
   RAISE EXCEPTION 'budget_forbidden' USING ERRCODE='42501';
 END IF;
 IF COALESCE(operation,'') NOT IN ('allocate','revise','transfer','close') OR request_token IS NULL
    OR NULLIF(btrim(p_input->>'reference'),'') IS NULL OR length(p_input->>'reference') > 200
    OR event_date IS NULL OR event_date > CURRENT_DATE
    OR (operation <> 'close' AND (amount IS NULL OR amount NOT BETWEEN 0 AND 999999999999999999.99 OR trunc(amount,2) <> amount))
    OR (operation = 'transfer' AND amount <= 0) OR (operation = 'close' AND amount IS NOT NULL) THEN
   RAISE EXCEPTION 'budget_invalid' USING ERRCODE='22023';
 END IF;

 PERFORM pg_advisory_xact_lock(hashtextextended(actor::text || ':' || request_token::text,0));
 SELECT * INTO existing FROM private.budget_requests r WHERE r.created_by=actor AND r.request_id=request_token;
 IF FOUND THEN
   IF existing.action IS DISTINCT FROM operation OR existing.effective_date IS DISTINCT FROM event_date
      OR existing.amount IS DISTINCT FROM amount OR existing.destination_id IS DISTINCT FROM target_id
      OR existing.reference IS DISTINCT FROM btrim(p_input->>'reference')
      OR (operation <> 'allocate' AND existing.allocation_id IS DISTINCT FROM item_id)
      OR (operation = 'allocate' AND NOT EXISTS (
       SELECT 1 FROM private.budget_allocations b WHERE b.id=existing.allocation_id
        AND b.fiscal_year=(p_input->>'fiscal_year')::int AND b.account_id=(p_input->>'account_id')::uuid
        AND b.unit_id IS NOT DISTINCT FROM (p_input->>'unit_id')::uuid AND b.currency=p_input->>'currency')) THEN
     RAISE EXCEPTION 'budget_request_conflict' USING ERRCODE='23505';
   END IF;
   RETURN existing.id;
 END IF;
 policy := private.budget_policy(event_date);
 options := policy.value_text::jsonb;
 IF policy.id IS NULL OR COALESCE(options->>'fiscal_start_month','') !~ '^([1-9]|1[0-2])$' THEN
   RAISE EXCEPTION 'budget_policy_required' USING ERRCODE='23514';
 END IF;
 IF operation = 'allocate' THEN
   item_id := private.budget_get_allocation((p_input->>'fiscal_year')::int,(p_input->>'account_id')::uuid,
     (p_input->>'unit_id')::uuid,p_input->>'currency',options);
 END IF;
 SELECT * INTO item FROM private.budget_allocations WHERE id=item_id;
 IF item.id IS NULL OR item.closed OR (item.revision=0) IS DISTINCT FROM (operation='allocate')
    OR NOT COALESCE((options->'currencies') ? item.currency,false)
    OR (operation <> 'transfer' AND target_id IS NOT NULL) THEN
   RAISE EXCEPTION 'budget_allocation_unavailable' USING ERRCODE='23514';
 END IF;
 IF operation = 'transfer' THEN
   SELECT * INTO target FROM private.budget_allocations WHERE id=target_id;
   IF target.id IS NULL OR target.id=item.id OR target.closed OR target.revision=0 OR target.currency<>item.currency
      OR options->>'allow_transfers' IS DISTINCT FROM 'true'
      OR (target.unit_id IS DISTINCT FROM item.unit_id AND options->>'allow_cross_unit_transfers' IS DISTINCT FROM 'true')
      OR (target.fiscal_year<>item.fiscal_year AND
        (target.fiscal_year<>item.fiscal_year+1 OR options->>'allow_carry_forward' IS DISTINCT FROM 'true'
         OR event_date < make_date(item.fiscal_year+1,(options->>'fiscal_start_month')::int,1))) THEN
     RAISE EXCEPTION 'budget_transfer_unavailable' USING ERRCODE='23514';
   END IF;
 END IF;
 IF operation='close' AND event_date < make_date(item.fiscal_year+1,(options->>'fiscal_start_month')::int,1) THEN
   RAISE EXCEPTION 'budget_close_too_early' USING ERRCODE='23514';
 END IF;
 threshold := (options->'currencies'->item.currency->>'high_approval_from')::numeric;
 IF threshold IS NOT NULL AND (CASE operation WHEN 'revise' THEN abs(amount-item.allocated)
   WHEN 'close' THEN item.allocated ELSE amount END) >= threshold THEN
   approval_action := 'approve_high';
 END IF;
 INSERT INTO private.budget_requests(action,allocation_id,destination_id,revision,destination_revision,amount,
   effective_date,reference,request_id,policy_id,approval_action,created_by)
 VALUES(operation,item.id,target.id,item.revision,target.revision,amount,event_date,btrim(p_input->>'reference'),
   request_token,policy.id,approval_action,actor) RETURNING id INTO result;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,'submit_budget_request','budget','budget_requests',result,'Submitted a budget request.',
   jsonb_build_object('action',operation,'allocation_id',item.id,'policy_id',policy.id));
 RETURN result;
END;
$$;

CREATE FUNCTION private.decide_budget_request(p_id uuid,p_decision text,p_reference text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
 actor uuid := auth.uid();
 job private.budget_requests%ROWTYPE;
 item private.budget_allocations%ROWTYPE;
 target private.budget_allocations%ROWTYPE;
 options jsonb;
 new_amount numeric;
BEGIN
 IF actor IS NULL OR NOT (public.has_permission('budget','approve') OR public.has_permission('budget','approve_high')) THEN
   RAISE EXCEPTION 'budget_forbidden' USING ERRCODE='42501';
 END IF;
 IF COALESCE(p_decision,'') NOT IN ('approved','rejected')
    OR NULLIF(btrim(p_reference),'') IS NULL OR length(p_reference)>200 THEN
   RAISE EXCEPTION 'budget_invalid' USING ERRCODE='22023';
 END IF;
 SELECT * INTO job FROM private.budget_requests WHERE id=p_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'budget_allocation_unavailable' USING ERRCODE='P0002'; END IF;
 IF job.created_by=actor OR NOT public.has_permission('budget',job.approval_action) THEN
   RAISE EXCEPTION 'budget_independent_decision' USING ERRCODE='42501';
 END IF;
 IF job.decision IS NOT NULL THEN
   IF job.decision=p_decision AND job.decided_by=actor AND job.decision_reference=btrim(p_reference) THEN RETURN p_id; END IF;
   RAISE EXCEPTION 'budget_request_conflict' USING ERRCODE='23505';
 END IF;
 IF p_decision='approved' THEN
   PERFORM 1 FROM private.budget_allocations WHERE id IN (job.allocation_id,job.destination_id) ORDER BY id FOR UPDATE;
   SELECT * INTO item FROM private.budget_allocations WHERE id=job.allocation_id;
   SELECT * INTO target FROM private.budget_allocations WHERE id=job.destination_id;
   SELECT s.value_text::jsonb INTO options FROM public.institutional_policy_settings s
    WHERE s.id=job.policy_id AND s.status IN ('active','superseded');
   IF options IS NULL OR item.closed OR item.revision<>job.revision
      OR target.revision IS DISTINCT FROM job.destination_revision OR COALESCE(target.closed,false) THEN
     RAISE EXCEPTION 'budget_request_conflict' USING ERRCODE='23505';
   END IF;
   new_amount := CASE job.action WHEN 'transfer' THEN item.allocated-job.amount
     WHEN 'close' THEN item.allocated ELSE job.amount END;
   IF new_amount < 0 OR (job.action='close' AND item.reserved+item.committed>0)
      OR (options->>'enforce_spending_limit'='true' AND new_amount<item.reserved+item.committed+item.spent) THEN
     RAISE EXCEPTION 'budget_funds' USING ERRCODE='23514';
   END IF;
   UPDATE private.budget_allocations SET allocated=new_amount,revision=revision+1,closed=job.action='close' WHERE id=item.id;
   IF job.action='transfer' THEN
     UPDATE private.budget_allocations SET allocated=allocated+job.amount,revision=revision+1 WHERE id=target.id;
   END IF;
 END IF;
 UPDATE private.budget_requests SET decision=p_decision,decided_by=actor,decided_at=now(),decision_reference=btrim(p_reference)
 WHERE id=p_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,p_decision,'budget','budget_requests',p_id,'Decided a budget request.',
    jsonb_build_object('allocation_id',job.allocation_id,'destination_id',job.destination_id,'policy_id',job.policy_id,
      'reference',btrim(p_reference)));
 RETURN p_id;
END;
$$;

-- Called only inside a source transaction with the originating module's authorization.
CREATE FUNCTION private.record_budget_source_event(p_type text,p_id uuid,p_action text,p_allocation uuid,p_parent uuid,
 p_currency text,p_amount numeric,p_date date)
RETURNS uuid LANGUAGE plpgsql SET search_path = '' AS $$
DECLARE
 actor uuid := auth.uid();
 existing private.budget_source_events%ROWTYPE;
 parent private.budget_source_events%ROWTYPE;
 allocation private.budget_allocations%ROWTYPE;
 policy public.institutional_policy_settings%ROWTYPE;
 options jsonb;
 mode text;
 fiscal_start int;
 result uuid;
BEGIN
 IF actor IS NULL OR p_type NOT IN ('purchase_order','expense') OR p_id IS NULL OR p_date IS NULL
    OR p_amount IS NULL OR p_amount<=0 OR p_amount>=1000000000000000000 OR p_amount<>trunc(p_amount,2)
    OR p_action NOT IN ('reserve','commit','release_reservation','release_commitment','spend','spend_direct') THEN
   RAISE EXCEPTION 'budget_invalid' USING ERRCODE='22023';
 END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('budget:'||p_type||':'||p_id::text||':'||p_action,0));
 SELECT * INTO existing FROM private.budget_source_events WHERE source_type=p_type AND source_id=p_id AND action=p_action;
 IF FOUND THEN
   IF existing.allocation_id<>p_allocation OR existing.amount<>p_amount
       OR existing.parent_event_id IS DISTINCT FROM p_parent OR existing.event_date<>p_date THEN
     RAISE EXCEPTION 'budget_request_conflict' USING ERRCODE='23505';
   END IF;
   RETURN existing.id;
 END IF;
 IF p_action IN ('reserve','spend_direct') THEN
   policy := private.budget_policy(p_date);
 ELSE
   SELECT * INTO parent FROM private.budget_source_events WHERE id=p_parent;
   SELECT * INTO policy FROM public.institutional_policy_settings WHERE id=parent.policy_id;
 END IF;
 options := policy.value_text::jsonb;
 mode := options->>(CASE p_type WHEN 'purchase_order' THEN 'procurement_control' ELSE 'expense_control' END);
 IF mode='disabled' AND p_allocation IS NULL AND p_parent IS NULL AND p_action IN ('reserve','spend_direct') THEN RETURN NULL; END IF;
 IF mode NOT IN ('required','disabled') OR mode IS NULL OR policy.approved_at IS NULL
    OR NOT COALESCE((options->'currencies') ? p_currency,false) THEN
   RAISE EXCEPTION 'budget_policy_required' USING ERRCODE='23514';
 END IF;
 SELECT * INTO allocation FROM private.budget_allocations WHERE id=p_allocation FOR UPDATE;
 IF allocation.id IS NULL OR allocation.closed OR allocation.revision=0 OR allocation.currency<>p_currency THEN
   RAISE EXCEPTION 'budget_allocation_unavailable' USING ERRCODE='23514';
 END IF;
 fiscal_start := (options->>'fiscal_start_month')::int;
 IF p_action IN ('reserve','spend_direct') THEN
   IF p_parent IS NOT NULL OR p_date < make_date(allocation.fiscal_year,fiscal_start,1)
      OR p_date >= make_date(allocation.fiscal_year+1,fiscal_start,1) THEN
     RAISE EXCEPTION 'budget_dimensions' USING ERRCODE='23514';
   END IF;
   IF options->>'enforce_spending_limit'='true'
      AND allocation.allocated-allocation.reserved-allocation.committed-allocation.spent < p_amount THEN
     RAISE EXCEPTION 'budget_funds' USING ERRCODE='23514';
   END IF;
 ELSE
   IF parent.id IS NULL OR parent.allocation_id<>allocation.id OR p_date<parent.event_date
      OR parent.action IS DISTINCT FROM (CASE WHEN p_action IN ('commit','release_reservation') THEN 'reserve' ELSE 'commit' END)
      OR COALESCE((SELECT sum(amount) FROM private.budget_source_events WHERE parent_event_id=parent.id),0)+p_amount>parent.amount THEN
     RAISE EXCEPTION 'budget_funds' USING ERRCODE='23514';
   END IF;
 END IF;
 UPDATE private.budget_allocations SET
   reserved=reserved+CASE p_action WHEN 'reserve' THEN p_amount WHEN 'commit' THEN -p_amount WHEN 'release_reservation' THEN -p_amount ELSE 0 END,
   committed=committed+CASE p_action WHEN 'commit' THEN p_amount WHEN 'release_commitment' THEN -p_amount WHEN 'spend' THEN -p_amount ELSE 0 END,
   spent=spent+CASE WHEN p_action IN ('spend','spend_direct') THEN p_amount ELSE 0 END
 WHERE id=allocation.id;
 INSERT INTO private.budget_source_events(allocation_id,source_type,source_id,action,amount,event_date,policy_id,parent_event_id,created_by)
 VALUES(allocation.id,p_type,p_id,p_action,p_amount,p_date,policy.id,p_parent,actor) RETURNING id INTO result;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,p_action,'budget','budget_source_events',result,'Recorded budget use from a financial source.',
   jsonb_build_object('source_type',p_type,'source_id',p_id,'allocation_id',allocation.id,
     'amount',p_amount::text,'currency',p_currency,'policy_id',policy.id));
 RETURN result;
END;
$$;

CREATE FUNCTION private.read_budget_workflow(p_year int,p_offset int)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('budget','view') THEN
   RAISE EXCEPTION 'budget_forbidden' USING ERRCODE='42501';
 END IF;
 IF p_year IS NULL OR p_year NOT BETWEEN 1 AND 9998 OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 100000 THEN
   RAISE EXCEPTION 'budget_invalid' USING ERRCODE='22023';
 END IF;
 RETURN jsonb_build_object(
   'actor',auth.uid(),
   'currency_options',COALESCE((SELECT jsonb_agg(c) FROM jsonb_object_keys(
     CASE WHEN jsonb_typeof((private.budget_policy(CURRENT_DATE)).value_text::jsonb->'currencies')='object'
       THEN (private.budget_policy(CURRENT_DATE)).value_text::jsonb->'currencies' ELSE '{}'::jsonb END) c),'[]'::jsonb),
   'units',COALESCE((SELECT jsonb_agg(to_jsonb(u)) FROM (
     SELECT DISTINCT ON (organizational_unit_id) organizational_unit_id AS id,unit_name AS name
     FROM public.organizational_unit_versions ORDER BY organizational_unit_id,recorded_at DESC,id LIMIT 1000
   ) u),'[]'::jsonb),
   'allocations',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
     SELECT b.id,b.fiscal_year,b.account_id,a.account_code,a.account_name,a.account_name_ku,a.account_name_ar,
       b.unit_id,b.currency,b.allocated::text,b.reserved::text,b.committed::text,b.spent::text,
       (b.allocated-b.reserved-b.committed-b.spent)::text AS available,b.closed
     FROM private.budget_allocations b JOIN public.chart_of_accounts a ON a.id=b.account_id
     WHERE b.fiscal_year=p_year AND b.revision>0 ORDER BY a.account_code,b.currency,b.id LIMIT 51 OFFSET p_offset
   ) x),'[]'::jsonb),
   'requests',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
     SELECT r.id,r.action,r.amount::text,r.reference,r.effective_date,r.approval_action,r.decision,r.decision_reference,
       r.created_by,r.decided_by,r.decided_at,s.version AS policy_version,a.account_code,b.currency
     FROM private.budget_requests r JOIN private.budget_allocations b ON b.id=r.allocation_id
     JOIN public.chart_of_accounts a ON a.id=b.account_id JOIN public.institutional_policy_settings s ON s.id=r.policy_id
     WHERE b.fiscal_year=p_year ORDER BY r.created_at DESC,r.id LIMIT 51 OFFSET p_offset
   ) x),'[]'::jsonb),
   'events',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
     SELECT e.id,e.action,e.event_date,e.source_type,e.source_id,e.amount::text,b.currency,a.account_code,s.version AS policy_version
     FROM private.budget_source_events e JOIN private.budget_allocations b ON b.id=e.allocation_id
     JOIN public.chart_of_accounts a ON a.id=b.account_id JOIN public.institutional_policy_settings s ON s.id=e.policy_id
     WHERE b.fiscal_year=p_year ORDER BY e.created_at DESC,e.id LIMIT 51 OFFSET p_offset
   ) x),'[]'::jsonb)
 );
END;
$$;

CREATE FUNCTION public.submit_budget_request(p_input jsonb) RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path = '' AS $$
 SELECT private.submit_budget_request(p_input)
$$;
CREATE FUNCTION public.decide_budget_request(p_id uuid,p_decision text,p_reference text)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path = '' AS $$
 SELECT private.decide_budget_request(p_id,p_decision,p_reference)
$$;
CREATE FUNCTION public.read_budget_workflow(p_year int,p_offset int DEFAULT 0)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path = '' AS $$
 SELECT private.read_budget_workflow(p_year,p_offset)
$$;

REVOKE ALL ON FUNCTION private.budget_policy(date),private.validate_budget_workflow_policy(),
 private.budget_get_allocation(int,uuid,uuid,text,jsonb),private.record_budget_source_event(text,uuid,text,uuid,uuid,text,numeric,date)
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.submit_budget_request(jsonb),public.submit_budget_request(jsonb),
 private.decide_budget_request(uuid,text,text),public.decide_budget_request(uuid,text,text),
 private.read_budget_workflow(int,int),public.read_budget_workflow(int,int) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.submit_budget_request(jsonb),public.submit_budget_request(jsonb),
 private.decide_budget_request(uuid,text,text),public.decide_budget_request(uuid,text,text),
 private.read_budget_workflow(int,int),public.read_budget_workflow(int,int) TO authenticated;
