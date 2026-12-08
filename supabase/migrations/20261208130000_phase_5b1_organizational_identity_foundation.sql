-- Phase 5B.1: empty, owner-controlled organizational identity foundation.
-- No University units/types are seeded. recorded_at is provenance only; it is
-- not an effective date and does not select a current/as-of version.

CREATE TABLE public.organizational_unit_types (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  type_code text NOT NULL,
  display_name text NOT NULL,
  description text NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizational_unit_types_pkey PRIMARY KEY (id),
  CONSTRAINT organizational_unit_types_type_code_key UNIQUE (type_code),
  CONSTRAINT organizational_unit_types_type_code_nonblank_check
    CHECK (length(btrim(type_code)) > 0),
  CONSTRAINT organizational_unit_types_display_name_nonblank_check
    CHECK (length(btrim(display_name)) > 0)
);

CREATE TABLE public.organizational_units (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT organizational_units_pkey PRIMARY KEY (id)
);

CREATE TABLE public.organizational_unit_versions (
  id uuid NOT NULL DEFAULT gen_random_uuid(),
  organizational_unit_id uuid NOT NULL,
  organizational_unit_type_id uuid NOT NULL,
  unit_code text NULL,
  unit_name text NOT NULL,
  parent_version_id uuid NULL,
  recorded_at timestamptz NOT NULL DEFAULT now(),
  recorded_by uuid NULL,
  CONSTRAINT organizational_unit_versions_pkey PRIMARY KEY (id),
  CONSTRAINT organizational_unit_versions_unit_fkey
    FOREIGN KEY (organizational_unit_id)
    REFERENCES public.organizational_units (id)
    ON DELETE RESTRICT,
  CONSTRAINT organizational_unit_versions_type_fkey
    FOREIGN KEY (organizational_unit_type_id)
    REFERENCES public.organizational_unit_types (id)
    ON DELETE RESTRICT,
  CONSTRAINT organizational_unit_versions_parent_fkey
    FOREIGN KEY (parent_version_id)
    REFERENCES public.organizational_unit_versions (id)
    ON DELETE RESTRICT,
  CONSTRAINT organizational_unit_versions_recorded_by_fkey
    FOREIGN KEY (recorded_by)
    REFERENCES auth.users (id)
    ON DELETE RESTRICT,
  CONSTRAINT organizational_unit_versions_unit_name_nonblank_check
    CHECK (length(btrim(unit_name)) > 0),
  CONSTRAINT organizational_unit_versions_unit_code_nonblank_check
    CHECK (unit_code IS NULL OR length(btrim(unit_code)) > 0)
);

CREATE INDEX organizational_unit_versions_unit_recorded_idx
  ON public.organizational_unit_versions
  (organizational_unit_id, recorded_at DESC);

CREATE INDEX organizational_unit_versions_type_idx
  ON public.organizational_unit_versions (organizational_unit_type_id);

CREATE INDEX organizational_unit_versions_parent_idx
  ON public.organizational_unit_versions (parent_version_id);

CREATE FUNCTION public.prevent_organizational_unit_type_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Organizational unit types are immutable; append a new type record.';
END;
$function$;

REVOKE ALL ON FUNCTION public.prevent_organizational_unit_type_mutation()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER organizational_unit_types_immutable
BEFORE UPDATE OR DELETE ON public.organizational_unit_types
FOR EACH ROW
EXECUTE FUNCTION public.prevent_organizational_unit_type_mutation();

CREATE FUNCTION public.validate_organizational_unit_version_parent()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
DECLARE
  v_contains_same_unit boolean;
BEGIN
  IF NEW.parent_version_id IS NULL THEN
    RETURN NEW;
  END IF;

  -- A parent snapshot from the same stable unit would make the unit its own
  -- ancestor. The recursive check also rejects a re-parenting cycle across
  -- snapshots while leaving all parent/type relationships generic.
  WITH RECURSIVE parent_chain AS (
    SELECT
      parent.organizational_unit_id,
      parent.parent_version_id
    FROM public.organizational_unit_versions AS parent
    WHERE parent.id = NEW.parent_version_id

    UNION ALL

    SELECT
      ancestor.organizational_unit_id,
      ancestor.parent_version_id
    FROM public.organizational_unit_versions AS ancestor
    INNER JOIN parent_chain
      ON ancestor.id = parent_chain.parent_version_id
  )
  SELECT EXISTS (
    SELECT 1
    FROM parent_chain
    WHERE organizational_unit_id = NEW.organizational_unit_id
  )
  INTO v_contains_same_unit;

  IF v_contains_same_unit THEN
    RAISE EXCEPTION 'An organizational unit version cannot be its own ancestor.';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.validate_organizational_unit_version_parent()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER organizational_unit_versions_validate_parent
BEFORE INSERT ON public.organizational_unit_versions
FOR EACH ROW
EXECUTE FUNCTION public.validate_organizational_unit_version_parent();

CREATE FUNCTION public.prevent_organizational_unit_version_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $function$
BEGIN
  RAISE EXCEPTION 'Organizational unit snapshots are immutable; append a new snapshot.';
END;
$function$;

REVOKE ALL ON FUNCTION public.prevent_organizational_unit_version_mutation()
  FROM PUBLIC, anon, authenticated, service_role;

CREATE TRIGGER organizational_unit_versions_immutable
BEFORE UPDATE OR DELETE ON public.organizational_unit_versions
FOR EACH ROW
EXECUTE FUNCTION public.prevent_organizational_unit_version_mutation();

ALTER TABLE public.organizational_unit_types ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizational_unit_types FORCE ROW LEVEL SECURITY;
ALTER TABLE public.organizational_units ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizational_units FORCE ROW LEVEL SECURITY;
ALTER TABLE public.organizational_unit_versions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.organizational_unit_versions FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.organizational_unit_types
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON TABLE public.organizational_units
  FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON TABLE public.organizational_unit_versions
  FROM PUBLIC, anon, authenticated, service_role;

-- Intentionally no policies, grants, permission definitions, or role mappings.
-- With no rows inserted here, all three tables remain empty after migration.
