-- Institutional policy configuration foundation. All policy values are entered by authorized users.
INSERT INTO public.permissions (module, action, description) VALUES
('policy_settings','view','View institutional configuration and policy versions.'),
('policy_settings','manage','Create draft institutional configuration versions.'),
('policy_settings','approve','Approve and activate institutional configuration versions.')
ON CONFLICT (module, action) DO UPDATE SET description=EXCLUDED.description;

CREATE TABLE public.institutional_policy_settings (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 setting_key varchar(160) NOT NULL CHECK(setting_key ~ '^[a-z][a-z0-9_.-]{1,159}$'),
 category varchar(100) NOT NULL CHECK(length(btrim(category)) BETWEEN 1 AND 100),
 label varchar(200) NOT NULL CHECK(length(btrim(label)) BETWEEN 1 AND 200),
 description text, value_text text,
 value_type text NOT NULL DEFAULT 'text' CHECK(value_type IN('text','number','boolean','date','json')),
 effective_from date, effective_to date,
 version integer NOT NULL CHECK(version>0),
 status text NOT NULL DEFAULT 'draft' CHECK(status IN('draft','active','superseded','withdrawn')),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 approved_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 approved_at timestamptz, approval_reference text,
 CHECK(effective_to IS NULL OR (effective_from IS NOT NULL AND effective_to>=effective_from)),
 CHECK(status<>'active' OR (approved_by IS NOT NULL AND approved_at IS NOT NULL AND approval_reference IS NOT NULL AND effective_from IS NOT NULL AND value_text IS NOT NULL)),
 UNIQUE(setting_key,version)
);
CREATE INDEX institutional_policy_history_idx ON public.institutional_policy_settings(setting_key,version DESC);
CREATE INDEX institutional_policy_active_idx ON public.institutional_policy_settings(setting_key,effective_from,effective_to) WHERE status='active';
ALTER TABLE public.institutional_policy_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.institutional_policy_settings FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.institutional_policy_settings FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.policy_settings_list()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_result jsonb;
BEGIN
 IF NOT public.has_permission('policy_settings','view') AND NOT public.has_permission('policy_settings','manage') AND NOT public.has_permission('policy_settings','approve') THEN
  RAISE EXCEPTION 'You do not have permission to view institutional settings.';
 END IF;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
  'id',id,'setting_key',setting_key,'category',category,'label',label,'description',description,
  'value_text',value_text,'value_type',value_type,'effective_from',effective_from,'effective_to',effective_to,
  'version',version,'status',status,'created_by',created_by,'created_at',created_at,
  'approved_by',approved_by,'approved_at',approved_at,'approval_reference',approval_reference
 ) ORDER BY setting_key,version DESC),'[]'::jsonb)
 INTO v_result FROM public.institutional_policy_settings;
 RETURN v_result;
END $$;
ALTER FUNCTION private.policy_settings_list() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.policy_settings_list() FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.policy_settings_list() TO authenticated;

CREATE OR REPLACE FUNCTION private.policy_settings_create_draft(
 p_setting_key text,p_category text,p_label text,p_description text,p_value_text text,
 p_value_type text,p_effective_from date,p_effective_to date
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_id uuid; v_version integer;
BEGIN
 IF (SELECT auth.uid()) IS NULL OR NOT public.has_permission('policy_settings','manage') THEN RAISE EXCEPTION 'You do not have permission to create institutional settings.'; END IF;
 IF p_setting_key IS NULL OR p_setting_key !~ '^[a-z][a-z0-9_.-]{1,159}$'
  OR p_category IS NULL OR length(btrim(p_category)) NOT BETWEEN 1 AND 100
  OR p_label IS NULL OR length(btrim(p_label)) NOT BETWEEN 1 AND 200 THEN
  RAISE EXCEPTION 'A valid setting key, category and label are required.';
 END IF;
 IF p_value_type NOT IN('text','number','boolean','date','json') THEN RAISE EXCEPTION 'Unsupported setting value type.'; END IF;
 IF p_value_type='number' AND NULLIF(btrim(p_value_text),'') IS NOT NULL AND btrim(p_value_text) !~ '^-?[0-9]+([.][0-9]+)?$' THEN RAISE EXCEPTION 'Enter a valid decimal number.'; END IF;
 IF p_value_type='boolean' AND NULLIF(btrim(p_value_text),'') IS NOT NULL AND lower(btrim(p_value_text)) NOT IN('true','false') THEN RAISE EXCEPTION 'Boolean values must be true or false.'; END IF;
 IF p_value_type='date' AND NULLIF(btrim(p_value_text),'') IS NOT NULL AND btrim(p_value_text) !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN RAISE EXCEPTION 'Date values must use YYYY-MM-DD.'; END IF;
 IF p_value_type='json' AND NULLIF(btrim(p_value_text),'') IS NOT NULL THEN PERFORM btrim(p_value_text)::jsonb; END IF;
 IF p_effective_to IS NOT NULL AND (p_effective_from IS NULL OR p_effective_to<p_effective_from) THEN RAISE EXCEPTION 'The effective end date must be on or after the start date.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_setting_key,0));
 SELECT COALESCE(max(version),0)+1 INTO v_version FROM public.institutional_policy_settings WHERE setting_key=p_setting_key;
 INSERT INTO public.institutional_policy_settings(setting_key,category,label,description,value_text,value_type,effective_from,effective_to,version,created_by)
 VALUES(p_setting_key,btrim(p_category),btrim(p_label),NULLIF(btrim(p_description),''),NULLIF(p_value_text,''),p_value_type,p_effective_from,p_effective_to,v_version,(SELECT auth.uid()))
 RETURNING id INTO v_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES((SELECT auth.uid()),'create_draft','policy_settings','institutional_policy_settings',v_id,'Created an institutional setting draft.',
 jsonb_build_object('setting_key',p_setting_key,'version',v_version,'value_type',p_value_type,'value_configured',NULLIF(p_value_text,'') IS NOT NULL));
 RETURN v_id;
END $$;
ALTER FUNCTION private.policy_settings_create_draft(text,text,text,text,text,text,date,date) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.policy_settings_create_draft(text,text,text,text,text,text,date,date) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.policy_settings_create_draft(text,text,text,text,text,text,date,date) TO authenticated;

CREATE OR REPLACE FUNCTION private.policy_settings_approve(p_setting_id uuid,p_approval_reference text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_draft public.institutional_policy_settings%ROWTYPE;
BEGIN
 IF (SELECT auth.uid()) IS NULL OR NOT public.has_permission('policy_settings','approve') THEN RAISE EXCEPTION 'You do not have permission to approve institutional settings.'; END IF;
 SELECT * INTO v_draft FROM public.institutional_policy_settings WHERE id=p_setting_id FOR UPDATE;
 IF NOT FOUND OR v_draft.status<>'draft' THEN RAISE EXCEPTION 'Only an existing draft can be approved.'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_draft.setting_key,0));
 IF v_draft.status<>'draft' THEN RAISE EXCEPTION 'This draft has already been processed.'; END IF;
 IF v_draft.created_by=(SELECT auth.uid()) THEN RAISE EXCEPTION 'The draft creator cannot approve the same draft.'; END IF;
 IF NULLIF(btrim(p_approval_reference),'') IS NULL OR length(btrim(p_approval_reference))>300 THEN RAISE EXCEPTION 'A valid approval reference is required.'; END IF;
 IF v_draft.value_text IS NULL OR v_draft.effective_from IS NULL THEN RAISE EXCEPTION 'Enter a value and effective start date before approval.'; END IF;
 UPDATE public.institutional_policy_settings
 SET status='superseded',
 effective_to=CASE WHEN effective_from<v_draft.effective_from AND (effective_to IS NULL OR effective_to>=v_draft.effective_from) THEN v_draft.effective_from-1 ELSE effective_to END
 WHERE setting_key=v_draft.setting_key AND status='active' AND (effective_to IS NULL OR effective_to>=v_draft.effective_from);
 UPDATE public.institutional_policy_settings SET status='active',approved_by=(SELECT auth.uid()),approved_at=now(),approval_reference=btrim(p_approval_reference) WHERE id=p_setting_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,old_values,new_values)
 VALUES((SELECT auth.uid()),'approve_activate','policy_settings','institutional_policy_settings',p_setting_id,'Approved and activated an institutional setting version.',
 jsonb_build_object('status','draft'),jsonb_build_object('status','active','setting_key',v_draft.setting_key,'version',v_draft.version,'effective_from',v_draft.effective_from,'approval_reference',btrim(p_approval_reference)));
END $$;
ALTER FUNCTION private.policy_settings_approve(uuid,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.policy_settings_approve(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION private.policy_settings_approve(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.policy_settings_list() RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT private.policy_settings_list() $$;
CREATE OR REPLACE FUNCTION public.policy_settings_create_draft(p_setting_key text,p_category text,p_label text,p_description text,p_value_text text,p_value_type text,p_effective_from date,p_effective_to date)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT private.policy_settings_create_draft(p_setting_key,p_category,p_label,p_description,p_value_text,p_value_type,p_effective_from,p_effective_to) $$;
CREATE OR REPLACE FUNCTION public.policy_settings_approve(p_setting_id uuid,p_approval_reference text)
RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$ SELECT private.policy_settings_approve(p_setting_id,p_approval_reference) $$;
REVOKE ALL ON FUNCTION public.policy_settings_list() FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.policy_settings_create_draft(text,text,text,text,text,text,date,date) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.policy_settings_approve(uuid,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.policy_settings_list() TO authenticated;
GRANT EXECUTE ON FUNCTION public.policy_settings_create_draft(text,text,text,text,text,text,date,date) TO authenticated;
GRANT EXECUTE ON FUNCTION public.policy_settings_approve(uuid,text) TO authenticated;
