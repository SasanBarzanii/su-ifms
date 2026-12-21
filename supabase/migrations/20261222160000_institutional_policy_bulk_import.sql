-- Bulk import institutional policy records as drafts only.
-- Imported values are never activated automatically; every record still requires
-- independent maker-checker approval through policy_settings_approve.
CREATE OR REPLACE FUNCTION private.policy_settings_import_drafts(p_items jsonb)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $$
DECLARE
 v_item jsonb;
 v_ids jsonb:='[]'::jsonb;
 v_id uuid;
 v_count integer;
 v_setting_key text;
 v_category text;
 v_label text;
 v_description text;
 v_value_text text;
 v_value_type text;
 v_effective_from date;
 v_effective_to date;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('policy_settings','manage') THEN
  RAISE EXCEPTION 'You do not have permission to import institutional settings.' USING ERRCODE='42501';
 END IF;
 IF jsonb_typeof(p_items) IS DISTINCT FROM 'array' THEN
  RAISE EXCEPTION 'Policy import must be a JSON array of setting records.';
 END IF;
 v_count:=jsonb_array_length(p_items);
 IF v_count<1 OR v_count>100 THEN
  RAISE EXCEPTION 'Import must contain between 1 and 100 policy records.';
 END IF;
 FOR v_item IN SELECT value FROM jsonb_array_elements(p_items)
 LOOP
  IF jsonb_typeof(v_item) IS DISTINCT FROM 'object' THEN
   RAISE EXCEPTION 'Every imported policy record must be a JSON object.';
  END IF;
  IF EXISTS(SELECT 1 FROM jsonb_object_keys(v_item) AS k(key)
    WHERE key NOT IN('setting_key','category','label','description','value_text','value_type','effective_from','effective_to')) THEN
   RAISE EXCEPTION 'An imported policy record contains an unsupported field.';
  END IF;
  IF jsonb_typeof(v_item->'setting_key') IS DISTINCT FROM 'string'
   OR jsonb_typeof(v_item->'category') IS DISTINCT FROM 'string'
   OR jsonb_typeof(v_item->'label') IS DISTINCT FROM 'string'
   OR jsonb_typeof(v_item->'value_type') IS DISTINCT FROM 'string' THEN
   RAISE EXCEPTION 'Each imported record requires string setting_key, category, label and value_type fields.';
  END IF;
  IF v_item ? 'value_text' AND jsonb_typeof(v_item->'value_text') NOT IN('string','null') THEN
   RAISE EXCEPTION 'Imported value_text must be a string or null; JSON policy values must be encoded as JSON text.';
  END IF;
  IF v_item ? 'description' AND jsonb_typeof(v_item->'description') NOT IN('string','null') THEN
   RAISE EXCEPTION 'Imported description must be a string or null.';
  END IF;
  IF v_item ? 'effective_from' AND jsonb_typeof(v_item->'effective_from') NOT IN('string','null') THEN
   RAISE EXCEPTION 'Imported effective_from must be a date string or null.';
  END IF;
  IF v_item ? 'effective_to' AND jsonb_typeof(v_item->'effective_to') NOT IN('string','null') THEN
   RAISE EXCEPTION 'Imported effective_to must be a date string or null.';
  END IF;
  v_setting_key:=v_item->>'setting_key';
  v_category:=v_item->>'category';
  v_label:=v_item->>'label';
  v_description:=v_item->>'description';
  v_value_text:=v_item->>'value_text';
  v_value_type:=v_item->>'value_type';
  IF v_item->>'effective_from' IS NOT NULL THEN
   IF v_item->>'effective_from' !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN RAISE EXCEPTION 'effective_from must use YYYY-MM-DD.'; END IF;
   v_effective_from:=(v_item->>'effective_from')::date;
  ELSE v_effective_from:=NULL; END IF;
  IF v_item->>'effective_to' IS NOT NULL THEN
   IF v_item->>'effective_to' !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' THEN RAISE EXCEPTION 'effective_to must use YYYY-MM-DD.'; END IF;
   v_effective_to:=(v_item->>'effective_to')::date;
  ELSE v_effective_to:=NULL; END IF;
  v_id:=public.policy_settings_create_draft(
   v_setting_key,v_category,v_label,v_description,v_value_text,v_value_type,v_effective_from,v_effective_to
  );
  v_ids:=v_ids||jsonb_build_array(jsonb_build_object('id',v_id,'setting_key',v_setting_key));
 END LOOP;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,description,new_values)
 VALUES(auth.uid(),'import_drafts','policy_settings','institutional_policy_settings',
  'Imported institutional policy records as unapproved drafts.',
  jsonb_build_object('record_count',v_count,'records',v_ids));
 RETURN v_ids;
END
$$;
ALTER FUNCTION private.policy_settings_import_drafts(jsonb) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.policy_settings_import_drafts(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.policy_settings_import_drafts(jsonb) TO authenticated;

CREATE OR REPLACE FUNCTION public.policy_settings_import_drafts(p_items jsonb)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path=''
AS $$ SELECT private.policy_settings_import_drafts(p_items) $$;
REVOKE ALL ON FUNCTION public.policy_settings_import_drafts(jsonb) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.policy_settings_import_drafts(jsonb) TO authenticated;
