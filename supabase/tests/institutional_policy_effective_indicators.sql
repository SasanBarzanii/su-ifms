\set ON_ERROR_STOP on
BEGIN;
INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at) VALUES
 ('cccccccc-7800-4000-8000-000000000001','authenticated','authenticated','policy-effective-maker@example.invalid','','{}','{}',now(),now()),
 ('cccccccc-7800-4000-8000-000000000002','authenticated','authenticated','policy-effective-viewer@example.invalid','','{}','{}',now(),now());
INSERT INTO public.roles(name,description) VALUES ('policy-effective-viewer','Synthetic');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r,public.permissions p WHERE r.name='policy-effective-viewer' AND p.module='policy_settings' AND p.action='view';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'cccccccc-7800-4000-8000-000000000002',id FROM public.roles WHERE name='policy-effective-viewer';
INSERT INTO public.institutional_policy_settings(
 setting_key,category,label,value_text,value_type,effective_from,effective_to,version,status,created_by,approved_by,approved_at,approval_reference
)
SELECT k,'Synthetic policy indicators',label,'configured','text',from_date,to_date,version,status,
 'cccccccc-7800-4000-8000-000000000001','cccccccc-7800-4000-8000-000000000002',
 now()+(interval '1 second'*version),'SYN-INDICATOR'
FROM (VALUES
 ('synthetic.policy.indicator','Superseded on record but effective now',CURRENT_DATE-5,NULL::date,1,'superseded'),
 ('synthetic.policy.indicator','Future on operational timeline',CURRENT_DATE+4,NULL::date,2,'active'),
 ('synthetic.policy.expiry','Expired on operational timeline',CURRENT_DATE-6,CURRENT_DATE-1,1,'active'),
 ('synthetic.policy.replacement','Older replaced today',CURRENT_DATE-5,NULL::date,1,'superseded'),
 ('synthetic.policy.replacement','Later already in effect',CURRENT_DATE-5,NULL::date,2,'active')
) x(k,label,from_date,to_date,version,status);
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','cccccccc-7800-4000-8000-000000000002',true);
DO $indicators$
DECLARE found jsonb;
BEGIN
 SELECT jsonb_object_agg(r->>'label',r->>'effective_status') INTO found
 FROM jsonb_array_elements(public.policy_settings_list()) r WHERE r->>'category'='Synthetic policy indicators';
 IF found->>'Superseded on record but effective now' IS DISTINCT FROM 'current'
 OR found->>'Future on operational timeline' IS DISTINCT FROM 'scheduled'
 OR found->>'Expired on operational timeline' IS DISTINCT FROM 'expired'
 OR found->>'Older replaced today' IS DISTINCT FROM 'replaced'
 OR found->>'Later already in effect' IS DISTINCT FROM 'current' THEN
  RAISE EXCEPTION 'Effective-date indicators do not agree with operational policy timeline: %',found;
 END IF;
END $indicators$;
RESET ROLE;
ROLLBACK;
