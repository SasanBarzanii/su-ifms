-- A blank draft is represented by SQL NULL, not by blank strings or JSON null.
-- Validate the real value domain, not only its lexical shape. Existing rows are
-- retained verbatim: invalid approved legacy settings fail closed at resolution,
-- and invalid legacy drafts must be replaced with a new valid draft before approval.
CREATE FUNCTION private.institutional_policy_typed_value_error(p_type text,p_value text,p_required boolean)
RETURNS text LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=''
AS $validation$
DECLARE v_value text; v_date date; v_number numeric; v_json jsonb;
BEGIN
 IF p_type IS NULL OR p_type NOT IN ('text','number','boolean','date','json') THEN
  RETURN 'Unsupported setting value type.';
 END IF;
 IF p_value IS NULL THEN
  IF p_required THEN RETURN 'Enter a value and effective start date before approval.'; END IF;
  RETURN NULL;
 END IF;
 IF p_value !~ '[^[:space:]]' THEN RETURN 'Whitespace-only policy values are invalid. Use a null value for an unconfigured draft.'; END IF;
 v_value:=pg_catalog.regexp_replace(p_value,'^[[:space:]]+|[[:space:]]+$','','g');
 IF p_type='number' THEN
  IF v_value !~ '^-?[0-9]+([.][0-9]+)?$' THEN RETURN 'Enter a valid decimal number.'; END IF;
  BEGIN v_number:=v_value::numeric;
  EXCEPTION WHEN data_exception THEN RETURN 'Enter a valid decimal number.'; END;
 ELSIF p_type='boolean' THEN
  IF lower(v_value) NOT IN ('true','false') THEN RETURN 'Boolean values must be true or false.'; END IF;
 ELSIF p_type='date' THEN
  IF v_value !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' OR left(v_value,4)='0000' THEN
   RETURN 'Enter a valid Gregorian date in YYYY-MM-DD format.';
  END IF;
  BEGIN v_date:=pg_catalog.make_date(left(v_value,4)::integer,substring(v_value,6,2)::integer,right(v_value,2)::integer);
  EXCEPTION WHEN data_exception THEN RETURN 'Enter a valid Gregorian date in YYYY-MM-DD format.'; END;
 ELSIF p_type='json' THEN
  BEGIN v_json:=p_value::jsonb;
  EXCEPTION WHEN data_exception THEN RETURN 'Enter a valid JSON value.'; END;
  IF pg_catalog.jsonb_typeof(v_json)='null' THEN RETURN 'Enter a configured JSON value, not JSON null.'; END IF;
 END IF;
 RETURN NULL;
END
$validation$;

CREATE FUNCTION private.assert_institutional_policy_typed_value(p_type text,p_value text,p_required boolean)
RETURNS void LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=''
AS $validation$
DECLARE v_message text;
BEGIN
 v_message:=private.institutional_policy_typed_value_error(p_type,p_value,p_required);
 IF v_message IS NOT NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE=v_message; END IF;
END
$validation$;

CREATE FUNCTION private.institutional_policy_dates_valid(p_from date,p_to date,p_required boolean)
RETURNS boolean LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path=''
AS $validation$
 SELECT (NOT p_required OR p_from IS NOT NULL)
   AND (p_from IS NULL OR p_from BETWEEN DATE '0001-01-01' AND DATE '9999-12-31')
   AND (p_to IS NULL OR (p_to BETWEEN DATE '0001-01-01' AND DATE '9999-12-31' AND p_from IS NOT NULL AND p_to>=p_from));
$validation$;

CREATE FUNCTION private.assert_institutional_policy_dates(p_from date,p_to date,p_required boolean)
RETURNS void LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=''
AS $validation$
BEGIN
 IF NOT private.institutional_policy_dates_valid(p_from,p_to,p_required) THEN
  RAISE EXCEPTION 'Use valid effective dates in YYYY-MM-DD format, with the end date on or after the start date.' USING ERRCODE='22023';
 END IF;
END
$validation$;

REVOKE ALL ON FUNCTION private.institutional_policy_typed_value_error(text,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.assert_institutional_policy_typed_value(text,text,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.institutional_policy_dates_valid(date,date,boolean) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION private.assert_institutional_policy_dates(date,date,boolean) FROM PUBLIC,anon,authenticated,service_role;

-- Import already delegates every record to this draft RPC atomically, so the same
-- validator governs hand-entry and file import without new public write surfaces.

CREATE OR REPLACE FUNCTION private.policy_settings_create_draft(
 p_setting_key text,p_category text,p_label text,p_description text,p_value_text text,
 p_value_type text,p_effective_from date,p_effective_to date
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_id uuid; v_version integer;
BEGIN
 IF (SELECT auth.uid()) IS NULL OR NOT public.has_permission('policy_settings','manage') THEN RAISE EXCEPTION 'You do not have permission to create institutional settings.'; END IF;
 IF p_setting_key IS NULL OR p_setting_key !~ '^[a-z][a-z0-9_.-]{1,159}$'
  OR p_category IS NULL OR p_category !~ '[^[:space:]]' OR length(btrim(p_category)) NOT BETWEEN 1 AND 100
  OR p_label IS NULL OR p_label !~ '[^[:space:]]' OR length(btrim(p_label)) NOT BETWEEN 1 AND 200 THEN
  RAISE EXCEPTION 'A valid setting key, category and label are required.';
 END IF;
 PERFORM private.assert_institutional_policy_typed_value(p_value_type,p_value_text,false);
 PERFORM private.assert_institutional_policy_dates(p_effective_from,p_effective_to,false);
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_setting_key,0));
 IF auth.uid() IS NULL OR NOT public.has_permission('policy_settings','manage') THEN
  RAISE EXCEPTION 'You do not have permission to create institutional settings.' USING ERRCODE='42501';
 END IF;
 SELECT COALESCE(max(version),0)+1 INTO v_version FROM public.institutional_policy_settings WHERE setting_key=p_setting_key;
 INSERT INTO public.institutional_policy_settings(setting_key,category,label,description,value_text,value_type,effective_from,effective_to,version,created_by)
 VALUES(p_setting_key,btrim(p_category),btrim(p_label),NULLIF(btrim(p_description),''),p_value_text,p_value_type,p_effective_from,p_effective_to,v_version,(SELECT auth.uid()))
 RETURNING id INTO v_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES((SELECT auth.uid()),'create_draft','policy_settings','institutional_policy_settings',v_id,'Created an institutional setting draft.',
 jsonb_build_object('setting_key',p_setting_key,'version',v_version,'value_type',p_value_type,'value_configured',p_value_text IS NOT NULL));
 RETURN v_id;
END $$;

CREATE OR REPLACE FUNCTION private.policy_settings_approve(p_setting_id uuid,p_approval_reference text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $policy$
DECLARE v_draft public.institutional_policy_settings%ROWTYPE; v_key text; v_now timestamptz;
BEGIN
 IF (SELECT auth.uid()) IS NULL OR NOT public.has_permission('policy_settings','approve') THEN
  RAISE EXCEPTION 'You do not have permission to approve institutional settings.' USING ERRCODE='42501';
 END IF;
 SELECT setting_key INTO v_key FROM public.institutional_policy_settings WHERE id=p_setting_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'Only an existing draft can be approved.'; END IF;
 -- Serialize competing approvals for this setting before taking a row lock.
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_key,0));
 IF auth.uid() IS NULL OR NOT public.has_permission('policy_settings','approve') THEN
  RAISE EXCEPTION 'You do not have permission to approve institutional settings.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_draft FROM public.institutional_policy_settings WHERE id=p_setting_id FOR UPDATE;
 IF NOT FOUND OR v_draft.status<>'draft' THEN RAISE EXCEPTION 'Only an existing draft can be approved.'; END IF;
 IF v_draft.created_by=(SELECT auth.uid()) THEN RAISE EXCEPTION 'The draft creator cannot approve the same draft.' USING ERRCODE='42501'; END IF;
 IF p_approval_reference IS NULL OR p_approval_reference !~ '[^[:space:]]' OR length(btrim(p_approval_reference))>300 THEN
  RAISE EXCEPTION 'A valid approval reference is required.';
 END IF;
 IF v_draft.value_text IS NULL OR v_draft.effective_from IS NULL THEN
  RAISE EXCEPTION 'Enter a value and effective start date before approval.';
 END IF;
 PERFORM private.assert_institutional_policy_typed_value(v_draft.value_type,v_draft.value_text,true);
 PERFORM private.assert_institutional_policy_dates(v_draft.effective_from,v_draft.effective_to,true);
 IF EXISTS (
   SELECT 1 FROM public.institutional_policy_settings newer WHERE newer.setting_key=v_key
     AND newer.status IN ('active','superseded') AND newer.approved_at IS NOT NULL
     AND newer.version>v_draft.version
 ) THEN
   RAISE EXCEPTION 'A newer version was already approved. Create and approve a new draft to replace it.' USING ERRCODE='23514';
 END IF;
 -- Preserve declared dates so an already linked transaction can validate its
 -- original policy. Operational selection comes only from the current timeline.
 v_now := pg_catalog.clock_timestamp();
 UPDATE public.institutional_policy_settings SET status='superseded'
 WHERE setting_key=v_key AND status='active' AND (effective_to IS NULL OR effective_to>=v_draft.effective_from);
 UPDATE public.institutional_policy_settings
 SET status='active',approved_by=(SELECT auth.uid()),approved_at=v_now,approval_reference=btrim(p_approval_reference)
 WHERE id=p_setting_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,old_values,new_values)
 VALUES((SELECT auth.uid()),'approve_activate','policy_settings','institutional_policy_settings',p_setting_id,'Approved and activated an institutional setting version.',
 jsonb_build_object('status','draft'),jsonb_build_object('status','active','setting_key',v_key,'version',v_draft.version,
 'effective_from',v_draft.effective_from,'effective_to',v_draft.effective_to,'approval_reference',btrim(p_approval_reference)));
END
$policy$;


CREATE OR REPLACE FUNCTION private.effective_institutional_policy(p_setting_key text,p_on_date date)
RETURNS SETOF public.institutional_policy_settings
LANGUAGE sql STABLE SECURITY INVOKER SET search_path=''
AS $policy$
 SELECT selected.* FROM (
   SELECT s.* FROM public.institutional_policy_settings s
   WHERE p_on_date IS NOT NULL AND s.setting_key=p_setting_key
     AND s.status IN ('active','superseded') AND s.approved_at IS NOT NULL
     AND s.approved_by IS NOT NULL AND s.approved_by<>s.created_by
     AND s.effective_from<=p_on_date
   ORDER BY s.approved_at DESC,s.version DESC
   LIMIT 1
 ) selected
 WHERE (selected.effective_to IS NULL OR selected.effective_to>=p_on_date)
   AND private.institutional_policy_typed_value_error(selected.value_type,selected.value_text,true) IS NULL
   AND private.institutional_policy_dates_valid(selected.effective_from,selected.effective_to,true);
$policy$;

-- Expose the authoritative effective state alongside stored approval/version status.
CREATE OR REPLACE FUNCTION private.policy_settings_list()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $policy$
DECLARE result jsonb;
BEGIN
 IF NOT public.has_permission('policy_settings','view')
    AND NOT public.has_permission('policy_settings','manage')
    AND NOT public.has_permission('policy_settings','approve') THEN
  RAISE EXCEPTION 'You do not have permission to view institutional settings.';
 END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
   'id',s.id,'setting_key',s.setting_key,'category',s.category,'label',s.label,'description',s.description,
   'value_text',s.value_text,'value_type',s.value_type,'effective_from',s.effective_from,'effective_to',s.effective_to,
   'version',s.version,'status',s.status,'created_by',s.created_by,'created_at',s.created_at,
   'approved_by',s.approved_by,'approved_at',s.approved_at,'approval_reference',s.approval_reference,
   'effective_status',CASE
      WHEN s.status='draft' THEN 'draft'
      WHEN s.status='withdrawn' THEN 'withdrawn'
      WHEN s.status IN ('active','superseded') AND (
        private.institutional_policy_typed_value_error(s.value_type,s.value_text,true) IS NOT NULL OR
        NOT private.institutional_policy_dates_valid(s.effective_from,s.effective_to,true)) THEN 'invalid'
      WHEN effective.id=s.id THEN 'current'
      WHEN s.approved_by IS NULL OR s.approved_by=s.created_by OR s.approved_at IS NULL OR s.effective_from IS NULL THEN 'not_effective'
      WHEN n.starts<=s.effective_from THEN 'replaced'
      WHEN s.effective_from>CURRENT_DATE THEN 'scheduled'
      WHEN s.effective_to<CURRENT_DATE AND (n.starts IS NULL OR n.starts>s.effective_to) THEN 'expired'
      WHEN n.starts<=CURRENT_DATE THEN 'replaced'
      ELSE 'not_effective' END,
   'effective_as_of',CURRENT_DATE,
   'operational_effective_to',CASE WHEN s.status IN ('active','superseded') THEN LEAST(s.effective_to,n.starts-1) END,
   'has_operational_interval',CASE WHEN s.status IN ('active','superseded') AND s.effective_from IS NOT NULL
                                   AND private.institutional_policy_typed_value_error(s.value_type,s.value_text,true) IS NULL
                                   AND private.institutional_policy_dates_valid(s.effective_from,s.effective_to,true)
                                 THEN n.starts IS NULL OR n.starts>s.effective_from ELSE false END
 ) ORDER BY s.setting_key,s.version DESC),'[]'::jsonb)
 INTO result
 FROM public.institutional_policy_settings s
 LEFT JOIN LATERAL (
   SELECT min(newer.effective_from) AS starts FROM public.institutional_policy_settings newer
   WHERE s.status IN ('active','superseded') AND newer.setting_key=s.setting_key
    AND newer.status IN ('active','superseded') AND newer.approved_at IS NOT NULL
    AND newer.approved_by IS NOT NULL AND newer.approved_by<>newer.created_by
    AND (newer.approved_at,newer.version)>(s.approved_at,s.version)
 ) n ON true
 LEFT JOIN LATERAL private.effective_institutional_policy(s.setting_key,CURRENT_DATE) effective ON true;
 RETURN result;
END
$policy$;
