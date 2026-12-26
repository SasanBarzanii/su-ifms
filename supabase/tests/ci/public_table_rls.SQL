-- This nested, uppercase-extension suite is intentionally a native CI regression
-- for recursive SQL discovery as well as the repository's public-table RLS invariant.
BEGIN;
DO $verify$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_catalog.pg_class c
    JOIN pg_catalog.pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relkind IN ('r', 'p') AND NOT c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'A public-schema table lacks row-level security';
  END IF;
END
$verify$;
ROLLBACK;
