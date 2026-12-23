\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
('cccccccc-7900-4000-8000-000000000001','authenticated','authenticated','synthetic-type-maker@example.invalid','','{}','{}',now(),now()),
('cccccccc-7900-4000-8000-000000000002','authenticated','authenticated','synthetic-type-approver@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description) VALUES ('synthetic-types-maker','Synthetic typed policy maker'),('synthetic-types-approver','Synthetic typed policy reviewer');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p
WHERE p.module='policy_settings' AND ((r.name='synthetic-types-maker' AND p.action IN ('view','manage','approve'))
 OR (r.name='synthetic-types-approver' AND p.action IN ('view','approve')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'cccccccc-7900-4000-8000-000000000001'::uuid,id FROM public.roles WHERE name='synthetic-types-maker'
UNION ALL SELECT 'cccccccc-7900-4000-8000-000000000002'::uuid,id FROM public.roles WHERE name='synthetic-types-approver';

-- Existing evidence represents a database upgraded from before typed validation.
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_type,value_text,effective_from,version,status,created_by)
VALUES ('synthetic.types.legacy_date','Synthetic','Invalid legacy date draft','date','2027-02-31','2020-01-01',1,'draft','cccccccc-7900-4000-8000-000000000001'),
 ('synthetic.types.legacy_number','Synthetic','Invalid legacy number draft','number',E' \t\n ','2020-01-01',1,'draft','cccccccc-7900-4000-8000-000000000001'),
 ('synthetic.types.legacy_json','Synthetic','Invalid legacy JSON draft','json','{broken','2020-01-01',1,'draft','cccccccc-7900-4000-8000-000000000001'),
 ('synthetic.types.legacy_effective','Synthetic','Invalid legacy effective date draft','text','valid','infinity',1,'draft','cccccccc-7900-4000-8000-000000000001');

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_type,value_text,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
VALUES ('synthetic.types.precedence','Synthetic','Original approved evidence','number','10','2020-01-01',1,'superseded',
 'cccccccc-7900-4000-8000-000000000001','cccccccc-7900-4000-8000-000000000002','2020-01-01 08:00Z','SYN-1'),
 ('synthetic.types.precedence','Synthetic','Invalid legacy approval','number','   ','2020-01-02',2,'active',
 'cccccccc-7900-4000-8000-000000000001','cccccccc-7900-4000-8000-000000000002','2020-01-02 09:00Z','SYN-2');

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','cccccccc-7900-4000-8000-000000000001',true);
DO $draft_checks$
DECLARE fixture record; before_count integer;
BEGIN
 SELECT count(*) INTO before_count FROM jsonb_array_elements(public.policy_settings_list());
 FOR fixture IN SELECT * FROM (VALUES
  ('text',''),('text',E' \t\n\r '),('number','   '),('number','1e2'),('number','NaN'),
  ('boolean','yes'),('date','2027-02-31'),('date','2027-02-29'),('date','0000-01-01'),('date','2027-13-01'),
  ('json','{broken'),('json','null'),('json',E'\t\n')
 ) v(typ,val)
 LOOP
  BEGIN
   PERFORM public.policy_settings_create_draft('synthetic.types.invalid','Synthetic','Invalid',NULL,fixture.val,fixture.typ,'2020-01-01',NULL);
   RAISE EXCEPTION 'Invalid policy draft accepted: %',fixture.typ;
  EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 END LOOP;
 BEGIN
  PERFORM public.policy_settings_create_draft('synthetic.types.invalid','Synthetic','Invalid start',NULL,'valid','text','infinity',NULL);
  RAISE EXCEPTION 'Infinite effective start accepted';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 BEGIN
  PERFORM public.policy_settings_create_draft('synthetic.types.invalid','Synthetic','Invalid end',NULL,'valid','text','2020-01-01','infinity');
  RAISE EXCEPTION 'Infinite effective end accepted';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 BEGIN
  PERFORM public.policy_settings_import_drafts(jsonb_build_array(
   jsonb_build_object('setting_key','synthetic.types.imported_good','category','Synthetic','label','Valid','value_type','number','value_text','12.25','effective_from','2020-01-01'),
   jsonb_build_object('setting_key','synthetic.types.imported_bad','category','Synthetic','label','Bad','value_type','date','value_text','2027-02-31','effective_from','2020-01-01')
  ));
  RAISE EXCEPTION 'Mixed valid/invalid import accepted';
 EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 IF (SELECT count(*) FROM jsonb_array_elements(public.policy_settings_list()))<>before_count THEN
  RAISE EXCEPTION 'Invalid drafts or mixed invalid import partially persisted';
 END IF;
 BEGIN
  PERFORM public.policy_settings_import_drafts('[{"setting_key":"synthetic.types.invalid_start","category":"Synthetic","label":"Invalid date","value_type":"text","value_text":"valid","effective_from":"2027-02-31"}]'::jsonb);
  RAISE EXCEPTION 'Invalid import effective date accepted';
 EXCEPTION WHEN datetime_field_overflow OR invalid_datetime_format THEN NULL; END;
 -- These values are arbitrary synthetic inputs, not university settings.
 PERFORM public.policy_settings_create_draft('synthetic.types.leap','Synthetic','Leap date',NULL,'2000-02-29','date','2020-01-01',NULL);
 PERFORM public.policy_settings_create_draft('synthetic.types.decimal','Synthetic','Exact decimal',NULL,'-1.2500','number','2020-01-01',NULL);
 PERFORM public.policy_settings_create_draft('synthetic.types.boolean','Synthetic','Boolean',NULL,'false','boolean','2020-01-01',NULL);
 PERFORM public.policy_settings_create_draft('synthetic.types.json','Synthetic','JSON with unset fields',NULL,'{"entries":[],"optional":null}','json','2020-01-01',NULL);
 PERFORM public.policy_settings_create_draft('synthetic.types.text','Synthetic','Text',NULL,'Original evidence','text','2020-01-01',NULL);
 PERFORM public.policy_settings_create_draft('synthetic.types.blank','Synthetic','Unconfigured draft',NULL,NULL,'text',NULL,NULL);
 END
$draft_checks$;

DO $self$
DECLARE target uuid;
BEGIN
 SELECT (x->>'id')::uuid INTO target FROM jsonb_array_elements(public.policy_settings_list()) x WHERE x->>'setting_key'='synthetic.types.leap';
 BEGIN
  PERFORM public.policy_settings_approve(target,'SYN-SELF');
  RAISE EXCEPTION 'Combined maker and reviewer capability bypassed independent approval';
 EXCEPTION WHEN insufficient_privilege THEN NULL; END;
END
$self$;
SELECT set_config('request.jwt.claim.sub','cccccccc-7900-4000-8000-000000000002',true);
DO $approval_checks$
DECLARE target uuid; evidence jsonb; key_name text;
BEGIN
 FOR target IN SELECT (x->>'id')::uuid FROM jsonb_array_elements(public.policy_settings_list()) x WHERE x->>'setting_key' LIKE 'synthetic.types.legacy_%'
 LOOP
  BEGIN
   PERFORM public.policy_settings_approve(target,'SYN-INDEPENDENT');
   RAISE EXCEPTION 'Legacy invalid draft approved';
  EXCEPTION WHEN invalid_parameter_value THEN NULL; END;
 END LOOP;
 SELECT (x->>'id')::uuid INTO target FROM jsonb_array_elements(public.policy_settings_list()) x WHERE x->>'setting_key'='synthetic.types.blank';
 BEGIN
  PERFORM public.policy_settings_approve(target,'SYN-BLANK');
  RAISE EXCEPTION 'Blank draft approved' USING ERRCODE='P0004';
 EXCEPTION WHEN raise_exception THEN NULL; END;

 FOREACH key_name IN ARRAY ARRAY['leap','decimal','boolean','json','text'] LOOP
  SELECT (x->>'id')::uuid INTO target FROM jsonb_array_elements(public.policy_settings_list()) x WHERE x->>'setting_key'='synthetic.types.'||key_name;
  IF key_name='leap' THEN
   BEGIN PERFORM public.policy_settings_approve(target,E'\t\n'); RAISE EXCEPTION 'Blank approval reference accepted' USING ERRCODE='P0004';
   EXCEPTION WHEN raise_exception THEN NULL; END;
  END IF;
  PERFORM public.policy_settings_approve(target,'SYN-INDEPENDENT');
 END LOOP;
 SELECT x INTO evidence FROM jsonb_array_elements(public.policy_settings_list()) x WHERE x->>'setting_key'='synthetic.types.precedence' AND x->>'version'='2';
 IF evidence->>'effective_status'<>'invalid' OR evidence->>'value_text'<>'   ' OR evidence->>'has_operational_interval'<>'false'
  OR evidence->>'status'<>'active' THEN
  RAISE EXCEPTION 'Invalid approved legacy evidence was rewritten or presented as operational: %',evidence;
 END IF;
 IF EXISTS (SELECT FROM jsonb_array_elements(public.policy_settings_list()) x WHERE x->>'setting_key' LIKE 'synthetic.types.legacy_%' AND x->>'status'<>'draft') THEN
  RAISE EXCEPTION 'Legacy draft history changed';
 END IF;
END
$approval_checks$;
RESET ROLE;
DO $resolution$
BEGIN
 IF (SELECT value_text FROM private.effective_institutional_policy('synthetic.types.precedence','2020-01-01')) IS DISTINCT FROM '10'
 OR EXISTS(SELECT FROM private.effective_institutional_policy('synthetic.types.precedence','2020-01-02'))
 OR EXISTS(SELECT FROM private.effective_institutional_policy('synthetic.types.precedence',CURRENT_DATE)) THEN
  RAISE EXCEPTION 'Invalid approved replacement resolved or resurrected prior approval';
 END IF;
 IF (SELECT value_text FROM private.effective_institutional_policy('synthetic.types.leap',CURRENT_DATE)) IS DISTINCT FROM '2000-02-29' THEN
  RAISE EXCEPTION 'Valid leap-year date did not resolve';
 END IF;
END
$resolution$;
ROLLBACK;
