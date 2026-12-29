-- Reserve an authenticated question before any automatic model routing.
-- Preserve the existing manual-scope RPC for already deployed preview clients.
ALTER TABLE private.ai_sib_request_events ADD COLUMN context_resolved boolean NOT NULL DEFAULT true;
CREATE FUNCTION private.ai_sib_claim_request(p_modules text[],p_on_date date,p_profile text,p_auto boolean)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=''
AS $$
DECLARE actor_id uuid:=(SELECT auth.uid()); event_id uuid; m text; c private.ai_sib_capacity_settings%ROWTYPE;
BEGIN
 IF actor_id IS NULL OR NOT public.has_permission('ai_sib','use') THEN RAISE EXCEPTION 'AI assistance is not authorized.' USING ERRCODE='42501'; END IF;
 IF p_on_date IS NULL OR p_modules IS NULL OR p_auto IS NULL OR
  (p_auto AND cardinality(p_modules)<>0) OR (NOT p_auto AND cardinality(p_modules) NOT BETWEEN 1 AND 3) OR
  cardinality(p_modules)<>(SELECT count(DISTINCT x) FROM unnest(p_modules) x) THEN
  RAISE EXCEPTION 'Invalid AI assistance scope.' USING ERRCODE='22023';
 END IF;
 FOREACH m IN ARRAY p_modules LOOP
  IF NOT private.ai_sib_module_allowed(m) THEN RAISE EXCEPTION 'AI module access is not authorized.' USING ERRCODE='42501'; END IF;
 END LOOP;
 IF p_auto AND NOT EXISTS(SELECT 1 FROM unnest(ARRAY['dashboard','ledger','journals','periods','accounts','currencies','students','tuition','grants','hr','attendance','payroll','procurement','expenses','budget','assets','reports','audit','settings']) AS candidate(id) WHERE private.ai_sib_module_allowed(candidate.id)) THEN
  RAISE EXCEPTION 'No authorized AI module.' USING ERRCODE='42501';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ai_sib_request_limit',0));
 SELECT * INTO c FROM private.ai_sib_capacity_settings WHERE singleton AND profile=p_profile;
 IF NOT FOUND THEN RAISE EXCEPTION 'AI hosting capacity is not configured.' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM private.ai_sib_request_events WHERE actor=actor_id AND requested_at>pg_catalog.clock_timestamp()-pg_catalog.make_interval(secs=>c.user_spacing_seconds))
 OR (SELECT count(*) FROM private.ai_sib_request_events WHERE actor=actor_id AND requested_at>pg_catalog.clock_timestamp()-interval '1 hour')>=c.user_requests_hour
 OR (SELECT count(*) FROM private.ai_sib_request_events WHERE requested_at>pg_catalog.clock_timestamp()-interval '1 minute')>=c.shared_requests_minute
 OR (SELECT count(*) FROM private.ai_sib_request_events WHERE requested_at>pg_catalog.clock_timestamp()-interval '24 hours')>=c.shared_requests_day THEN
  RAISE EXCEPTION 'AI assistance pilot limit reached.' USING ERRCODE='P0001';
 END IF;
 INSERT INTO private.ai_sib_request_events(actor,modules,effective_date,context_resolved) VALUES(actor_id,p_modules,p_on_date,NOT p_auto) RETURNING id INTO event_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor_id,'assistant_request','ai_sib','ai_sib_request_events',event_id,
  'Authorized AI-S.I.B question requested. No transaction or policy was changed.',
  jsonb_build_object('modules',p_modules,'effective_date',p_on_date,'automatic_context',p_auto));
 RETURN event_id;
END $$;
ALTER FUNCTION private.ai_sib_claim_request(text[],date,text,boolean) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.ai_sib_claim_request(text[],date,text,boolean) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.ai_sib_reserve(p_modules text[],p_on_date date,p_profile text)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $$ SELECT private.ai_sib_claim_request(p_modules,p_on_date,p_profile,false) $$;

CREATE FUNCTION private.ai_sib_begin_auto(p_on_date date,p_profile text)
RETURNS uuid LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $$ SELECT private.ai_sib_claim_request(ARRAY[]::text[],p_on_date,p_profile,true) $$;
ALTER FUNCTION private.ai_sib_begin_auto(date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.ai_sib_begin_auto(date,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.ai_sib_begin_auto(date,text) TO authenticated;
CREATE FUNCTION public.ai_sib_begin_auto(p_on_date date,p_profile text)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path=''
AS $$ SELECT private.ai_sib_begin_auto(p_on_date,p_profile) $$;
REVOKE ALL ON FUNCTION public.ai_sib_begin_auto(date,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.ai_sib_begin_auto(date,text) TO authenticated;

CREATE FUNCTION private.ai_sib_record_route(p_request_id uuid,p_modules text[],p_on_date date)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE actor_id uuid:=(SELECT auth.uid()); m text; resolved_id uuid;
BEGIN
 IF actor_id IS NULL OR NOT public.has_permission('ai_sib','use') THEN RAISE EXCEPTION 'AI assistance is not authorized.' USING ERRCODE='42501'; END IF;
 IF p_on_date IS NULL OR p_request_id IS NULL OR p_modules IS NULL OR cardinality(p_modules) NOT BETWEEN 0 AND 3
 OR cardinality(p_modules)<>(SELECT count(DISTINCT x) FROM unnest(p_modules) x) THEN
  RAISE EXCEPTION 'Invalid selected AI context.' USING ERRCODE='22023';
 END IF;
 FOREACH m IN ARRAY p_modules LOOP
  IF NOT private.ai_sib_module_allowed(m) THEN RAISE EXCEPTION 'AI module access is not authorized.' USING ERRCODE='42501'; END IF;
 END LOOP;
 UPDATE private.ai_sib_request_events SET modules=p_modules,effective_date=p_on_date,context_resolved=true
 WHERE id=p_request_id AND actor=actor_id AND NOT context_resolved
 AND requested_at>pg_catalog.clock_timestamp()-interval '5 minutes' RETURNING id INTO resolved_id;
 IF resolved_id IS NULL THEN RAISE EXCEPTION 'AI question scope is not available.' USING ERRCODE='42501'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor_id,'assistant_context_resolved','ai_sib','ai_sib_request_events',resolved_id,
  'AI-S.I.B resolved an authorized read-only context. No transaction or policy was changed.',
  jsonb_build_object('modules',p_modules,'effective_date',p_on_date));
 RETURN true;
END $$;
ALTER FUNCTION private.ai_sib_record_route(uuid,text[],date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.ai_sib_record_route(uuid,text[],date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.ai_sib_record_route(uuid,text[],date) TO authenticated;
CREATE FUNCTION public.ai_sib_record_route(p_request_id uuid,p_modules text[],p_on_date date)
RETURNS boolean LANGUAGE sql SECURITY INVOKER SET search_path=''
AS $$ SELECT private.ai_sib_record_route(p_request_id,p_modules,p_on_date) $$;
REVOKE ALL ON FUNCTION public.ai_sib_record_route(uuid,text[],date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.ai_sib_record_route(uuid,text[],date) TO authenticated;
