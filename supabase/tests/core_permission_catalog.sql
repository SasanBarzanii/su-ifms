\set ON_ERROR_STOP on
BEGIN;
DO $core_catalog$
BEGIN
 IF EXISTS (
   SELECT 1 FROM (VALUES
    ('accounting','view'),('accounting','create'),('accounting','edit'),
    ('accounting','delete'),('accounting','approve'),('accounting','close_period'),
    ('procurement','view'),('procurement','create')
   ) required(module,action)
   WHERE NOT EXISTS (SELECT 1 FROM public.permissions p WHERE
     p.module=required.module AND p.action=required.action)
 ) THEN RAISE EXCEPTION 'The migrated permission catalog is missing core application capabilities'; END IF;
 IF has_table_privilege('authenticated','public.permissions','INSERT')
  OR has_table_privilege('authenticated','public.role_permissions','INSERT') THEN
  RAISE EXCEPTION 'Capability catalog must not create direct authenticated grant authority';
 END IF;
END
$core_catalog$;
ROLLBACK;
