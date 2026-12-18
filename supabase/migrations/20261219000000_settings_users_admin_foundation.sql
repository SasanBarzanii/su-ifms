-- Settings & Users: secure administration foundation.
-- Privileged routines live in a non-exposed schema. Public RPC wrappers are
-- SECURITY INVOKER and only delegate after the private routine checks auth.uid()
-- and the caller's database-backed permissions.

CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon;
GRANT USAGE ON SCHEMA private TO authenticated;

INSERT INTO public.permissions (module, action, description)
VALUES
  ('users', 'view', 'View registered users and their assigned roles.'),
  ('users', 'manage', 'Assign and revoke user roles.'),
  ('roles', 'view', 'View roles and permission definitions.'),
  ('roles', 'manage', 'Create roles and manage role permissions.'),
  ('settings', 'manage', 'Perform privileged system administration, including granting administrative permissions.')
ON CONFLICT (module, action) DO UPDATE
SET description = EXCLUDED.description;

CREATE OR REPLACE FUNCTION private.admin_require_permission(
  p_module text,
  p_action text
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.';
  END IF;
  IF NOT public.has_permission(p_module, p_action) THEN
    RAISE EXCEPTION 'You do not have permission to perform this administration action.';
  END IF;
END;
$function$;
ALTER FUNCTION private.admin_require_permission(text, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.admin_require_permission(text, text)
  FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION private.admin_list_users()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT public.has_permission('users', 'view')
     AND NOT public.has_permission('users', 'manage') THEN
    RAISE EXCEPTION 'You do not have permission to view registered users.';
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'user_id', u.id,
        'email', u.email,
        'created_at', u.created_at,
        'last_sign_in_at', u.last_sign_in_at,
        'full_name', p.full_name,
        'preferred_language', p.preferred_language,
        'roles', COALESCE((
          SELECT jsonb_agg(jsonb_build_object('id', r.id, 'name', r.name) ORDER BY r.name)
          FROM public.user_roles ur
          JOIN public.roles r ON r.id = ur.role_id
          WHERE ur.user_id = u.id
        ), '[]'::jsonb)
      )
      ORDER BY u.created_at DESC, u.id
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM (
    SELECT id, email, created_at, last_sign_in_at
    FROM auth.users
    ORDER BY created_at DESC, id
    LIMIT 200
  ) u
  LEFT JOIN public.profiles p ON p.user_id = u.id;

  RETURN v_result;
END;
$function$;
ALTER FUNCTION private.admin_list_users() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.admin_list_users() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.admin_list_users() TO authenticated;

CREATE OR REPLACE FUNCTION private.admin_list_roles()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT public.has_permission('roles', 'view')
     AND NOT public.has_permission('roles', 'manage') THEN
    RAISE EXCEPTION 'You do not have permission to view roles.';
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', r.id,
        'name', r.name,
        'description', r.description,
        'is_system_role', r.is_system_role,
        'created_at', r.created_at,
        'permissions', COALESCE((
          SELECT jsonb_agg(
            jsonb_build_object('id', p.id, 'module', p.module, 'action', p.action, 'description', p.description)
            ORDER BY p.module, p.action
          )
          FROM public.role_permissions rp
          JOIN public.permissions p ON p.id = rp.permission_id
          WHERE rp.role_id = r.id
        ), '[]'::jsonb)
      )
      ORDER BY r.is_system_role DESC, r.name
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM public.roles r;

  RETURN v_result;
END;
$function$;
ALTER FUNCTION private.admin_list_roles() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.admin_list_roles() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.admin_list_roles() TO authenticated;

CREATE OR REPLACE FUNCTION private.admin_list_permissions()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_result jsonb;
BEGIN
  IF NOT public.has_permission('roles', 'view')
     AND NOT public.has_permission('roles', 'manage') THEN
    RAISE EXCEPTION 'You do not have permission to view permission definitions.';
  END IF;
  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object('id', id, 'module', module, 'action', action, 'description', description)
      ORDER BY module, action
    ),
    '[]'::jsonb
  )
  INTO v_result
  FROM public.permissions;
  RETURN v_result;
END;
$function$;
ALTER FUNCTION private.admin_list_permissions() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.admin_list_permissions() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.admin_list_permissions() TO authenticated;

CREATE OR REPLACE FUNCTION private.admin_create_role(
  p_name text,
  p_description text DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_id uuid;
BEGIN
  PERFORM private.admin_require_permission('roles', 'manage');
  PERFORM pg_catalog.pg_advisory_xact_lock(81422061);
  PERFORM private.admin_require_permission('roles', 'manage');
  PERFORM pg_catalog.pg_advisory_xact_lock(81422061);
  PERFORM private.admin_require_permission('roles', 'manage');
  IF p_name IS NULL OR length(btrim(p_name)) NOT BETWEEN 2 AND 100 THEN
    RAISE EXCEPTION 'Role name must contain between 2 and 100 characters.';
  END IF;

  INSERT INTO public.roles (name, description, is_system_role)
  VALUES (btrim(p_name), NULLIF(btrim(p_description), ''), false)
  RETURNING id INTO v_id;

  INSERT INTO public.audit_logs (user_id, action, module, table_name, record_id, description, new_values)
  VALUES (
    (SELECT auth.uid()), 'create', 'settings_users', 'roles', v_id,
    'Created a custom role.',
    jsonb_build_object('name', btrim(p_name), 'description', NULLIF(btrim(p_description), ''))
  );
  RETURN v_id;
END;
$function$;
ALTER FUNCTION private.admin_create_role(text, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.admin_create_role(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.admin_create_role(text, text) TO authenticated;

CREATE OR REPLACE FUNCTION private.admin_update_role(
  p_role_id uuid,
  p_name text,
  p_description text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_old public.roles%ROWTYPE;
BEGIN
  PERFORM private.admin_require_permission('roles', 'manage');
  IF p_name IS NULL OR length(btrim(p_name)) NOT BETWEEN 2 AND 100 THEN
    RAISE EXCEPTION 'Role name must contain between 2 and 100 characters.';
  END IF;

  SELECT * INTO v_old FROM public.roles WHERE id = p_role_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Role not found.'; END IF;
  IF v_old.is_system_role THEN
    RAISE EXCEPTION 'System roles are protected and cannot be renamed or edited.';
  END IF;

  UPDATE public.roles
  SET name = btrim(p_name), description = NULLIF(btrim(p_description), '')
  WHERE id = p_role_id;

  INSERT INTO public.audit_logs (user_id, action, module, table_name, record_id, description, old_values, new_values)
  VALUES (
    (SELECT auth.uid()), 'update', 'settings_users', 'roles', p_role_id,
    'Updated a custom role.',
    jsonb_build_object('name', v_old.name, 'description', v_old.description),
    jsonb_build_object('name', btrim(p_name), 'description', NULLIF(btrim(p_description), ''))
  );
END;
$function$;
ALTER FUNCTION private.admin_update_role(uuid, text, text) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.admin_update_role(uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.admin_update_role(uuid, text, text) TO authenticated;

CREATE OR REPLACE FUNCTION private.admin_set_role_permissions(
  p_role_id uuid,
  p_permission_ids uuid[]
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_old_ids uuid[];
  v_sensitive_count integer;
  v_new_ids uuid[];
  v_protected_permission record;
BEGIN
  PERFORM private.admin_require_permission('roles', 'manage');
  IF p_permission_ids IS NULL THEN
    RAISE EXCEPTION 'Permission list is required; pass an empty array to remove all permissions.';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(81422061);
  -- Recheck after taking the shared lock so a concurrent permission revocation
  -- cannot leave this request authorized by a stale pre-lock permission check.
  PERFORM private.admin_require_permission('roles', 'manage');
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_role_id::text, 0));
  PERFORM 1 FROM public.roles WHERE id = p_role_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Role not found.'; END IF;
  IF (SELECT is_system_role FROM public.roles WHERE id = p_role_id) THEN
    RAISE EXCEPTION 'System role permissions are protected.';
  END IF;

  SELECT COALESCE(array_agg(permission_id ORDER BY permission_id), ARRAY[]::uuid[])
  INTO v_old_ids
  FROM public.role_permissions WHERE role_id = p_role_id;

  SELECT COALESCE(array_agg(DISTINCT x ORDER BY x), ARRAY[]::uuid[])
  INTO v_new_ids
  FROM unnest(p_permission_ids) AS x;

  IF pg_catalog.array_position(p_permission_ids, NULL) IS NOT NULL THEN
    RAISE EXCEPTION 'Null permission identifiers are not allowed.';
  END IF;
  IF cardinality(v_new_ids) <> cardinality(p_permission_ids) THEN
    RAISE EXCEPTION 'Duplicate permission identifiers are not allowed.';
  END IF;

  IF EXISTS (
    SELECT 1 FROM unnest(v_new_ids) AS requested(id)
    LEFT JOIN public.permissions p ON p.id = requested.id
    WHERE p.id IS NULL
  ) THEN
    RAISE EXCEPTION 'One or more selected permissions do not exist.';
  END IF;

  SELECT count(*) INTO v_sensitive_count
  FROM public.permissions
  WHERE (id = ANY(v_new_ids) OR id = ANY(v_old_ids))
    AND (
      (module = 'roles' AND action = 'manage')
      OR (module = 'users' AND action = 'manage')
      OR (module = 'settings' AND action = 'manage')
    );
  IF v_sensitive_count > 0 THEN
    PERFORM private.admin_require_permission('settings', 'manage');
  END IF;

  IF EXISTS (SELECT 1 FROM public.user_roles WHERE role_id = p_role_id) THEN
    FOR v_protected_permission IN
      SELECT module, action
      FROM public.permissions
      WHERE id = ANY(v_old_ids)
        AND (
          (module = 'roles' AND action = 'manage')
          OR (module = 'users' AND action = 'manage')
          OR (module = 'settings' AND action = 'manage')
        )
    LOOP
      IF NOT EXISTS (
        SELECT 1
        FROM unnest(v_new_ids) AS requested(id)
        JOIN public.permissions p ON p.id = requested.id
        WHERE p.module = v_protected_permission.module
          AND p.action = v_protected_permission.action
      )
      AND NOT EXISTS (
        SELECT 1
        FROM public.user_roles ur
        JOIN public.role_permissions rp ON rp.role_id = ur.role_id
        JOIN public.permissions p ON p.id = rp.permission_id
        WHERE ur.role_id <> p_role_id
          AND p.module = v_protected_permission.module
          AND p.action = v_protected_permission.action
      ) THEN
        RAISE EXCEPTION 'Cannot remove the final active % capability from an assigned role.',
          v_protected_permission.module || '.' || v_protected_permission.action;
      END IF;
    END LOOP;
  END IF;

  DELETE FROM public.role_permissions WHERE role_id = p_role_id;
  INSERT INTO public.role_permissions (role_id, permission_id)
  SELECT p_role_id, id FROM unnest(v_new_ids) AS requested(id);

  INSERT INTO public.audit_logs (user_id, action, module, table_name, record_id, description, old_values, new_values)
  VALUES (
    (SELECT auth.uid()), 'update_permissions', 'settings_users', 'role_permissions', p_role_id,
    'Replaced permissions for a custom role.',
    jsonb_build_object('permission_ids', to_jsonb(v_old_ids)),
    jsonb_build_object('permission_ids', to_jsonb(v_new_ids))
  );
END;
$function$;
ALTER FUNCTION private.admin_set_role_permissions(uuid, uuid[]) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.admin_set_role_permissions(uuid, uuid[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.admin_set_role_permissions(uuid, uuid[]) TO authenticated;

CREATE OR REPLACE FUNCTION private.admin_assign_user_role(
  p_user_id uuid,
  p_role_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_sensitive boolean;
BEGIN
  PERFORM private.admin_require_permission('users', 'manage');
  PERFORM private.admin_require_permission('roles', 'manage');
  IF p_user_id IS NULL OR p_role_id IS NULL THEN
    RAISE EXCEPTION 'User and role are required.';
  END IF;
  IF p_user_id = (SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Administrators cannot assign roles to themselves.';
  END IF;
  PERFORM pg_catalog.pg_advisory_xact_lock(81422061);
  PERFORM private.admin_require_permission('users', 'manage');
  PERFORM private.admin_require_permission('roles', 'manage');
  IF NOT EXISTS (SELECT 1 FROM auth.users WHERE id = p_user_id) THEN
    RAISE EXCEPTION 'Target user was not found.';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.roles WHERE id = p_role_id) THEN
    RAISE EXCEPTION 'Role was not found.';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = p_role_id
      AND (
        (p.module = 'roles' AND p.action = 'manage')
        OR (p.module = 'users' AND p.action = 'manage')
        OR (p.module = 'settings' AND p.action = 'manage')
      )
  ) INTO v_sensitive;

  IF v_sensitive THEN
    PERFORM private.admin_require_permission('settings', 'manage');
  END IF;

  INSERT INTO public.user_roles (user_id, role_id)
  VALUES (p_user_id, p_role_id)
  ON CONFLICT (user_id, role_id) DO NOTHING;

  IF FOUND THEN
    INSERT INTO public.audit_logs (user_id, action, module, table_name, record_id, description, new_values)
    VALUES (
      (SELECT auth.uid()), 'assign_role', 'settings_users', 'user_roles', p_user_id,
      'Assigned a role to a user.',
      jsonb_build_object('role_id', p_role_id)
    );
  END IF;
END;
$function$;
ALTER FUNCTION private.admin_assign_user_role(uuid, uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.admin_assign_user_role(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.admin_assign_user_role(uuid, uuid) TO authenticated;

CREATE OR REPLACE FUNCTION private.admin_revoke_user_role(
  p_user_id uuid,
  p_role_id uuid
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_role_admin boolean;
  v_sensitive boolean;
BEGIN
  PERFORM private.admin_require_permission('users', 'manage');
  PERFORM private.admin_require_permission('roles', 'manage');
  IF p_user_id IS NULL OR p_role_id IS NULL THEN
    RAISE EXCEPTION 'User and role are required.';
  END IF;
  IF p_user_id = (SELECT auth.uid()) THEN
    RAISE EXCEPTION 'Administrators cannot revoke their own roles.';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(81422061);
  PERFORM private.admin_require_permission('users', 'manage');
  PERFORM private.admin_require_permission('roles', 'manage');
  SELECT EXISTS (
    SELECT 1
    FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = p_role_id
      AND (
        (p.module = 'roles' AND p.action = 'manage')
        OR (p.module = 'users' AND p.action = 'manage')
        OR (p.module = 'settings' AND p.action = 'manage')
      )
  ) INTO v_sensitive;
  IF v_sensitive THEN
    PERFORM private.admin_require_permission('settings', 'manage');
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM public.role_permissions rp
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE rp.role_id = p_role_id
      AND p.module = 'roles' AND p.action = 'manage'
  ) INTO v_role_admin;

  IF NOT EXISTS (
    SELECT 1 FROM public.user_roles
    WHERE user_id = p_user_id AND role_id = p_role_id
  ) THEN
    RETURN;
  END IF;

  IF v_role_admin AND NOT EXISTS (
    SELECT 1
    FROM public.user_roles ur
    JOIN public.role_permissions rp ON rp.role_id = ur.role_id
    JOIN public.permissions p ON p.id = rp.permission_id
    WHERE ur.user_id <> p_user_id
      AND p.module = 'roles' AND p.action = 'manage'
  ) THEN
    RAISE EXCEPTION 'The final administrator role assignment cannot be revoked.';
  END IF;

  DELETE FROM public.user_roles WHERE user_id = p_user_id AND role_id = p_role_id;

  INSERT INTO public.audit_logs (user_id, action, module, table_name, record_id, description, old_values)
  VALUES (
    (SELECT auth.uid()), 'revoke_role', 'settings_users', 'user_roles', p_user_id,
    'Revoked a role from a user.',
    jsonb_build_object('role_id', p_role_id)
  );
END;
$function$;
ALTER FUNCTION private.admin_revoke_user_role(uuid, uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.admin_revoke_user_role(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION private.admin_revoke_user_role(uuid, uuid) TO authenticated;

-- Public RPC surface: invoker-only delegators. The implementation and access
-- to auth.users remain in the non-exposed private schema.
CREATE OR REPLACE FUNCTION public.admin_list_users()
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $function$ SELECT private.admin_list_users() $function$;
CREATE OR REPLACE FUNCTION public.admin_list_roles()
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $function$ SELECT private.admin_list_roles() $function$;
CREATE OR REPLACE FUNCTION public.admin_list_permissions()
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $function$ SELECT private.admin_list_permissions() $function$;
CREATE OR REPLACE FUNCTION public.admin_create_role(p_name text, p_description text DEFAULT NULL)
RETURNS uuid LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $function$ SELECT private.admin_create_role(p_name, p_description) $function$;
CREATE OR REPLACE FUNCTION public.admin_update_role(p_role_id uuid, p_name text, p_description text DEFAULT NULL)
RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $function$ SELECT private.admin_update_role(p_role_id, p_name, p_description) $function$;
CREATE OR REPLACE FUNCTION public.admin_set_role_permissions(p_role_id uuid, p_permission_ids uuid[])
RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $function$ SELECT private.admin_set_role_permissions(p_role_id, p_permission_ids) $function$;
CREATE OR REPLACE FUNCTION public.admin_assign_user_role(p_user_id uuid, p_role_id uuid)
RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $function$ SELECT private.admin_assign_user_role(p_user_id, p_role_id) $function$;
CREATE OR REPLACE FUNCTION public.admin_revoke_user_role(p_user_id uuid, p_role_id uuid)
RETURNS void LANGUAGE sql SECURITY INVOKER SET search_path = ''
AS $function$ SELECT private.admin_revoke_user_role(p_user_id, p_role_id) $function$;

REVOKE ALL ON FUNCTION public.admin_list_users() FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.admin_list_roles() FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.admin_list_permissions() FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.admin_create_role(text, text) FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.admin_update_role(uuid, text, text) FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.admin_set_role_permissions(uuid, uuid[]) FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.admin_assign_user_role(uuid, uuid) FROM PUBLIC, anon, service_role;
REVOKE ALL ON FUNCTION public.admin_revoke_user_role(uuid, uuid) FROM PUBLIC, anon, service_role;

GRANT EXECUTE ON FUNCTION public.admin_list_users() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_roles() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_permissions() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_create_role(text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_update_role(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_role_permissions(uuid, uuid[]) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_assign_user_role(uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_revoke_user_role(uuid, uuid) TO authenticated;

NOTIFY pgrst, 'reload schema';
