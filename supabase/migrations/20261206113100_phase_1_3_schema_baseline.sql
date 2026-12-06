-- Pre-Phase-4 SU-IFMS schema baseline from authoritative PostgreSQL metadata.
-- No application rows or current sequence state are included.
SET search_path TO public, auth;

-- Public schema owner and ACL.
ALTER SCHEMA public OWNER TO pg_database_owner;
SET ROLE pg_database_owner;
REVOKE ALL PRIVILEGES ON SCHEMA public FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT USAGE, CREATE ON SCHEMA public TO pg_database_owner;
GRANT USAGE ON SCHEMA public TO PUBLIC, postgres, anon, authenticated, service_role;
RESET ROLE;

-- Public application tables and verified constraints.
CREATE TABLE public.accounting_periods (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    period_name varchar(100) NOT NULL,
    financial_year varchar(20) NOT NULL,
    period_type varchar(20) NOT NULL,
    start_date date NOT NULL,
    end_date date NOT NULL,
    status varchar(20) NOT NULL DEFAULT 'open',
    closed_by uuid NULL,
    closed_at timestamptz NULL,
    created_by uuid NULL DEFAULT auth.uid(),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT accounting_periods_period_type_check CHECK (period_type::text = ANY (ARRAY['monthly'::character varying, 'quarterly'::character varying, 'annual'::character varying]::text[])),
    CONSTRAINT accounting_periods_pkey PRIMARY KEY (id),
    CONSTRAINT accounting_periods_status_check CHECK (status::text = ANY (ARRAY['open'::character varying, 'closed'::character varying, 'locked'::character varying]::text[])),
    CONSTRAINT unique_period_name UNIQUE (period_name, financial_year),
    CONSTRAINT valid_period_dates CHECK (end_date >= start_date),
    CONSTRAINT accounting_periods_closed_by_fkey FOREIGN KEY (closed_by) REFERENCES auth.users(id),
    CONSTRAINT accounting_periods_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id)
);

CREATE TABLE public.audit_logs (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    user_id uuid NULL,
    action varchar(50) NOT NULL,
    module varchar(50) NOT NULL,
    table_name varchar(100) NULL,
    record_id uuid NULL,
    description text NULL,
    old_values jsonb NULL,
    new_values jsonb NULL,
    ip_address inet NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT audit_logs_pkey PRIMARY KEY (id),
    CONSTRAINT audit_logs_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE SET NULL
);

CREATE TABLE public.chart_of_accounts (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    account_code varchar(30) NOT NULL,
    account_name varchar(200) NOT NULL,
    account_name_ku varchar(200) NULL,
    account_name_ar varchar(200) NULL,
    account_type varchar(20) NOT NULL,
    normal_balance varchar(10) NOT NULL,
    parent_id uuid NULL,
    description text NULL,
    is_postable boolean NOT NULL DEFAULT true,
    is_active boolean NOT NULL DEFAULT true,
    created_by uuid NULL DEFAULT auth.uid(),
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT account_not_own_parent CHECK (parent_id IS NULL OR parent_id <> id),
    CONSTRAINT chart_of_accounts_account_code_key UNIQUE (account_code),
    CONSTRAINT chart_of_accounts_account_type_check CHECK (account_type::text = ANY (ARRAY['asset'::character varying, 'liability'::character varying, 'equity'::character varying, 'revenue'::character varying, 'expense'::character varying]::text[])),
    CONSTRAINT chart_of_accounts_normal_balance_check CHECK (normal_balance::text = ANY (ARRAY['debit'::character varying, 'credit'::character varying]::text[])),
    CONSTRAINT chart_of_accounts_pkey PRIMARY KEY (id),
    CONSTRAINT chart_of_accounts_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id),
    CONSTRAINT chart_of_accounts_parent_id_fkey FOREIGN KEY (parent_id) REFERENCES chart_of_accounts(id) ON DELETE RESTRICT
);

CREATE TABLE public.journal_entries (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    entry_number varchar(50) NOT NULL,
    entry_date date NOT NULL,
    description text NOT NULL,
    reference_number varchar(100) NULL,
    status varchar(20) NOT NULL DEFAULT 'draft',
    created_by uuid NOT NULL DEFAULT auth.uid(),
    approved_by uuid NULL,
    posted_at timestamptz NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    accounting_period_id uuid NULL,
    CONSTRAINT journal_entries_entry_number_key UNIQUE (entry_number),
    CONSTRAINT journal_entries_pkey PRIMARY KEY (id),
    CONSTRAINT journal_entries_status_check CHECK (status::text = ANY (ARRAY['draft'::character varying, 'submitted'::character varying, 'posted'::character varying, 'reversed'::character varying]::text[])),
    CONSTRAINT journal_entries_accounting_period_id_fkey FOREIGN KEY (accounting_period_id) REFERENCES accounting_periods(id) ON DELETE RESTRICT,
    CONSTRAINT journal_entries_approved_by_fkey FOREIGN KEY (approved_by) REFERENCES auth.users(id),
    CONSTRAINT journal_entries_created_by_fkey FOREIGN KEY (created_by) REFERENCES auth.users(id)
);

CREATE TABLE public.journal_entry_lines (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    journal_entry_id uuid NOT NULL,
    line_number integer NOT NULL,
    account_id uuid NOT NULL,
    description text NULL,
    debit numeric(20,2) NOT NULL DEFAULT 0,
    credit numeric(20,2) NOT NULL DEFAULT 0,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT journal_entry_lines_credit_check CHECK (credit >= 0::numeric),
    CONSTRAINT journal_entry_lines_debit_check CHECK (debit >= 0::numeric),
    CONSTRAINT journal_entry_lines_pkey PRIMARY KEY (id),
    CONSTRAINT line_one_side_only CHECK (debit > 0::numeric AND credit = 0::numeric OR credit > 0::numeric AND debit = 0::numeric),
    CONSTRAINT unique_entry_line UNIQUE (journal_entry_id, line_number),
    CONSTRAINT journal_entry_lines_account_id_fkey FOREIGN KEY (account_id) REFERENCES chart_of_accounts(id) ON DELETE RESTRICT,
    CONSTRAINT journal_entry_lines_journal_entry_id_fkey FOREIGN KEY (journal_entry_id) REFERENCES journal_entries(id) ON DELETE RESTRICT
);

CREATE TABLE public.permissions (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    module text NOT NULL,
    action text NOT NULL,
    description text NULL,
    CONSTRAINT permissions_module_action_key UNIQUE (module, action),
    CONSTRAINT permissions_pkey PRIMARY KEY (id)
);

CREATE TABLE public.profiles (
    user_id uuid NOT NULL,
    full_name text NOT NULL,
    preferred_language text NOT NULL DEFAULT 'en',
    created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT profiles_pkey PRIMARY KEY (user_id),
    CONSTRAINT profiles_preferred_language_check CHECK (preferred_language = ANY (ARRAY['en'::text, 'ku'::text, 'ar'::text])),
    CONSTRAINT profiles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE
);

CREATE TABLE public.roles (
    id uuid NOT NULL DEFAULT gen_random_uuid(),
    name text NOT NULL,
    description text NULL,
    is_system_role boolean NOT NULL DEFAULT false,
    created_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT roles_name_key UNIQUE (name),
    CONSTRAINT roles_pkey PRIMARY KEY (id)
);

CREATE TABLE public.role_permissions (
    role_id uuid NOT NULL,
    permission_id uuid NOT NULL,
    CONSTRAINT role_permissions_pkey PRIMARY KEY (role_id, permission_id),
    CONSTRAINT role_permissions_permission_id_fkey FOREIGN KEY (permission_id) REFERENCES permissions(id) ON DELETE CASCADE,
    CONSTRAINT role_permissions_role_id_fkey FOREIGN KEY (role_id) REFERENCES roles(id) ON DELETE CASCADE
);

CREATE TABLE public.user_roles (
    user_id uuid NOT NULL,
    role_id uuid NOT NULL,
    assigned_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT user_roles_pkey PRIMARY KEY (user_id, role_id),
    CONSTRAINT user_roles_role_id_fkey FOREIGN KEY (role_id) REFERENCES roles(id) ON DELETE RESTRICT,
    CONSTRAINT user_roles_user_id_fkey FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE
);

-- Exact sequence definition; it has no OWNED BY dependency.
CREATE SEQUENCE public.journal_entry_number_seq AS bigint INCREMENT BY 1 MINVALUE 1 MAXVALUE 9223372036854775807 START WITH 1 CACHE 1 NO CYCLE;
ALTER SEQUENCE public.journal_entry_number_seq OWNER TO postgres;

-- Standalone indexes only.
CREATE INDEX idx_accounting_period_dates ON public.accounting_periods USING btree (start_date, end_date);
CREATE INDEX idx_accounting_period_status ON public.accounting_periods USING btree (status);
CREATE INDEX idx_audit_logs_created ON public.audit_logs USING btree (created_at DESC);
CREATE INDEX idx_audit_logs_module ON public.audit_logs USING btree (module);
CREATE INDEX idx_audit_logs_record ON public.audit_logs USING btree (table_name, record_id);
CREATE INDEX idx_audit_logs_user ON public.audit_logs USING btree (user_id);
CREATE INDEX idx_coa_active ON public.chart_of_accounts USING btree (is_active);
CREATE INDEX idx_coa_parent ON public.chart_of_accounts USING btree (parent_id);
CREATE INDEX idx_coa_type ON public.chart_of_accounts USING btree (account_type);
CREATE INDEX idx_journal_entry_date ON public.journal_entries USING btree (entry_date);
CREATE INDEX idx_journal_entry_status ON public.journal_entries USING btree (status);
CREATE INDEX journal_entries_accounting_period_idx ON public.journal_entries USING btree (accounting_period_id);
CREATE INDEX idx_journal_lines_account ON public.journal_entry_lines USING btree (account_id);
CREATE INDEX idx_journal_lines_entry ON public.journal_entry_lines USING btree (journal_entry_id);

-- Verified routine definitions.
CREATE OR REPLACE FUNCTION public.has_permission(p_module text, p_action text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1
    FROM public.user_roles ur
    JOIN public.role_permissions rp
      ON rp.role_id = ur.role_id
    JOIN public.permissions p
      ON p.id = rp.permission_id
    WHERE ur.user_id = (SELECT auth.uid())
      AND p.module = p_module
      AND p.action = p_action
  );
$function$;
ALTER FUNCTION public.has_permission(text,text) OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.validate_journal_entry_balance(p_journal_entry_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
    v_total_debit NUMERIC(20,2);
    v_total_credit NUMERIC(20,2);
    v_line_count INTEGER;
BEGIN
    SELECT
        COALESCE(SUM(debit), 0),
        COALESCE(SUM(credit), 0),
        COUNT(*)
    INTO
        v_total_debit,
        v_total_credit,
        v_line_count
    FROM public.journal_entry_lines
    WHERE journal_entry_id = p_journal_entry_id;

    RETURN
        v_line_count >= 2
        AND v_total_debit > 0
        AND v_total_credit > 0
        AND v_total_debit = v_total_credit;
END;
$function$;
ALTER FUNCTION public.validate_journal_entry_balance(uuid) OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.create_journal_entry(p_entry_date date, p_description text, p_reference_number text, p_accounting_period_id uuid, p_lines jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
  v_entry_id UUID;
  v_entry_number TEXT;
  v_line JSONB;
  v_account_id UUID;
  v_debit NUMERIC(20,2);
  v_credit NUMERIC(20,2);
  v_total_debit NUMERIC(20,2) := 0;
  v_total_credit NUMERIC(20,2) := 0;
  v_line_number INTEGER := 0;
  v_period_status TEXT;
  v_period_start DATE;
  v_period_end DATE;
  v_account_count INTEGER;
BEGIN
  IF (SELECT auth.uid()) IS NULL THEN
    RAISE EXCEPTION 'Authentication is required.';
  END IF;

  IF NOT public.has_permission('accounting', 'create') THEN
    RAISE EXCEPTION 'You do not have permission to create journal entries.';
  END IF;

  IF p_entry_date IS NULL THEN
    RAISE EXCEPTION 'Journal entry date is required.';
  END IF;

  IF p_description IS NULL OR btrim(p_description) = '' THEN
    RAISE EXCEPTION 'Journal entry description is required.';
  END IF;

  IF p_lines IS NULL
     OR jsonb_typeof(p_lines) <> 'array'
     OR jsonb_array_length(p_lines) < 2 THEN
    RAISE EXCEPTION 'At least two journal lines are required.';
  END IF;

  IF p_accounting_period_id IS NOT NULL THEN
    SELECT status, start_date, end_date
    INTO v_period_status, v_period_start, v_period_end
    FROM public.accounting_periods
    WHERE id = p_accounting_period_id
    FOR UPDATE;

    IF NOT FOUND OR v_period_status <> 'open' THEN
      RAISE EXCEPTION 'The selected accounting period is not open.';
    END IF;

    IF p_entry_date < v_period_start
       OR p_entry_date > v_period_end THEN
      RAISE EXCEPTION 'Journal date is outside the selected accounting period.';
    END IF;
  END IF;

  -- Validate every line and its account.
  FOR v_line IN
    SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number := v_line_number + 1;

    IF jsonb_typeof(v_line) <> 'object' THEN
      RAISE EXCEPTION 'Each journal line must be an object.';
    END IF;

    IF COALESCE(v_line->>'account_id', '') = '' THEN
      RAISE EXCEPTION 'Account is required on journal line %.', v_line_number;
    END IF;

    BEGIN
      v_account_id := (v_line->>'account_id')::UUID;
      v_debit := COALESCE((v_line->>'debit')::NUMERIC, 0);
      v_credit := COALESCE((v_line->>'credit')::NUMERIC, 0);
    EXCEPTION WHEN OTHERS THEN
      RAISE EXCEPTION 'Invalid account or amount on journal line %.', v_line_number;
    END;

    IF v_debit < 0 OR v_credit < 0 THEN
      RAISE EXCEPTION 'Negative amounts are not allowed.';
    END IF;

    IF (v_debit > 0 AND v_credit > 0)
       OR (v_debit = 0 AND v_credit = 0) THEN
      RAISE EXCEPTION
        'Each line must have either a debit or a credit amount.';
    END IF;

    SELECT COUNT(*)
    INTO v_account_count
    FROM public.chart_of_accounts
    WHERE id = v_account_id
      AND is_active = true
      AND is_postable = true;

    IF v_account_count <> 1 THEN
      RAISE EXCEPTION
        'Journal line % references an inactive, non-postable, or unavailable account.',
        v_line_number;
    END IF;

    v_total_debit := v_total_debit + v_debit;
    v_total_credit := v_total_credit + v_credit;
  END LOOP;

  IF v_total_debit <= 0
     OR v_total_debit <> v_total_credit THEN
    RAISE EXCEPTION
      'Journal entry must have equal debit and credit totals greater than zero.';
  END IF;

  -- Generate a unique reference number.
  v_entry_number :=
    'JE-' ||
    to_char(p_entry_date, 'YYYYMM') ||
    '-' ||
    lpad(nextval('public.journal_entry_number_seq')::TEXT, 6, '0');

  -- Create the journal header.
  INSERT INTO public.journal_entries (
    entry_number,
    entry_date,
    description,
    reference_number,
    status,
    accounting_period_id,
    created_by
  )
  VALUES (
    v_entry_number,
    p_entry_date,
    btrim(p_description),
    NULLIF(btrim(p_reference_number), ''),
    'draft',
    p_accounting_period_id,
    (SELECT auth.uid())
  )
  RETURNING id INTO v_entry_id;

  -- Create all journal lines.
  v_line_number := 0;

  FOR v_line IN
    SELECT value FROM jsonb_array_elements(p_lines)
  LOOP
    v_line_number := v_line_number + 1;

    INSERT INTO public.journal_entry_lines (
      journal_entry_id,
      line_number,
      account_id,
      description,
      debit,
      credit
    )
    VALUES (
      v_entry_id,
      v_line_number,
      (v_line->>'account_id')::UUID,
      NULLIF(btrim(v_line->>'description'), ''),
      COALESCE((v_line->>'debit')::NUMERIC, 0),
      COALESCE((v_line->>'credit')::NUMERIC, 0)
    );
  END LOOP;

  RETURN v_entry_id;
END;
$function$;
ALTER FUNCTION public.create_journal_entry(date,text,text,uuid,jsonb) OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.enforce_accounting_period_lifecycle()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
    -- A locked period cannot be changed.
    IF OLD.status = 'locked' THEN
        RAISE EXCEPTION
            'Locked accounting periods cannot be modified.';
    END IF;

    -- Do not allow clients to change closure metadata directly.
    IF OLD.status = 'open'
       AND NEW.status = 'open' THEN

        IF NEW.closed_by IS DISTINCT FROM OLD.closed_by
           OR NEW.closed_at IS DISTINCT FROM OLD.closed_at THEN
            RAISE EXCEPTION
                'Closure metadata is managed automatically.';
        END IF;

        RETURN NEW;
    END IF;

    -- Closing an open period.
    IF OLD.status = 'open'
       AND NEW.status = 'closed' THEN

        IF EXISTS (
            SELECT 1
            FROM public.journal_entries je
            WHERE je.accounting_period_id = OLD.id
              AND je.status IN ('draft', 'submitted')
        ) THEN
            RAISE EXCEPTION
                'Cannot close this period: draft or submitted journal entries remain.';
        END IF;

        IF (SELECT auth.uid()) IS NULL THEN
            RAISE EXCEPTION
                'An authenticated user is required to close a period.';
        END IF;

        NEW.closed_by := (SELECT auth.uid());
        NEW.closed_at := NOW();

        RETURN NEW;
    END IF;

    -- Locking a closed period.
    IF OLD.status = 'closed'
       AND NEW.status = 'locked' THEN

        IF NEW.period_name IS DISTINCT FROM OLD.period_name
           OR NEW.financial_year IS DISTINCT FROM OLD.financial_year
           OR NEW.period_type IS DISTINCT FROM OLD.period_type
           OR NEW.start_date IS DISTINCT FROM OLD.start_date
           OR NEW.end_date IS DISTINCT FROM OLD.end_date
           OR NEW.created_by IS DISTINCT FROM OLD.created_by
           OR NEW.created_at IS DISTINCT FROM OLD.created_at
           OR NEW.closed_by IS DISTINCT FROM OLD.closed_by
           OR NEW.closed_at IS DISTINCT FROM OLD.closed_at THEN
            RAISE EXCEPTION
                'Period details cannot be changed when locking a closed period.';
        END IF;

        RETURN NEW;
    END IF;

    RAISE EXCEPTION
        'Invalid accounting period status transition: % to %.',
        OLD.status,
        NEW.status;
END;
$function$;
ALTER FUNCTION public.enforce_accounting_period_lifecycle() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.enforce_journal_entry_balance()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
  v_period_status TEXT;
  v_period_start DATE;
  v_period_end DATE;
BEGIN

  -- Posted and reversed entries cannot be modified.
  IF OLD.status IN ('posted', 'reversed') THEN
    RAISE EXCEPTION
      'Posted or reversed journal entries cannot be modified.';
  END IF;

  -- Draft remains a draft: allow business-field corrections only.
  IF OLD.status = 'draft'
     AND NEW.status = 'draft' THEN

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.created_by IS DISTINCT FROM OLD.created_by
       OR NEW.created_at IS DISTINCT FROM OLD.created_at
       OR NEW.approved_by IS DISTINCT FROM OLD.approved_by
       OR NEW.posted_at IS DISTINCT FROM OLD.posted_at THEN

      RAISE EXCEPTION
        'Protected journal entry fields cannot be changed.';
    END IF;

    NEW.updated_at := NOW();

    RETURN NEW;
  END IF;

  -- Draft -> Submitted.
  IF OLD.status = 'draft'
     AND NEW.status = 'submitted' THEN

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.entry_number IS DISTINCT FROM OLD.entry_number
       OR NEW.entry_date IS DISTINCT FROM OLD.entry_date
       OR NEW.description IS DISTINCT FROM OLD.description
       OR NEW.reference_number IS DISTINCT FROM OLD.reference_number
       OR NEW.created_by IS DISTINCT FROM OLD.created_by
       OR NEW.accounting_period_id IS DISTINCT FROM OLD.accounting_period_id
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN

      RAISE EXCEPTION
        'Save draft changes before submitting the journal entry.';
    END IF;

    IF NEW.approved_by IS NOT NULL
       OR NEW.posted_at IS NOT NULL THEN
      RAISE EXCEPTION
        'A submitted entry cannot contain approval or posting metadata.';
    END IF;

    IF NEW.accounting_period_id IS NULL THEN
      RAISE EXCEPTION
        'Assign an accounting period before submitting.';
    END IF;

    SELECT status, start_date, end_date
    INTO v_period_status, v_period_start, v_period_end
    FROM public.accounting_periods
    WHERE id = NEW.accounting_period_id
    FOR UPDATE;

    IF NOT FOUND OR v_period_status <> 'open' THEN
      RAISE EXCEPTION
        'Submission requires an existing open accounting period.';
    END IF;

    IF NEW.entry_date < v_period_start
       OR NEW.entry_date > v_period_end THEN
      RAISE EXCEPTION
        'Journal date is outside the accounting period.';
    END IF;

    IF NOT public.validate_journal_entry_balance(NEW.id) THEN
      RAISE EXCEPTION
        'Cannot submit: at least two lines and equal debit and credit totals are required.';
    END IF;

    NEW.updated_at := NOW();

    RETURN NEW;
  END IF;

  -- Submitted -> Posted.
  IF OLD.status = 'submitted'
     AND NEW.status = 'posted' THEN

    IF NOT public.has_permission('accounting', 'approve') THEN
      RAISE EXCEPTION
        'You do not have permission to approve journal entries.';
    END IF;

    IF NEW.id IS DISTINCT FROM OLD.id
       OR NEW.entry_number IS DISTINCT FROM OLD.entry_number
       OR NEW.entry_date IS DISTINCT FROM OLD.entry_date
       OR NEW.description IS DISTINCT FROM OLD.description
       OR NEW.reference_number IS DISTINCT FROM OLD.reference_number
       OR NEW.created_by IS DISTINCT FROM OLD.created_by
       OR NEW.accounting_period_id IS DISTINCT FROM OLD.accounting_period_id
       OR NEW.created_at IS DISTINCT FROM OLD.created_at THEN

      RAISE EXCEPTION
        'Submitted journal details cannot be changed during posting.';
    END IF;

    SELECT status, start_date, end_date
    INTO v_period_status, v_period_start, v_period_end
    FROM public.accounting_periods
    WHERE id = NEW.accounting_period_id
    FOR UPDATE;

    IF NOT FOUND OR v_period_status <> 'open' THEN
      RAISE EXCEPTION
        'Cannot post: the accounting period is not open.';
    END IF;

    IF NEW.entry_date < v_period_start
       OR NEW.entry_date > v_period_end THEN
      RAISE EXCEPTION
        'Journal date is outside the accounting period.';
    END IF;

    IF NOT public.validate_journal_entry_balance(NEW.id) THEN
      RAISE EXCEPTION
        'Cannot post: journal entry is not balanced.';
    END IF;

    NEW.approved_by := (SELECT auth.uid());
    NEW.posted_at := NOW();
    NEW.updated_at := NOW();

    RETURN NEW;
  END IF;

  -- Reversal requires a separate authorized workflow.
  IF NEW.status = 'reversed' THEN
    RAISE EXCEPTION
      'Use the authorized reversal workflow.';
  END IF;

  RAISE EXCEPTION
    'Invalid journal status transition: % to %.',
    OLD.status,
    NEW.status;

END;
$function$;
ALTER FUNCTION public.enforce_journal_entry_balance() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.enforce_journal_lines_draft_only()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    v_entry_id UUID;
    v_status TEXT;
BEGIN
    IF TG_OP = 'UPDATE'
       AND NEW.journal_entry_id IS DISTINCT FROM OLD.journal_entry_id
    THEN
        RAISE EXCEPTION
            'Moving journal lines between entries is not permitted.';
    END IF;

    IF TG_OP = 'DELETE' THEN
        v_entry_id := OLD.journal_entry_id;
    ELSE
        v_entry_id := NEW.journal_entry_id;
    END IF;

    SELECT status::text
    INTO v_status
    FROM public.journal_entries
    WHERE id = v_entry_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'The parent journal entry does not exist.';
    END IF;

    IF v_status <> 'draft' THEN
        RAISE EXCEPTION
            'Journal lines can only be changed while the entry is in draft status.';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.enforce_journal_lines_draft_only() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.enforce_new_accounting_period()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
    IF NEW.status <> 'open' THEN
        RAISE EXCEPTION
            'New accounting periods must start in open status.';
    END IF;

    IF NEW.closed_by IS NOT NULL
       OR NEW.closed_at IS NOT NULL THEN
        RAISE EXCEPTION
            'New accounting periods cannot have closure metadata.';
    END IF;

    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.enforce_new_accounting_period() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.enforce_new_journal_entry()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
    IF NEW.status <> 'draft' THEN
        RAISE EXCEPTION
            'New journal entries must start in draft status.';
    END IF;

    IF NEW.approved_by IS NOT NULL
       OR NEW.posted_at IS NOT NULL THEN
        RAISE EXCEPTION
            'New journal entries cannot have approval or posting metadata.';
    END IF;

    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.enforce_new_journal_entry() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  INSERT INTO public.profiles (
    user_id,
    full_name,
    preferred_language,
    created_at,
    updated_at
  )
  VALUES (
    NEW.id,
    COALESCE(
      NULLIF(NEW.raw_user_meta_data ->> 'full_name', ''),
      split_part(COALESCE(NEW.email, 'New User'), '@', 1)
    ),
    COALESCE(
      NULLIF(NEW.raw_user_meta_data ->> 'preferred_language', ''),
      'en'
    ),
    now(),
    now()
  )
  ON CONFLICT (user_id) DO NOTHING;

  RETURN NEW;
END;
$function$;
ALTER FUNCTION public.handle_new_user() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.prevent_audit_log_changes()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
    RAISE EXCEPTION
        'Audit records cannot be modified or deleted.';
END;
$function$;
ALTER FUNCTION public.prevent_audit_log_changes() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.prevent_coa_hierarchy_cycles()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    v_cycle_exists BOOLEAN;
BEGIN
    -- Serialize hierarchy changes.
    PERFORM pg_advisory_xact_lock(72819431);

    -- Root accounts are allowed.
    IF NEW.parent_id IS NULL THEN
        RETURN NEW;
    END IF;

    -- An account cannot be its own parent.
    IF NEW.parent_id = NEW.id THEN
        RAISE EXCEPTION
            'An account cannot be its own parent.';
    END IF;

    -- Check whether the proposed parent is already
    -- somewhere below this account.
    WITH RECURSIVE descendants(id, parent_id) AS (
        SELECT id, parent_id
        FROM public.chart_of_accounts
        WHERE parent_id = NEW.id

        UNION

        SELECT child.id, child.parent_id
        FROM public.chart_of_accounts child
        JOIN descendants d
            ON child.parent_id = d.id
    )
    SELECT EXISTS (
        SELECT 1
        FROM descendants
        WHERE id = NEW.parent_id
    )
    INTO v_cycle_exists;

    IF v_cycle_exists THEN
        RAISE EXCEPTION
            'Circular account hierarchy is not allowed.';
    END IF;

    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.prevent_coa_hierarchy_cycles() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.record_accounting_audit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
    v_old_values JSONB;
    v_new_values JSONB;
    v_record_id UUID;
    v_action TEXT;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_action := 'INSERT';
        v_new_values := to_jsonb(NEW);
        v_record_id := NEW.id;

    ELSIF TG_OP = 'UPDATE' THEN
        v_action := 'UPDATE';
        v_old_values := to_jsonb(OLD);
        v_new_values := to_jsonb(NEW);
        v_record_id := NEW.id;

    ELSIF TG_OP = 'DELETE' THEN
        v_action := 'DELETE';
        v_old_values := to_jsonb(OLD);
        v_record_id := OLD.id;
    END IF;

    INSERT INTO public.audit_logs (
        user_id,
        action,
        module,
        table_name,
        record_id,
        description,
        old_values,
        new_values
    )
    VALUES (
        auth.uid(),
        v_action,
        'accounting',
        TG_TABLE_NAME,
        v_record_id,
        v_action || ' operation on ' || TG_TABLE_NAME,
        v_old_values,
        v_new_values
    );

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.record_accounting_audit() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.update_accounting_period_timestamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.update_accounting_period_timestamp() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.update_coa_timestamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.update_coa_timestamp() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.validate_coa_parent_type()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    v_parent_type TEXT;
    v_has_mismatched_children BOOLEAN;
BEGIN
    -- Check that existing children match this account's type.
    SELECT EXISTS (
        SELECT 1
        FROM public.chart_of_accounts
        WHERE parent_id = NEW.id
          AND account_type <> NEW.account_type
    )
    INTO v_has_mismatched_children;

    IF v_has_mismatched_children THEN
        RAISE EXCEPTION
            'Cannot change account type: existing child accounts have a different type.';
    END IF;

    -- Root accounts have no parent to validate.
    IF NEW.parent_id IS NULL THEN
        RETURN NEW;
    END IF;

    -- Check the selected parent.
    SELECT account_type
    INTO v_parent_type
    FROM public.chart_of_accounts
    WHERE id = NEW.parent_id
    FOR SHARE;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'The selected parent account does not exist.';
    END IF;

    IF NEW.account_type <> v_parent_type THEN
        RAISE EXCEPTION
            'Parent and child accounts must have the same account type.';
    END IF;

    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.validate_coa_parent_type() OWNER TO postgres;

CREATE OR REPLACE FUNCTION public.validate_coa_postable_hierarchy()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    v_has_children BOOLEAN;
    v_parent_postable BOOLEAN;
BEGIN
    -- A parent with children cannot be postable.
    SELECT EXISTS (
        SELECT 1
        FROM public.chart_of_accounts
        WHERE parent_id = NEW.id
    )
    INTO v_has_children;

    IF NEW.is_postable AND v_has_children THEN
        RAISE EXCEPTION
            'An account with child accounts cannot be postable.';
    END IF;

    -- A postable account cannot receive a new child.
    IF NEW.parent_id IS NOT NULL THEN
        SELECT is_postable
        INTO v_parent_postable
        FROM public.chart_of_accounts
        WHERE id = NEW.parent_id
        FOR SHARE;

        IF NOT FOUND THEN
            RAISE EXCEPTION
                'The selected parent account does not exist.';
        END IF;

        IF v_parent_postable THEN
            RAISE EXCEPTION
                'A postable account cannot have child accounts.';
        END IF;
    END IF;

    RETURN NEW;
END;
$function$;
ALTER FUNCTION public.validate_coa_postable_hierarchy() OWNER TO postgres;

-- Exact function EXECUTE ACLs.
REVOKE ALL PRIVILEGES ON FUNCTION public.has_permission(text,text) FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.has_permission(text,text) TO postgres;
GRANT EXECUTE ON FUNCTION public.has_permission(text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_permission(text,text) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_journal_entry_balance(uuid) FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.validate_journal_entry_balance(uuid) TO postgres;
GRANT EXECUTE ON FUNCTION public.validate_journal_entry_balance(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.validate_journal_entry_balance(uuid) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.create_journal_entry(date,text,text,uuid,jsonb) FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_journal_entry(date,text,text,uuid,jsonb) TO postgres;
GRANT EXECUTE ON FUNCTION public.create_journal_entry(date,text,text,uuid,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_journal_entry(date,text,text,uuid,jsonb) TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.enforce_accounting_period_lifecycle() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.enforce_accounting_period_lifecycle() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.enforce_accounting_period_lifecycle() TO postgres;
GRANT EXECUTE ON FUNCTION public.enforce_accounting_period_lifecycle() TO anon;
GRANT EXECUTE ON FUNCTION public.enforce_accounting_period_lifecycle() TO authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_accounting_period_lifecycle() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.enforce_journal_entry_balance() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.enforce_journal_entry_balance() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.enforce_journal_entry_balance() TO postgres;
GRANT EXECUTE ON FUNCTION public.enforce_journal_entry_balance() TO anon;
GRANT EXECUTE ON FUNCTION public.enforce_journal_entry_balance() TO authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_journal_entry_balance() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.enforce_journal_lines_draft_only() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.enforce_journal_lines_draft_only() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.enforce_journal_lines_draft_only() TO postgres;
GRANT EXECUTE ON FUNCTION public.enforce_journal_lines_draft_only() TO anon;
GRANT EXECUTE ON FUNCTION public.enforce_journal_lines_draft_only() TO authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_journal_lines_draft_only() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.enforce_new_accounting_period() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.enforce_new_accounting_period() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.enforce_new_accounting_period() TO postgres;
GRANT EXECUTE ON FUNCTION public.enforce_new_accounting_period() TO anon;
GRANT EXECUTE ON FUNCTION public.enforce_new_accounting_period() TO authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_new_accounting_period() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.enforce_new_journal_entry() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.enforce_new_journal_entry() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.enforce_new_journal_entry() TO postgres;
GRANT EXECUTE ON FUNCTION public.enforce_new_journal_entry() TO anon;
GRANT EXECUTE ON FUNCTION public.enforce_new_journal_entry() TO authenticated;
GRANT EXECUTE ON FUNCTION public.enforce_new_journal_entry() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.handle_new_user() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.handle_new_user() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.handle_new_user() TO postgres;
GRANT EXECUTE ON FUNCTION public.handle_new_user() TO anon;
GRANT EXECUTE ON FUNCTION public.handle_new_user() TO authenticated;
GRANT EXECUTE ON FUNCTION public.handle_new_user() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.prevent_audit_log_changes() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.prevent_audit_log_changes() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.prevent_audit_log_changes() TO postgres;
GRANT EXECUTE ON FUNCTION public.prevent_audit_log_changes() TO anon;
GRANT EXECUTE ON FUNCTION public.prevent_audit_log_changes() TO authenticated;
GRANT EXECUTE ON FUNCTION public.prevent_audit_log_changes() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.prevent_coa_hierarchy_cycles() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.prevent_coa_hierarchy_cycles() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.prevent_coa_hierarchy_cycles() TO postgres;
GRANT EXECUTE ON FUNCTION public.prevent_coa_hierarchy_cycles() TO anon;
GRANT EXECUTE ON FUNCTION public.prevent_coa_hierarchy_cycles() TO authenticated;
GRANT EXECUTE ON FUNCTION public.prevent_coa_hierarchy_cycles() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.record_accounting_audit() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.record_accounting_audit() TO postgres;
REVOKE ALL PRIVILEGES ON FUNCTION public.update_accounting_period_timestamp() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_accounting_period_timestamp() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_accounting_period_timestamp() TO postgres;
GRANT EXECUTE ON FUNCTION public.update_accounting_period_timestamp() TO anon;
GRANT EXECUTE ON FUNCTION public.update_accounting_period_timestamp() TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_accounting_period_timestamp() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.update_coa_timestamp() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.update_coa_timestamp() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.update_coa_timestamp() TO postgres;
GRANT EXECUTE ON FUNCTION public.update_coa_timestamp() TO anon;
GRANT EXECUTE ON FUNCTION public.update_coa_timestamp() TO authenticated;
GRANT EXECUTE ON FUNCTION public.update_coa_timestamp() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_coa_parent_type() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.validate_coa_parent_type() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.validate_coa_parent_type() TO postgres;
GRANT EXECUTE ON FUNCTION public.validate_coa_parent_type() TO anon;
GRANT EXECUTE ON FUNCTION public.validate_coa_parent_type() TO authenticated;
GRANT EXECUTE ON FUNCTION public.validate_coa_parent_type() TO service_role;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_coa_postable_hierarchy() FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.validate_coa_postable_hierarchy() TO PUBLIC;
GRANT EXECUTE ON FUNCTION public.validate_coa_postable_hierarchy() TO postgres;
GRANT EXECUTE ON FUNCTION public.validate_coa_postable_hierarchy() TO anon;
GRANT EXECUTE ON FUNCTION public.validate_coa_postable_hierarchy() TO authenticated;
GRANT EXECUTE ON FUNCTION public.validate_coa_postable_hierarchy() TO service_role;

-- Triggers are enabled in ORIGIN mode.
CREATE TRIGGER accounting_periods_updated_at BEFORE UPDATE ON public.accounting_periods FOR EACH ROW EXECUTE FUNCTION public.update_accounting_period_timestamp();
ALTER TABLE public.accounting_periods ENABLE TRIGGER accounting_periods_updated_at;
CREATE TRIGGER audit_accounting_periods AFTER INSERT OR DELETE OR UPDATE ON public.accounting_periods FOR EACH ROW EXECUTE FUNCTION public.record_accounting_audit();
ALTER TABLE public.accounting_periods ENABLE TRIGGER audit_accounting_periods;
CREATE TRIGGER enforce_accounting_period_lifecycle BEFORE UPDATE ON public.accounting_periods FOR EACH ROW EXECUTE FUNCTION public.enforce_accounting_period_lifecycle();
ALTER TABLE public.accounting_periods ENABLE TRIGGER enforce_accounting_period_lifecycle;
CREATE TRIGGER enforce_new_accounting_period BEFORE INSERT ON public.accounting_periods FOR EACH ROW EXECUTE FUNCTION public.enforce_new_accounting_period();
ALTER TABLE public.accounting_periods ENABLE TRIGGER enforce_new_accounting_period;
CREATE TRIGGER audit_logs_immutable BEFORE DELETE OR UPDATE ON public.audit_logs FOR EACH ROW EXECUTE FUNCTION public.prevent_audit_log_changes();
ALTER TABLE public.audit_logs ENABLE TRIGGER audit_logs_immutable;
CREATE TRIGGER audit_chart_of_accounts AFTER INSERT OR DELETE OR UPDATE ON public.chart_of_accounts FOR EACH ROW EXECUTE FUNCTION public.record_accounting_audit();
ALTER TABLE public.chart_of_accounts ENABLE TRIGGER audit_chart_of_accounts;
CREATE TRIGGER chart_of_accounts_updated_at BEFORE UPDATE ON public.chart_of_accounts FOR EACH ROW EXECUTE FUNCTION public.update_coa_timestamp();
ALTER TABLE public.chart_of_accounts ENABLE TRIGGER chart_of_accounts_updated_at;
CREATE TRIGGER prevent_coa_hierarchy_cycles BEFORE INSERT OR UPDATE ON public.chart_of_accounts FOR EACH ROW EXECUTE FUNCTION public.prevent_coa_hierarchy_cycles();
ALTER TABLE public.chart_of_accounts ENABLE TRIGGER prevent_coa_hierarchy_cycles;
CREATE TRIGGER validate_coa_parent_type BEFORE INSERT OR UPDATE OF parent_id, account_type ON public.chart_of_accounts FOR EACH ROW EXECUTE FUNCTION public.validate_coa_parent_type();
ALTER TABLE public.chart_of_accounts ENABLE TRIGGER validate_coa_parent_type;
CREATE TRIGGER validate_coa_postable_hierarchy BEFORE INSERT OR UPDATE OF parent_id, is_postable ON public.chart_of_accounts FOR EACH ROW EXECUTE FUNCTION public.validate_coa_postable_hierarchy();
ALTER TABLE public.chart_of_accounts ENABLE TRIGGER validate_coa_postable_hierarchy;
CREATE TRIGGER audit_journal_entries AFTER INSERT OR DELETE OR UPDATE ON public.journal_entries FOR EACH ROW EXECUTE FUNCTION public.record_accounting_audit();
ALTER TABLE public.journal_entries ENABLE TRIGGER audit_journal_entries;
CREATE TRIGGER enforce_new_journal_entry BEFORE INSERT ON public.journal_entries FOR EACH ROW EXECUTE FUNCTION public.enforce_new_journal_entry();
ALTER TABLE public.journal_entries ENABLE TRIGGER enforce_new_journal_entry;
CREATE TRIGGER journal_entry_balance_check BEFORE UPDATE ON public.journal_entries FOR EACH ROW EXECUTE FUNCTION public.enforce_journal_entry_balance();
ALTER TABLE public.journal_entries ENABLE TRIGGER journal_entry_balance_check;
CREATE TRIGGER audit_journal_entry_lines AFTER INSERT OR DELETE OR UPDATE ON public.journal_entry_lines FOR EACH ROW EXECUTE FUNCTION public.record_accounting_audit();
ALTER TABLE public.journal_entry_lines ENABLE TRIGGER audit_journal_entry_lines;
CREATE TRIGGER journal_entry_lines_draft_only BEFORE INSERT OR DELETE OR UPDATE ON public.journal_entry_lines FOR EACH ROW EXECUTE FUNCTION public.enforce_journal_lines_draft_only();
ALTER TABLE public.journal_entry_lines ENABLE TRIGGER journal_entry_lines_draft_only;
CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- RLS is enabled and not forced on all public application tables.
ALTER TABLE public.accounting_periods ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.accounting_periods NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.chart_of_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.chart_of_accounts NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.journal_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_entries NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.journal_entry_lines ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.journal_entry_lines NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.permissions NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.role_permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.role_permissions NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.roles NO FORCE ROW LEVEL SECURITY;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_roles NO FORCE ROW LEVEL SECURITY;

-- Exact verified policies.
CREATE POLICY "periods_insert_permission" ON public.accounting_periods AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission('accounting'::text, 'create'::text));
CREATE POLICY "periods_select_permission" ON public.accounting_periods AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission('accounting'::text, 'view'::text));
CREATE POLICY "periods_update_permission" ON public.accounting_periods AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission('accounting'::text, 'close_period'::text)) WITH CHECK (has_permission('accounting'::text, 'close_period'::text));
CREATE POLICY "audit_logs_select_permission" ON public.audit_logs AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission('audit'::text, 'view'::text));
CREATE POLICY "coa_delete_permission" ON public.chart_of_accounts AS PERMISSIVE FOR DELETE TO authenticated USING (has_permission('accounting'::text, 'delete'::text));
CREATE POLICY "coa_insert_permission" ON public.chart_of_accounts AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission('accounting'::text, 'create'::text));
CREATE POLICY "coa_select_permission" ON public.chart_of_accounts AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission('accounting'::text, 'view'::text));
CREATE POLICY "coa_update_permission" ON public.chart_of_accounts AS PERMISSIVE FOR UPDATE TO authenticated USING (has_permission('accounting'::text, 'edit'::text)) WITH CHECK (has_permission('accounting'::text, 'edit'::text));
CREATE POLICY "journal_insert_permission" ON public.journal_entries AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK (has_permission('accounting'::text, 'create'::text));
CREATE POLICY "journal_select_permission" ON public.journal_entries AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission('accounting'::text, 'view'::text));
CREATE POLICY "journal_update_permission" ON public.journal_entries AS PERMISSIVE FOR UPDATE TO authenticated USING ((has_permission('accounting'::text, 'edit'::text) OR (has_permission('accounting'::text, 'approve'::text) AND ((status)::text = 'submitted'::text)))) WITH CHECK ((has_permission('accounting'::text, 'edit'::text) OR (has_permission('accounting'::text, 'approve'::text) AND ((status)::text = 'posted'::text))));
CREATE POLICY "journal_lines_delete_permission" ON public.journal_entry_lines AS PERMISSIVE FOR DELETE TO authenticated USING ((has_permission('accounting'::text, 'edit'::text) AND (EXISTS ( SELECT 1
   FROM journal_entries je
  WHERE ((je.id = journal_entry_lines.journal_entry_id) AND ((je.status)::text = 'draft'::text))))));
CREATE POLICY "journal_lines_insert_permission" ON public.journal_entry_lines AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK ((has_permission('accounting'::text, 'create'::text) AND (EXISTS ( SELECT 1
   FROM journal_entries je
  WHERE ((je.id = journal_entry_lines.journal_entry_id) AND ((je.status)::text = 'draft'::text))))));
CREATE POLICY "journal_lines_select_permission" ON public.journal_entry_lines AS PERMISSIVE FOR SELECT TO authenticated USING (has_permission('accounting'::text, 'view'::text));
CREATE POLICY "journal_lines_update_permission" ON public.journal_entry_lines AS PERMISSIVE FOR UPDATE TO authenticated USING ((has_permission('accounting'::text, 'edit'::text) AND (EXISTS ( SELECT 1
   FROM journal_entries je
  WHERE ((je.id = journal_entry_lines.journal_entry_id) AND ((je.status)::text = 'draft'::text)))))) WITH CHECK ((has_permission('accounting'::text, 'edit'::text) AND (EXISTS ( SELECT 1
   FROM journal_entries je
  WHERE ((je.id = journal_entry_lines.journal_entry_id) AND ((je.status)::text = 'draft'::text))))));
CREATE POLICY "Authenticated users can view permissions" ON public.permissions AS PERMISSIVE FOR SELECT TO authenticated USING (true);
CREATE POLICY "Users can create their own profile" ON public.profiles AS PERMISSIVE FOR INSERT TO authenticated WITH CHECK ((auth.uid() = user_id));
CREATE POLICY "Users can update their own profile" ON public.profiles AS PERMISSIVE FOR UPDATE TO authenticated USING ((auth.uid() = user_id)) WITH CHECK ((auth.uid() = user_id));
CREATE POLICY "Users can view their own profile" ON public.profiles AS PERMISSIVE FOR SELECT TO authenticated USING ((auth.uid() = user_id));
CREATE POLICY "Authenticated users can view role permissions" ON public.role_permissions AS PERMISSIVE FOR SELECT TO authenticated USING (true);
CREATE POLICY "Authenticated users can view roles" ON public.roles AS PERMISSIVE FOR SELECT TO authenticated USING (true);
CREATE POLICY "Users can view their own role assignments" ON public.user_roles AS PERMISSIVE FOR SELECT TO authenticated USING ((( SELECT auth.uid() AS uid) = user_id));

-- Relation ACLs; no explicit column ACLs were recovered.
REVOKE ALL PRIVILEGES ON TABLE public.accounting_periods FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.accounting_periods TO postgres;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.accounting_periods TO service_role;
GRANT INSERT, SELECT, UPDATE ON TABLE public.accounting_periods TO authenticated;
REVOKE ALL PRIVILEGES ON TABLE public.audit_logs FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.audit_logs TO postgres;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.audit_logs TO service_role;
GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.audit_logs TO anon;
GRANT SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.audit_logs TO authenticated;
REVOKE ALL PRIVILEGES ON TABLE public.chart_of_accounts FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.chart_of_accounts TO postgres;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.chart_of_accounts TO service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, MAINTAIN ON TABLE public.chart_of_accounts TO authenticated;
REVOKE ALL PRIVILEGES ON TABLE public.journal_entries FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.journal_entries TO postgres;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.journal_entries TO service_role;
GRANT INSERT, SELECT, UPDATE ON TABLE public.journal_entries TO authenticated;
REVOKE ALL PRIVILEGES ON TABLE public.journal_entry_lines FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.journal_entry_lines TO postgres;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.journal_entry_lines TO service_role;
GRANT INSERT, SELECT, UPDATE, DELETE ON TABLE public.journal_entry_lines TO authenticated;
REVOKE ALL PRIVILEGES ON TABLE public.permissions FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.permissions TO postgres;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.permissions TO anon;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.permissions TO authenticated;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.permissions TO service_role;
REVOKE ALL PRIVILEGES ON TABLE public.profiles FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.profiles TO postgres;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.profiles TO anon;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.profiles TO authenticated;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.profiles TO service_role;
REVOKE ALL PRIVILEGES ON TABLE public.roles FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.roles TO postgres;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.roles TO anon;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.roles TO authenticated;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.roles TO service_role;
REVOKE ALL PRIVILEGES ON TABLE public.role_permissions FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.role_permissions TO postgres;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.role_permissions TO anon;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.role_permissions TO authenticated;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.role_permissions TO service_role;
REVOKE ALL PRIVILEGES ON TABLE public.user_roles FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.user_roles TO postgres;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.user_roles TO anon;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.user_roles TO authenticated;
GRANT INSERT, SELECT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN ON TABLE public.user_roles TO service_role;

-- Exact sequence ACL.
REVOKE ALL PRIVILEGES ON SEQUENCE public.journal_entry_number_seq FROM PUBLIC, postgres, anon, authenticated, service_role;
GRANT SELECT, UPDATE, USAGE ON SEQUENCE public.journal_entry_number_seq TO postgres, anon, authenticated, service_role;

-- DEFAULT replica identity on all ten public tables.
ALTER TABLE public.accounting_periods REPLICA IDENTITY DEFAULT;
ALTER TABLE public.audit_logs REPLICA IDENTITY DEFAULT;
ALTER TABLE public.chart_of_accounts REPLICA IDENTITY DEFAULT;
ALTER TABLE public.journal_entries REPLICA IDENTITY DEFAULT;
ALTER TABLE public.journal_entry_lines REPLICA IDENTITY DEFAULT;
ALTER TABLE public.permissions REPLICA IDENTITY DEFAULT;
ALTER TABLE public.profiles REPLICA IDENTITY DEFAULT;
ALTER TABLE public.roles REPLICA IDENTITY DEFAULT;
ALTER TABLE public.role_permissions REPLICA IDENTITY DEFAULT;
ALTER TABLE public.user_roles REPLICA IDENTITY DEFAULT;
RESET search_path;
