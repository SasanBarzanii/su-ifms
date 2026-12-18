\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users(id,aud,role,email,encrypted_password,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
VALUES
  ('bbbbbbbb-7000-4000-8000-000000000001','authenticated','authenticated','settings-admin@example.invalid','','{}','{}',now(),now()),
  ('bbbbbbbb-7000-4000-8000-000000000002','authenticated','authenticated','settings-manager@example.invalid','','{}','{}',now(),now()),
  ('bbbbbbbb-7000-4000-8000-000000000003','authenticated','authenticated','settings-target@example.invalid','','{}','{}',now(),now());

INSERT INTO public.permissions(module,action,description) VALUES
  ('users','view','test'),('users','manage','test'),
  ('roles','view','test'),('roles','manage','test'),
  ('settings','manage','test'),('accounting','view','test'),('audit','view','test')
ON CONFLICT(module,action) DO NOTHING;

INSERT INTO public.roles(name,description,is_system_role) VALUES
  ('settings-admin-test','synthetic administration test',false),
  ('settings-manager-test','synthetic manager without system authority',false),
  ('settings-target-test','synthetic target role',false),
  ('settings-system-test','synthetic protected system role',true);

INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id
FROM public.roles r
CROSS JOIN public.permissions p
WHERE (r.name='settings-admin-test' AND (
    (p.module='users' AND p.action IN ('view','manage'))
    OR (p.module='roles' AND p.action IN ('view','manage'))
    OR (p.module='settings' AND p.action='manage')
    OR (p.module='audit' AND p.action='view')
  ))
  OR (r.name='settings-manager-test' AND (
    (p.module='users' AND p.action IN ('view','manage'))
    OR (p.module='roles' AND p.action IN ('view','manage'))
  ));

INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-7000-4000-8000-000000000001',id FROM public.roles WHERE name='settings-admin-test';
INSERT INTO public.user_roles(user_id,role_id)
SELECT 'bbbbbbbb-7000-4000-8000-000000000002',id FROM public.roles WHERE name='settings-manager-test';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-7000-4000-8000-000000000001',true);

DO $settings_admin$
DECLARE
  v_custom_role uuid;
  v_admin_role uuid;
  v_manager_role uuid;
  v_target_role uuid;
  v_system_role uuid;
  v_accounting_permission uuid;
  v_admin_permission uuid;
  v_users jsonb;
  v_roles jsonb;
  v_permissions jsonb;
  v_rejected boolean;
BEGIN
  SELECT id INTO v_accounting_permission FROM public.permissions WHERE module='accounting' AND action='view';
  SELECT id INTO v_admin_permission FROM public.permissions WHERE module='roles' AND action='manage';
  SELECT id INTO v_admin_role FROM public.roles WHERE name='settings-admin-test';
  SELECT id INTO v_manager_role FROM public.roles WHERE name='settings-manager-test';
  SELECT id INTO v_target_role FROM public.roles WHERE name='settings-target-test';
  SELECT id INTO v_system_role FROM public.roles WHERE name='settings-system-test';

  v_users := public.admin_list_users();
  v_roles := public.admin_list_roles();
  v_permissions := public.admin_list_permissions();
  IF jsonb_array_length(v_users) < 3 OR jsonb_array_length(v_roles) < 4 OR jsonb_array_length(v_permissions) < 6 THEN
    RAISE EXCEPTION 'Authorized administration list RPCs returned incomplete data.';
  END IF;

  v_custom_role := public.admin_create_role('settings-custom-created','created by SQL regression');
  PERFORM public.admin_update_role(v_custom_role,'settings-custom-renamed','updated by SQL regression');
  PERFORM public.admin_set_role_permissions(v_custom_role, ARRAY[v_accounting_permission]);
  PERFORM public.admin_assign_user_role('bbbbbbbb-7000-4000-8000-000000000003',v_custom_role);

  v_users := public.admin_list_users();
  IF NOT EXISTS (
    SELECT 1
    FROM jsonb_array_elements(v_users) AS user_row
    CROSS JOIN LATERAL jsonb_array_elements(user_row->'roles') AS assigned_role
    WHERE user_row->>'user_id'='bbbbbbbb-7000-4000-8000-000000000003'
      AND assigned_role->>'id'=v_custom_role::text
  ) THEN
    RAISE EXCEPTION 'Authorized role assignment was not persisted.';
  END IF;
  PERFORM public.admin_revoke_user_role('bbbbbbbb-7000-4000-8000-000000000003',v_custom_role);
  v_users := public.admin_list_users();
  IF EXISTS (
    SELECT 1
    FROM jsonb_array_elements(v_users) AS user_row
    CROSS JOIN LATERAL jsonb_array_elements(user_row->'roles') AS assigned_role
    WHERE user_row->>'user_id'='bbbbbbbb-7000-4000-8000-000000000003'
      AND assigned_role->>'id'=v_custom_role::text
  ) THEN
    RAISE EXCEPTION 'Authorized role revocation was not persisted.';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.audit_logs
    WHERE module='settings_users' AND table_name='roles' AND record_id=v_custom_role AND action='create'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.audit_logs
    WHERE module='settings_users' AND table_name='user_roles'
      AND record_id='bbbbbbbb-7000-4000-8000-000000000003' AND action='assign_role'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.audit_logs
    WHERE module='settings_users' AND table_name='user_roles'
      AND record_id='bbbbbbbb-7000-4000-8000-000000000003' AND action='revoke_role'
  ) THEN
    RAISE EXCEPTION 'Role creation or assignment audit record is missing.';
  END IF;

  v_rejected := false;
  BEGIN
    PERFORM public.admin_set_role_permissions(v_system_role, ARRAY[v_accounting_permission]);
  EXCEPTION WHEN raise_exception THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'System role permission modification was accepted.'; END IF;

  -- A manager without settings.manage must not grant administrative capabilities.
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-7000-4000-8000-000000000002',true);
  v_rejected := false;
  BEGIN
    PERFORM public.admin_set_role_permissions(v_target_role, ARRAY[v_admin_permission]);
  EXCEPTION WHEN raise_exception THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'Administrative permission escalation was accepted.'; END IF;

  v_rejected := false;
  BEGIN
    PERFORM public.admin_revoke_user_role('bbbbbbbb-7000-4000-8000-000000000001',v_admin_role);
  EXCEPTION WHEN raise_exception THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'Revocation of a sensitive administrator role without settings.manage was accepted.'; END IF;

  v_rejected := false;
  BEGIN
    PERFORM public.admin_assign_user_role('bbbbbbbb-7000-4000-8000-000000000002',v_target_role);
  EXCEPTION WHEN raise_exception THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'Self-assignment of a role was accepted.'; END IF;

  -- A signed-in user without the corresponding administration permission cannot list users.
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-7000-4000-8000-000000000003',true);
  v_rejected := false;
  BEGIN
    PERFORM public.admin_list_users();
  EXCEPTION WHEN raise_exception THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'Unauthorized user listing was accepted.'; END IF;

  -- Even a system administrator cannot accidentally remove the final assigned
  -- role that grants roles.manage and lock the project out of administration.
  PERFORM set_config('request.jwt.claim.sub','bbbbbbbb-7000-4000-8000-000000000001',true);
  PERFORM public.admin_set_role_permissions(v_manager_role, ARRAY[v_accounting_permission]);
  v_rejected := false;
  BEGIN
    PERFORM public.admin_set_role_permissions(v_admin_role, ARRAY[v_accounting_permission]);
  EXCEPTION WHEN raise_exception THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'Removal of the final administrator capability was accepted.'; END IF;
END;
$settings_admin$;

-- Even authenticated users cannot write authorization tables directly.
SELECT set_config('request.jwt.claim.sub','bbbbbbbb-7000-4000-8000-000000000001',true);
DO $direct_write$
DECLARE
  v_rejected boolean := false;
  v_role_id uuid;
  v_permission_id uuid;
BEGIN
  SELECT id INTO v_role_id FROM public.roles WHERE name='settings-target-test';
  SELECT id INTO v_permission_id FROM public.permissions WHERE module='accounting' AND action='view';
  BEGIN
    INSERT INTO public.role_permissions(role_id,permission_id) VALUES(v_role_id,v_permission_id);
  EXCEPTION WHEN insufficient_privilege THEN
    v_rejected := true;
  END;
  IF NOT v_rejected THEN RAISE EXCEPTION 'Direct client write to role_permissions was accepted.'; END IF;
END;
$direct_write$;

RESET ROLE;
ROLLBACK;
