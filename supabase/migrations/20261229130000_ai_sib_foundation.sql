-- AI-S.I.B pilot: no financial write/approval capabilities, no stored chat content.
-- The permission is never automatically assigned to existing roles.
INSERT INTO public.permissions(module,action,description) VALUES
 ('ai_sib','use','Use AI-S.I.B for scoped assistance and reviewable proposals.')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE private.ai_sib_request_events(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 actor uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 modules text[] NOT NULL,
 effective_date date NOT NULL,
 requested_at timestamptz NOT NULL DEFAULT pg_catalog.clock_timestamp()
);
CREATE INDEX ai_sib_request_actor_time ON private.ai_sib_request_events(actor,requested_at);
CREATE INDEX ai_sib_request_time ON private.ai_sib_request_events(requested_at);
ALTER TABLE private.ai_sib_request_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.ai_sib_request_events FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.ai_sib_request_events FROM PUBLIC,anon,authenticated,service_role;

-- Technical capacity configuration is separate from institutional financial policies.
-- Only the database operator can adjust it, after verifying the hosting plan or
-- university server capacity. Neither an AI answer nor a client can change it.
CREATE TABLE private.ai_sib_capacity_settings (
 singleton boolean PRIMARY KEY DEFAULT true CHECK(singleton),
 profile text NOT NULL CHECK(profile IN ('free-cloud','university-hosted')),
 user_spacing_seconds integer NOT NULL CHECK(user_spacing_seconds BETWEEN 1 AND 120),
 user_requests_hour integer NOT NULL CHECK(user_requests_hour BETWEEN 1 AND 1000),
 shared_requests_minute integer NOT NULL CHECK(shared_requests_minute BETWEEN 1 AND 1000),
 shared_requests_day integer NOT NULL CHECK(shared_requests_day BETWEEN 1 AND 100000),
 CHECK(user_requests_hour<=shared_requests_day),
 CHECK(profile<>'free-cloud' OR (shared_requests_minute<=10 AND shared_requests_day<=100))
);
INSERT INTO private.ai_sib_capacity_settings(profile,user_spacing_seconds,user_requests_hour,shared_requests_minute,shared_requests_day)
VALUES('free-cloud',10,20,3,80);
ALTER TABLE private.ai_sib_capacity_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE private.ai_sib_capacity_settings FORCE ROW LEVEL SECURITY;
REVOKE ALL ON private.ai_sib_capacity_settings FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.ai_sib_capacity_status(p_profile text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE c private.ai_sib_capacity_settings%ROWTYPE;
BEGIN
 IF (SELECT auth.uid()) IS NULL OR NOT public.has_permission('ai_sib','use') THEN RAISE EXCEPTION 'AI assistance is not authorized.' USING ERRCODE='42501'; END IF;
 SELECT * INTO c FROM private.ai_sib_capacity_settings WHERE singleton AND profile=p_profile;
 IF NOT FOUND THEN RETURN NULL; END IF;
 RETURN jsonb_build_object('profile',c.profile,'user_requests_hour',c.user_requests_hour,'shared_requests_day',c.shared_requests_day,
   'user_spacing_seconds',c.user_spacing_seconds,'shared_requests_minute',c.shared_requests_minute);
END $$;
ALTER FUNCTION private.ai_sib_capacity_status(text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.ai_sib_capacity_status(text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.ai_sib_capacity_status(text) TO authenticated;
CREATE FUNCTION public.ai_sib_capacity_status(p_profile text) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$ SELECT private.ai_sib_capacity_status(p_profile) $$;
REVOKE ALL ON FUNCTION public.ai_sib_capacity_status(text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.ai_sib_capacity_status(text) TO authenticated;

CREATE FUNCTION private.ai_sib_module_allowed(p_module text)
RETURNS boolean LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $$
 SELECT CASE p_module
 WHEN 'dashboard' THEN public.has_permission('dashboard','view')
 WHEN 'ledger' THEN public.has_permission('accounting','view')
 WHEN 'journals' THEN public.has_permission('accounting','view')
 WHEN 'periods' THEN public.has_permission('accounting','view')
 WHEN 'accounts' THEN public.has_permission('accounting','view')
 WHEN 'currencies' THEN public.has_permission('accounting','view')
 WHEN 'students' THEN public.has_permission('student_finance','view')
 WHEN 'tuition' THEN public.has_permission('student_finance','view') AND public.has_permission('tuition','view')
 WHEN 'grants' THEN public.has_permission('student_finance','view') AND public.has_permission('student_grants','view')
 WHEN 'hr' THEN public.has_permission('hr','view')
 WHEN 'attendance' THEN public.has_permission('attendance','view')
 WHEN 'payroll' THEN public.has_permission('payroll','view')
 WHEN 'procurement' THEN public.has_permission('procurement','view') OR public.has_permission('purchase_requisitions','view_own') OR public.has_permission('purchase_requisitions','review')
 WHEN 'expenses' THEN public.has_permission('expenses','view')
 WHEN 'budget' THEN public.has_permission('budget','view')
 WHEN 'assets' THEN public.has_permission('assets','view')
 WHEN 'reports' THEN public.has_permission('reports','view')
 WHEN 'audit' THEN public.has_permission('audit','view')
 WHEN 'settings' THEN public.has_permission('users','view') OR public.has_permission('users','manage') OR public.has_permission('roles','view') OR public.has_permission('roles','manage') OR public.has_permission('audit','view')
  OR public.has_permission('policy_settings','view') OR public.has_permission('policy_settings','manage') OR public.has_permission('policy_settings','approve')
 ELSE false END
$$;
REVOKE ALL ON FUNCTION private.ai_sib_module_allowed(text) FROM PUBLIC,anon,authenticated,service_role;

-- A reservation both limits inference attempts and records the actual requesting
-- actor, module/date and time. It cannot claim a model answer or journal posting.
CREATE FUNCTION private.ai_sib_reserve(p_modules text[],p_on_date date,p_profile text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE actor_id uuid:=(SELECT auth.uid()); event_id uuid; m text; c private.ai_sib_capacity_settings%ROWTYPE;
BEGIN
 IF actor_id IS NULL OR NOT public.has_permission('ai_sib','use') THEN RAISE EXCEPTION 'AI assistance is not authorized.' USING ERRCODE='42501'; END IF;
 IF p_on_date IS NULL OR p_modules IS NULL OR cardinality(p_modules) NOT BETWEEN 1 AND 3 OR
    cardinality(p_modules)<>(SELECT count(DISTINCT x) FROM unnest(p_modules) x) THEN
  RAISE EXCEPTION 'Invalid AI assistance scope.' USING ERRCODE='22023';
 END IF;
 FOREACH m IN ARRAY p_modules LOOP
  IF NOT private.ai_sib_module_allowed(m) THEN RAISE EXCEPTION 'AI module access is not authorized.' USING ERRCODE='42501'; END IF;
 END LOOP;
 -- Technical pilot limits, not University business policies. Serialize globally
 -- to make the limits effective across concurrent serverless requests.
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('ai_sib_request_limit',0));
 SELECT * INTO c FROM private.ai_sib_capacity_settings WHERE singleton AND profile=p_profile;
 IF NOT FOUND THEN RAISE EXCEPTION 'AI hosting capacity is not configured.' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM private.ai_sib_request_events WHERE actor=actor_id AND requested_at>pg_catalog.clock_timestamp()-pg_catalog.make_interval(secs=>c.user_spacing_seconds))
 OR (SELECT count(*) FROM private.ai_sib_request_events WHERE actor=actor_id AND requested_at>pg_catalog.clock_timestamp()-interval '1 hour')>=c.user_requests_hour
 OR (SELECT count(*) FROM private.ai_sib_request_events WHERE requested_at>pg_catalog.clock_timestamp()-interval '1 minute')>=c.shared_requests_minute
 OR (SELECT count(*) FROM private.ai_sib_request_events WHERE requested_at>pg_catalog.clock_timestamp()-interval '24 hours')>=c.shared_requests_day THEN
  RAISE EXCEPTION 'AI assistance pilot limit reached.' USING ERRCODE='P0001';
 END IF;
 INSERT INTO private.ai_sib_request_events(actor,modules,effective_date)
 VALUES(actor_id,p_modules,p_on_date) RETURNING id INTO event_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor_id,'assistant_request','ai_sib','ai_sib_request_events',event_id,
  'Authorized AI-S.I.B assistance requested. No transaction or policy was changed.',
  jsonb_build_object('modules',p_modules,'effective_date',p_on_date));
 RETURN event_id;
END $$;
ALTER FUNCTION private.ai_sib_reserve(text[],date,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.ai_sib_reserve(text[],date,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.ai_sib_reserve(text[],date,text) TO authenticated;
CREATE FUNCTION public.ai_sib_reserve(p_modules text[],p_on_date date,p_profile text DEFAULT 'free-cloud') RETURNS uuid
LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT private.ai_sib_reserve(p_modules,p_on_date,p_profile) $$;
REVOKE ALL ON FUNCTION public.ai_sib_reserve(text[],date,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.ai_sib_reserve(text[],date,text) TO authenticated;

-- Return current effective institutional values only for explicitly permitted
-- modules. Restricted policy families require the existing policy-view right.
-- No arbitrary key enumeration, drafts, identities, or policy modifications.
CREATE FUNCTION private.ai_sib_policy_context(p_module text,p_on_date date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE keys text[]; restricted text[]:=ARRAY[]::text[]; k text; s public.institutional_policy_settings%ROWTYPE; result jsonb:='[]'::jsonb; ledger_code text;
BEGIN
 IF (SELECT auth.uid()) IS NULL OR NOT public.has_permission('ai_sib','use') OR NOT private.ai_sib_module_allowed(p_module) THEN
  RAISE EXCEPTION 'AI policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 IF p_on_date IS NULL THEN RAISE EXCEPTION 'A valid effective date is required.' USING ERRCODE='22023'; END IF;
 keys:=CASE p_module
  WHEN 'students' THEN ARRAY['student_finance.academic_options']
  WHEN 'tuition' THEN ARRAY['tuition.options']
  WHEN 'grants' THEN ARRAY['student_grants.options']
  WHEN 'hr' THEN ARRAY['hr.options']
  WHEN 'attendance' THEN ARRAY['attendance.options']
  WHEN 'procurement' THEN CASE WHEN public.has_permission('procurement','view') THEN ARRAY['procurement.options'] ELSE ARRAY[]::text[] END
  WHEN 'expenses' THEN ARRAY['expenses.options']
  WHEN 'budget' THEN ARRAY['budget.options']
  WHEN 'assets' THEN ARRAY['assets.options']
  ELSE ARRAY[]::text[] END;
 IF public.has_permission('policy_settings','view') THEN
  restricted:=CASE p_module
   WHEN 'tuition' THEN ARRAY['tuition.adjustments','tuition.payment_corrections','tuition.accounting_mappings']
   WHEN 'grants' THEN ARRAY['student_grants.accounting_mappings']
   WHEN 'attendance' THEN ARRAY['attendance.calculation_rules']
   WHEN 'payroll' THEN ARRAY['payroll.accounting_mappings']
   WHEN 'procurement' THEN CASE WHEN public.has_permission('procurement','view') THEN ARRAY['procurement.workflow','procurement.invoice_matching','procurement.requisitions'] ELSE ARRAY[]::text[] END
   WHEN 'expenses' THEN ARRAY['expenses.workflow','expenses.corrections','expenses.accounting_mappings']
   WHEN 'assets' THEN ARRAY['assets.lifecycle','assets.accounting_mappings']
   WHEN 'reports' THEN ARRAY['reports.other_income']
   ELSE ARRAY[]::text[] END;
 END IF;
 IF p_module IN ('journals','ledger','periods','accounts','currencies') THEN
  SELECT CASE WHEN count(*)=1 THEN max(currency)::text ELSE NULL END INTO ledger_code FROM private.financial_journal_currency;
  result:=result||jsonb_build_array(jsonb_build_object('key','ledger.currency','state',CASE WHEN ledger_code IS NULL THEN 'not_configured' ELSE 'authoritative_ledger' END,'value',ledger_code));
 END IF;
 FOREACH k IN ARRAY (keys||restricted) LOOP
  SELECT * INTO s FROM private.effective_institutional_policy(k,p_on_date);
  IF NOT FOUND THEN
   result:=result||jsonb_build_array(jsonb_build_object('key',k,'state','not_configured','effective_date',p_on_date));
  ELSIF length(COALESCE(s.value_text,''))>5000 THEN
   result:=result||jsonb_build_array(jsonb_build_object('key',k,'state','too_large','version',s.version,'effective_from',s.effective_from,'effective_to',s.effective_to));
  ELSE
   result:=result||jsonb_build_array(jsonb_build_object('key',k,'state','approved_effective','version',s.version,
    'effective_from',s.effective_from,'effective_to',s.effective_to,'value_type',s.value_type,'value',s.value_text));
  END IF;
 END LOOP;
 RETURN result;
END $$;
ALTER FUNCTION private.ai_sib_policy_context(text,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.ai_sib_policy_context(text,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION private.ai_sib_policy_context(text,date) TO authenticated;
CREATE FUNCTION public.ai_sib_policy_context(p_module text,p_on_date date) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$ SELECT private.ai_sib_policy_context(p_module,p_on_date) $$;
REVOKE ALL ON FUNCTION public.ai_sib_policy_context(text,date) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.ai_sib_policy_context(text,date) TO authenticated;
