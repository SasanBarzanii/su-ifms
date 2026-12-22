INSERT INTO public.permissions(module,action,description) VALUES
 ('purchase_requisitions','view_own','View purchase requisitions created by the current user'),
 ('purchase_requisitions','create','Submit an internal purchasing requisition'),
 ('purchase_requisitions','review','View and independently decide internal purchasing requisitions')
ON CONFLICT (module,action) DO NOTHING;

CREATE TABLE private.purchase_requisitions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 reference text NOT NULL CHECK (length(btrim(reference)) BETWEEN 1 AND 120),
 unit_id uuid REFERENCES public.organizational_units(id),
 category text NOT NULL,
 currency varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
 needed_on date NOT NULL,
 submitted_on date NOT NULL DEFAULT CURRENT_DATE,
 lines jsonb NOT NULL,
 evidence text,
 justification text NOT NULL,
 policy_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id),
 options_policy_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id),
 created_by uuid NOT NULL REFERENCES auth.users(id),
 request_id uuid NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now(),
 decision text CHECK (decision IN ('approved','rejected')),
 decision_reference text,
 decided_by uuid REFERENCES auth.users(id),
 decided_at timestamptz,
 CHECK (decided_by IS NULL OR decided_by<>created_by),
 UNIQUE(created_by,request_id),
 UNIQUE(created_by,reference)
);
CREATE INDEX purchase_requisitions_created_idx ON private.purchase_requisitions(created_at DESC,id);
CREATE TABLE private.purchase_order_requisitions (
 purchase_order_id uuid PRIMARY KEY REFERENCES public.purchase_orders(id),
 requisition_id uuid NOT NULL UNIQUE REFERENCES private.purchase_requisitions(id),
 linked_by uuid NOT NULL REFERENCES auth.users(id),
 linked_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE private.purchase_requisitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_requisitions FORCE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_order_requisitions ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.purchase_order_requisitions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.purchase_requisitions,private.purchase_order_requisitions FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.validate_requisition_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE config jsonb;
BEGIN
 config:=NEW.value_text::jsonb;
 IF NEW.value_type<>'json' OR COALESCE(config->>'quantity_scale','') !~ '^[0-6]$'
   OR jsonb_typeof(config->'require_unit') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(config->'require_evidence') IS DISTINCT FROM 'boolean'
   OR jsonb_typeof(config->'required_categories') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION 'requisition_policy_required' USING ERRCODE='23514';
 END IF;
 IF EXISTS (SELECT 1 FROM jsonb_array_elements(config->'required_categories') c
    WHERE jsonb_typeof(c)<>'string' OR length(btrim(c #>> '{}')) NOT BETWEEN 1 AND 100) THEN
   RAISE EXCEPTION 'requisition_policy_required' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END
$$;
CREATE TRIGGER validate_requisition_policy BEFORE INSERT OR UPDATE OF status ON public.institutional_policy_settings
FOR EACH ROW WHEN (NEW.setting_key='procurement.requisitions' AND NEW.status='active')
EXECUTE FUNCTION private.validate_requisition_policy();

CREATE FUNCTION private.requisition_policy(p_date date,p_key text)
RETURNS public.institutional_policy_settings LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT s FROM public.institutional_policy_settings s
 WHERE s.setting_key=p_key AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
   AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

CREATE FUNCTION private.purchase_requisition_action(p_action text,p_data jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 actor uuid:=auth.uid();
 requisition private.purchase_requisitions%ROWTYPE;
 po public.purchase_orders%ROWTYPE;
 policy public.institutional_policy_settings%ROWTYPE;
 catalogue public.institutional_policy_settings%ROWTYPE;
 config jsonb;
 token uuid;
 result uuid;
 line jsonb;
 lines jsonb:='[]'::jsonb;
 quantity numeric;
 p_reference text:=NULLIF(btrim(p_data->>'reference'),'');
 p_justification text:=NULLIF(btrim(p_data->>'justification'),'');
 p_evidence text:=NULLIF(btrim(p_data->>'evidence'),'');
 on_date date;
 unit uuid;
BEGIN
 IF actor IS NULL THEN RAISE EXCEPTION 'requisition_forbidden' USING ERRCODE='42501'; END IF;
 IF p_action='create' THEN
   IF NOT public.has_permission('purchase_requisitions','create') OR NOT public.has_permission('purchase_requisitions','view_own') THEN
     RAISE EXCEPTION 'requisition_forbidden' USING ERRCODE='42501';
   END IF;
   token:=(p_data->>'request_id')::uuid;
   on_date:=(p_data->>'needed_on')::date;
   unit:=(p_data->>'unit_id')::uuid;
   IF token IS NULL OR on_date IS NULL OR p_reference IS NULL OR length(p_reference)>120
      OR p_justification IS NULL OR length(p_justification)>1000 OR length(p_evidence)>500
      OR jsonb_typeof(p_data->'lines') IS DISTINCT FROM 'array' THEN
     RAISE EXCEPTION 'requisition_invalid' USING ERRCODE='22023';
   END IF;
   IF jsonb_array_length(p_data->'lines') NOT BETWEEN 1 AND 100 THEN RAISE EXCEPTION 'requisition_invalid' USING ERRCODE='22023'; END IF;
   PERFORM pg_advisory_xact_lock(hashtextextended('requisition:'||actor::text||':'||token::text,0));
   SELECT * INTO requisition FROM private.purchase_requisitions r WHERE r.created_by=actor AND r.request_id=token;
   IF requisition.id IS NULL THEN
     policy:=private.requisition_policy(CURRENT_DATE,'procurement.requisitions');
     catalogue:=private.requisition_policy(CURRENT_DATE,'procurement.options');
   ELSE
     SELECT * INTO policy FROM public.institutional_policy_settings WHERE id=requisition.policy_id;
     SELECT * INTO catalogue FROM public.institutional_policy_settings WHERE id=requisition.options_policy_id;
   END IF;
   config:=policy.value_text::jsonb;
   IF policy.id IS NULL OR catalogue.id IS NULL THEN RAISE EXCEPTION 'requisition_policy_required' USING ERRCODE='23514'; END IF;
   FOR line IN SELECT value FROM jsonb_array_elements(p_data->'lines') LOOP
     quantity:=(line->>'quantity')::numeric;
     IF NULLIF(btrim(line->>'description'),'') IS NULL OR length(line->>'description')>300
       OR NULLIF(btrim(line->>'unit'),'') IS NULL OR length(line->>'unit')>60
       OR quantity IS NULL OR quantity NOT BETWEEN 0.000001 AND 99999999999999.999999
       OR quantity<>trunc(quantity,(config->>'quantity_scale')::int) THEN
       RAISE EXCEPTION 'requisition_invalid' USING ERRCODE='22023';
     END IF;
     lines:=lines||jsonb_build_array(jsonb_build_object('description',btrim(line->>'description'),'unit',btrim(line->>'unit'),'quantity',trim_scale(quantity)::text));
   END LOOP;
   IF requisition.id IS NOT NULL THEN
     IF requisition.lines=lines AND requisition.needed_on=on_date AND requisition.reference=p_reference
        AND requisition.justification=p_justification AND requisition.evidence IS NOT DISTINCT FROM p_evidence
        AND requisition.category=p_data->>'category' AND requisition.currency=p_data->>'currency'
        AND requisition.unit_id IS NOT DISTINCT FROM unit THEN RETURN requisition.id; END IF;
     RAISE EXCEPTION 'requisition_conflict' USING ERRCODE='23505';
   END IF;
   IF on_date<CURRENT_DATE OR (config->>'require_unit'='true' AND unit IS NULL)
     OR (unit IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.organizational_unit_versions WHERE organizational_unit_id=unit))
     OR (config->>'require_evidence'='true' AND p_evidence IS NULL)
     OR NOT private.procurement_policy_option_allowed('purchasing_categories',p_data->>'category',CURRENT_DATE)
     OR NOT private.procurement_policy_option_allowed('currencies',p_data->>'currency',CURRENT_DATE) THEN
     RAISE EXCEPTION 'requisition_invalid' USING ERRCODE='23514';
   END IF;
   INSERT INTO private.purchase_requisitions(reference,unit_id,category,currency,needed_on,lines,evidence,
     justification,policy_id,options_policy_id,created_by,request_id)
   VALUES(p_reference,unit,p_data->>'category',p_data->>'currency',on_date,lines,p_evidence,p_justification,policy.id,catalogue.id,actor,token)
   RETURNING id INTO result;
 ELSIF p_action IN ('approved','rejected') THEN
   IF NOT public.has_permission('purchase_requisitions','review') THEN RAISE EXCEPTION 'requisition_forbidden' USING ERRCODE='42501'; END IF;
   IF p_reference IS NULL OR length(p_reference)>160 THEN RAISE EXCEPTION 'requisition_invalid' USING ERRCODE='22023'; END IF;
   SELECT * INTO requisition FROM private.purchase_requisitions WHERE id=(p_data->>'id')::uuid FOR UPDATE;
   IF NOT FOUND THEN RAISE EXCEPTION 'requisition_missing' USING ERRCODE='P0002'; END IF;
   IF requisition.created_by=actor THEN RAISE EXCEPTION 'requisition_independent' USING ERRCODE='42501'; END IF;
   IF requisition.decision IS NOT NULL THEN
     IF requisition.decision=p_action AND requisition.decided_by=actor AND requisition.decision_reference=p_reference THEN RETURN requisition.id; END IF;
     RAISE EXCEPTION 'requisition_conflict' USING ERRCODE='23505';
   END IF;
   UPDATE private.purchase_requisitions SET decision=p_action,decision_reference=p_reference,decided_by=actor,decided_at=now()
   WHERE id=requisition.id;
   result:=requisition.id;
 ELSIF p_action='link' THEN
   IF NOT public.has_permission('procurement','view') OR NOT public.has_permission('procurement','create')
      OR NOT public.has_permission('purchase_requisitions','review') THEN
     RAISE EXCEPTION 'requisition_forbidden' USING ERRCODE='42501';
   END IF;
   SELECT * INTO po FROM public.purchase_orders WHERE id=(p_data->>'order_id')::uuid FOR UPDATE;
   SELECT * INTO requisition FROM private.purchase_requisitions WHERE id=(p_data->>'id')::uuid FOR UPDATE;
   IF requisition.decision IS DISTINCT FROM 'approved' OR po.status IS DISTINCT FROM 'draft' OR po.created_by<>actor
      OR po.currency_code<>requisition.currency OR po.purchasing_category<>requisition.category THEN
     RAISE EXCEPTION 'requisition_incompatible' USING ERRCODE='23514';
   END IF;
   IF EXISTS(SELECT 1 FROM private.purchase_order_requisitions WHERE purchase_order_id=po.id AND requisition_id=requisition.id)
   THEN RETURN requisition.id; END IF;
   INSERT INTO private.purchase_order_requisitions(purchase_order_id,requisition_id,linked_by) VALUES(po.id,requisition.id,actor);
   result:=requisition.id;
 ELSE
   RAISE EXCEPTION 'requisition_invalid' USING ERRCODE='22023';
 END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,p_action,'procurement','purchase_requisitions',result,'Processed a purchase requisition event.',
   jsonb_build_object('policy_id',COALESCE(policy.id,requisition.policy_id),'purchase_order_id',po.id,'reference',p_reference));
 RETURN result;
END
$$;

CREATE FUNCTION private.read_purchase_requisitions(p_offset integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid:=auth.uid(); reviewer boolean:=public.has_permission('purchase_requisitions','review');
BEGIN
 IF actor IS NULL OR NOT (reviewer OR public.has_permission('purchase_requisitions','view_own')) THEN
   RAISE EXCEPTION 'requisition_forbidden' USING ERRCODE='42501';
 END IF;
 IF p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 100000 THEN RAISE EXCEPTION 'requisition_invalid' USING ERRCODE='22023'; END IF;
 RETURN COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
   SELECT r.id,r.reference,r.category,r.currency,r.needed_on,r.justification,r.evidence,r.lines,r.decision,r.decision_reference,
     r.created_by=actor AS mine,s.version AS policy_version,r.unit_id,l.purchase_order_id,p.po_number,
     (SELECT v.unit_name FROM public.organizational_unit_versions v WHERE v.organizational_unit_id=r.unit_id
        ORDER BY v.recorded_at DESC,v.id LIMIT 1) AS unit_name
   FROM private.purchase_requisitions r JOIN public.institutional_policy_settings s ON s.id=r.policy_id
   LEFT JOIN private.purchase_order_requisitions l ON l.requisition_id=r.id
   LEFT JOIN public.purchase_orders p ON p.id=l.purchase_order_id AND public.has_permission('procurement','view')
   WHERE reviewer OR r.created_by=actor ORDER BY r.created_at DESC,r.id LIMIT 51 OFFSET p_offset
 ) x),'[]'::jsonb);
END
$$;

CREATE FUNCTION private.enforce_purchase_order_requisition()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 requisition private.purchase_requisitions%ROWTYPE;
 policy public.institutional_policy_settings%ROWTYPE;
BEGIN
 policy:=private.requisition_policy(NEW.order_date,'procurement.requisitions');
 IF policy.id IS NULL THEN RAISE EXCEPTION 'requisition_policy_required' USING ERRCODE='23514'; END IF;
 SELECT r.* INTO requisition FROM private.purchase_order_requisitions l
 JOIN private.purchase_requisitions r ON r.id=l.requisition_id WHERE l.purchase_order_id=NEW.id;
 IF requisition.id IS NULL THEN
   IF (policy.value_text::jsonb->'required_categories') ? NEW.purchasing_category THEN
     RAISE EXCEPTION 'requisition_required' USING ERRCODE='23514';
   END IF;
   RETURN NEW;
 END IF;
 IF requisition.decision IS DISTINCT FROM 'approved' OR requisition.currency<>NEW.currency_code
    OR requisition.category<>NEW.purchasing_category
    OR EXISTS(
      SELECT 1 FROM private.purchase_order_lines l WHERE l.order_id=NEW.id
      GROUP BY l.description,l.unit HAVING sum(l.quantity) > (
        SELECT COALESCE(sum((x->>'quantity')::numeric),0) FROM jsonb_array_elements(requisition.lines) x
        WHERE x->>'description'=l.description AND x->>'unit'=l.unit)
    ) THEN RAISE EXCEPTION 'requisition_incompatible' USING ERRCODE='23514'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(auth.uid(),'verify_requisition','procurement','purchase_orders',NEW.id,'Verified the approved requisition against purchase order quantities.',
   jsonb_build_object('requisition_id',requisition.id,'policy_id',policy.id));
 RETURN NEW;
END
$$;
CREATE TRIGGER enforce_purchase_order_requisition BEFORE UPDATE OF status ON public.purchase_orders
FOR EACH ROW WHEN (NEW.status='submitted' AND OLD.status='draft') EXECUTE FUNCTION private.enforce_purchase_order_requisition();

CREATE FUNCTION public.purchase_requisition_action(p_action text,p_data jsonb)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.purchase_requisition_action(p_action,p_data)
$$;
CREATE FUNCTION public.read_purchase_requisitions(p_offset integer DEFAULT 0)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT private.read_purchase_requisitions(p_offset)
$$;
REVOKE ALL ON FUNCTION private.validate_requisition_policy(),private.requisition_policy(date,text),private.enforce_purchase_order_requisition()
 FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.purchase_requisition_action(text,jsonb),private.purchase_requisition_action(text,jsonb),
 public.read_purchase_requisitions(integer),private.read_purchase_requisitions(integer) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.purchase_requisition_action(text,jsonb),private.purchase_requisition_action(text,jsonb),
 public.read_purchase_requisitions(integer),private.read_purchase_requisitions(integer) TO authenticated;

CREATE FUNCTION private.purchase_requisition_options()
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE options jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('purchase_requisitions','create') THEN
   RAISE EXCEPTION 'requisition_forbidden' USING ERRCODE='42501';
 END IF;
 options:=private.procurement_policy_options(CURRENT_DATE);
 RETURN jsonb_build_object('categories',COALESCE(options->'purchasing_categories','[]'::jsonb),
   'currencies',COALESCE(options->'currencies','[]'::jsonb),'units',COALESCE((SELECT jsonb_agg(to_jsonb(x)) FROM (
       SELECT DISTINCT ON (organizational_unit_id) organizational_unit_id AS id,unit_name AS name
       FROM public.organizational_unit_versions ORDER BY organizational_unit_id,recorded_at DESC,id LIMIT 1000
   ) x),'[]'::jsonb));
END
$$;
CREATE FUNCTION public.purchase_requisition_options() RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT private.purchase_requisition_options()
$$;
REVOKE ALL ON FUNCTION public.purchase_requisition_options(),private.purchase_requisition_options() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.purchase_requisition_options(),private.purchase_requisition_options() TO authenticated;
