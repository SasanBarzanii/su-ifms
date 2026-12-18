# Settings & Users: first-administrator bootstrap

The Settings & Users migration deliberately creates permission definitions without assigning them to any account. No user is automatically promoted.

## Preconditions

1. Review and merge the Settings & Users code through its pull request.
2. Apply the migration to the intended Supabase environment using the normal reviewed migration process.
3. Confirm the intended administrator already exists in Supabase Auth.
4. Use the Supabase SQL Editor while signed in with a database-owner account. Never put a database-owner or service-role credential in the application.

## Controlled bootstrap SQL

Replace the email literal with the exact, verified email address of the first administrator. Run this as one transaction in the Supabase SQL Editor. The block refuses to proceed if the email is missing or duplicated, and it refuses to reuse the bootstrap system role if that role is already assigned to another identity.

```sql
BEGIN;

DO $bootstrap$
DECLARE
  v_user_id uuid;
  v_role_id uuid;
BEGIN
  SELECT id INTO STRICT v_user_id
  FROM auth.users
  WHERE lower(email) = lower('REPLACE-WITH-VERIFIED-ADMIN-EMAIL');

  SELECT id INTO v_role_id
  FROM public.roles
  WHERE name = 'System Administrator'
  FOR UPDATE;

  IF v_role_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.roles
      WHERE id = v_role_id AND is_system_role = true
    ) THEN
      RAISE EXCEPTION 'A non-system role already uses the reserved bootstrap role name.';
    END IF;
    IF EXISTS (
      SELECT 1 FROM public.user_roles
      WHERE role_id = v_role_id AND user_id <> v_user_id
    ) THEN
      RAISE EXCEPTION 'The bootstrap system role is already assigned to another identity.';
    END IF;
  ELSE
    INSERT INTO public.roles (name, description, is_system_role)
    VALUES (
      'System Administrator',
      'Initial administrator provisioned through the controlled database-owner bootstrap.',
      true
    )
    RETURNING id INTO v_role_id;
  END IF;

  INSERT INTO public.role_permissions (role_id, permission_id)
  SELECT v_role_id, p.id
  FROM public.permissions p
  WHERE (p.module, p.action) IN (
    ('users', 'view'),
    ('users', 'manage'),
    ('roles', 'view'),
    ('roles', 'manage'),
    ('settings', 'manage'),
    ('audit', 'view')
  )
  ON CONFLICT DO NOTHING;

  INSERT INTO public.user_roles (user_id, role_id)
  VALUES (v_user_id, v_role_id)
  ON CONFLICT DO NOTHING;
END;
$bootstrap$;

COMMIT;
```

After provisioning, sign in as that administrator and verify that Settings & Users appears. The application will then permit the administrator to create custom roles, configure permissions, and assign roles to other users. The database functions prevent self-assignment, protect system roles, require the separate `settings.manage` permission to grant administrative capabilities, and prevent removal of the final account with `roles.manage`.

## Important

- Do not run this template against production until the migration and its pull request have been reviewed and approved.
- Do not share the administrator email or any credentials in source control.
- This procedure creates only the initial administration role; it does not grant Tuition, accounting, payroll, or other business permissions.
- The SQL is an operator-controlled bootstrap, not an application endpoint.
