-- Keep Chart of Accounts hierarchy integrity checks independent of the
-- caller's edit permission. SELECT ... FOR SHARE is subject to UPDATE RLS
-- policies, so invoker-rights trigger functions can otherwise mistake an
-- existing parent for a missing row when the caller has create/view but not
-- edit. These trigger functions only validate invariants; the table's INSERT,
-- UPDATE and DELETE RLS policies continue to authorize application writes.

CREATE OR REPLACE FUNCTION public.prevent_coa_hierarchy_cycles()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
    v_cycle_exists BOOLEAN;
BEGIN
    PERFORM pg_catalog.pg_advisory_xact_lock(72819431);
    IF NEW.parent_id IS NULL THEN RETURN NEW; END IF;
    IF NEW.parent_id = NEW.id THEN
        RAISE EXCEPTION 'An account cannot be its own parent.';
    END IF;
    WITH RECURSIVE descendants(id, parent_id) AS (
        SELECT id, parent_id FROM public.chart_of_accounts WHERE parent_id = NEW.id
        UNION
        SELECT child.id, child.parent_id
        FROM public.chart_of_accounts AS child
        JOIN descendants AS d ON child.parent_id = d.id
    )
    SELECT EXISTS (SELECT 1 FROM descendants WHERE id = NEW.parent_id)
    INTO v_cycle_exists;
    IF v_cycle_exists THEN
        RAISE EXCEPTION 'Circular account hierarchy is not allowed.';
    END IF;
    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.prevent_coa_hierarchy_cycles() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.validate_coa_parent_type()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
    v_parent_type TEXT;
    v_has_mismatched_children BOOLEAN;
BEGIN
    SELECT EXISTS (
        SELECT 1 FROM public.chart_of_accounts
        WHERE parent_id = NEW.id AND account_type <> NEW.account_type
    ) INTO v_has_mismatched_children;
    IF v_has_mismatched_children THEN
        RAISE EXCEPTION 'Cannot change account type: existing child accounts have a different type.';
    END IF;
    IF NEW.parent_id IS NULL THEN RETURN NEW; END IF;
    SELECT account_type INTO v_parent_type
    FROM public.chart_of_accounts WHERE id = NEW.parent_id FOR SHARE;
    IF NOT FOUND THEN RAISE EXCEPTION 'The selected parent account does not exist.'; END IF;
    IF NEW.account_type <> v_parent_type THEN
        RAISE EXCEPTION 'Parent and child accounts must have the same account type.';
    END IF;
    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.validate_coa_parent_type() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.validate_coa_postable_hierarchy()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
    v_has_children BOOLEAN;
    v_parent_postable BOOLEAN;
BEGIN
    SELECT EXISTS (
        SELECT 1 FROM public.chart_of_accounts WHERE parent_id = NEW.id
    ) INTO v_has_children;
    IF NEW.is_postable AND v_has_children THEN
        RAISE EXCEPTION 'An account with child accounts cannot be postable.';
    END IF;
    IF NEW.parent_id IS NOT NULL THEN
        SELECT is_postable INTO v_parent_postable
        FROM public.chart_of_accounts WHERE id = NEW.parent_id FOR SHARE;
        IF NOT FOUND THEN RAISE EXCEPTION 'The selected parent account does not exist.'; END IF;
        IF v_parent_postable THEN
            RAISE EXCEPTION 'A postable account cannot have child accounts.';
        END IF;
    END IF;
    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.validate_coa_postable_hierarchy() OWNER TO postgres;

REVOKE ALL PRIVILEGES ON FUNCTION public.prevent_coa_hierarchy_cycles() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_coa_parent_type() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_coa_postable_hierarchy() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.prevent_coa_hierarchy_cycles() TO postgres;
GRANT EXECUTE ON FUNCTION public.validate_coa_parent_type() TO postgres;
GRANT EXECUTE ON FUNCTION public.validate_coa_postable_hierarchy() TO postgres;
