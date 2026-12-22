-- Payroll operational storage. Policy values and memberships are deliberately unseeded.
INSERT INTO public.permissions(module,action,description) VALUES
 ('payroll','view','Read payroll records in assigned organizational units'),
 ('payroll','export','Export payroll documents in assigned organizational units'),
 ('payroll','configure','Draft payroll rules and effective compensation'),
 ('payroll','prepare','Prepare payroll periods, inputs, runs and payments'),
 ('payroll','approve','Independently approve payroll configuration and workflow decisions'),
 ('payroll','settle','Confirm payroll settlement and reconcile payment records'),
 ('payroll','scope_admin','Manage independently approved payroll access and workforce mappings')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE private.payroll_scope_grants(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 org_unit_id uuid NOT NULL REFERENCES public.organizational_units(id) ON DELETE RESTRICT,
 user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','approved','revoked')),
 created_by uuid NOT NULL REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(),
 approved_by uuid REFERENCES auth.users(id), approved_at timestamptz,
 revoked_by uuid REFERENCES auth.users(id), revoked_at timestamptz,
 CHECK(created_by<>user_id AND (approved_by IS NULL OR (approved_by<>created_by AND approved_by<>user_id)))
);
CREATE UNIQUE INDEX payroll_one_active_scope ON private.payroll_scope_grants(org_unit_id,user_id) WHERE status<>'revoked';

CREATE TABLE private.payroll_unit_mappings(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 org_unit_id uuid NOT NULL REFERENCES public.organizational_units(id) ON DELETE RESTRICT,
 hr_unit_id uuid NOT NULL UNIQUE REFERENCES public.hr_organisational_units(id) ON DELETE RESTRICT,
 created_by uuid NOT NULL REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(),
 approved_by uuid REFERENCES auth.users(id), approved_at timestamptz,
 CHECK(approved_by IS NULL OR approved_by<>created_by)
);
CREATE INDEX payroll_unit_mappings_org_idx ON private.payroll_unit_mappings(org_unit_id);

CREATE FUNCTION private.payroll_permitted(p_org_unit_id uuid,p_action text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT auth.uid() IS NOT NULL AND public.has_permission('payroll',p_action)
   AND EXISTS(SELECT 1 FROM private.payroll_scope_grants g WHERE g.org_unit_id=p_org_unit_id
      AND g.user_id=auth.uid() AND g.status='approved')
$$;

CREATE TABLE public.payroll_policy_versions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 org_unit_id uuid NOT NULL REFERENCES public.organizational_units(id) ON DELETE RESTRICT,
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
 effective_from date NOT NULL,effective_to date CHECK(effective_to>=effective_from),
 version integer NOT NULL CHECK(version>0),
 configuration jsonb NOT NULL CHECK(jsonb_typeof(configuration)='object'),
 created_by uuid NOT NULL REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(),
 approved_by uuid REFERENCES auth.users(id), approved_at timestamptz,
 CHECK(approved_by IS NULL OR approved_by<>created_by),
 UNIQUE(org_unit_id,currency_code,version)
);
CREATE INDEX payroll_effective_policy ON public.payroll_policy_versions(org_unit_id,currency_code,effective_from DESC,version DESC) WHERE approved_by IS NOT NULL;

CREATE TABLE public.payroll_compensations(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 org_unit_id uuid NOT NULL REFERENCES public.organizational_units(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
 effective_from date NOT NULL,effective_to date CHECK(effective_to>=effective_from),
 grade text NOT NULL CHECK(length(btrim(grade)) BETWEEN 1 AND 120),
 rank text CHECK(length(rank)<=120), step text CHECK(length(step)<=120),
 components jsonb NOT NULL CHECK(jsonb_typeof(components)='array'),
 source_scale_id uuid,
 created_by uuid NOT NULL REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(),
 approved_by uuid REFERENCES auth.users(id), approved_at timestamptz,
 CHECK(approved_by IS NULL OR approved_by<>created_by)
);
CREATE INDEX payroll_effective_compensation ON public.payroll_compensations(org_unit_id,employee_id,currency_code,effective_from DESC) WHERE approved_by IS NOT NULL;
CREATE UNIQUE INDEX payroll_one_approval_per_compensation_start ON public.payroll_compensations(org_unit_id,employee_id,effective_from) WHERE approved_by IS NOT NULL;

CREATE TABLE public.payroll_salary_scales(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 org_unit_id uuid NOT NULL REFERENCES public.organizational_units(id) ON DELETE RESTRICT,
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
 effective_from date NOT NULL,effective_to date CHECK(effective_to>=effective_from),
 grade text NOT NULL CHECK(length(btrim(grade)) BETWEEN 1 AND 120),
 rank text NOT NULL CHECK(length(rank)<=120), step text NOT NULL CHECK(length(step)<=120),
 components jsonb NOT NULL CHECK(jsonb_typeof(components)='array'),
 created_by uuid NOT NULL REFERENCES auth.users(id),created_at timestamptz NOT NULL DEFAULT now(),
 approved_by uuid REFERENCES auth.users(id),approved_at timestamptz,
 CHECK(approved_by IS NULL OR approved_by<>created_by)
);
CREATE UNIQUE INDEX payroll_unique_scale_version ON public.payroll_salary_scales(org_unit_id,currency_code,grade,rank,step,effective_from) WHERE approved_by IS NOT NULL;
ALTER TABLE public.payroll_compensations ADD FOREIGN KEY(source_scale_id) REFERENCES public.payroll_salary_scales(id) ON DELETE RESTRICT;

CREATE TABLE public.payroll_periods(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 org_unit_id uuid NOT NULL REFERENCES public.organizational_units(id) ON DELETE RESTRICT,
 name text NOT NULL CHECK(length(btrim(name)) BETWEEN 1 AND 160),
 starts_on date NOT NULL, ends_on date NOT NULL CHECK(ends_on-starts_on BETWEEN 0 AND 365),
 status text NOT NULL DEFAULT 'open' CHECK(status IN ('open','closed')),
 created_by uuid NOT NULL REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(org_unit_id,id)
);

CREATE TABLE public.payroll_runs(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 org_unit_id uuid NOT NULL REFERENCES public.organizational_units(id) ON DELETE RESTRICT,
 period_id uuid NOT NULL,
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
 kind text NOT NULL CHECK(kind IN ('regular','supplementary','correction','final')),
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','calculated','submitted','approved','rejected',
   'finalized','payment_prepared','payment_authorized','payment_cancelled','settled','reconciled','reversed')),
 replaces_run_id uuid REFERENCES public.payroll_runs(id) ON DELETE RESTRICT,
 created_by uuid NOT NULL REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(),
 prepared_by uuid REFERENCES auth.users(id),submitted_by uuid REFERENCES auth.users(id),
 approved_by uuid REFERENCES auth.users(id), finalized_at timestamptz, settled_at timestamptz, reversed_at timestamptz,
 reversal_requested_by uuid REFERENCES auth.users(id), reversal_reason text,
 cancellation_requested_by uuid REFERENCES auth.users(id), cancellation_reason text,
 attendance_review_reference text, attendance_reviewed_by uuid REFERENCES auth.users(id),
 CHECK((kind='correction')=(replaces_run_id IS NOT NULL)),
 FOREIGN KEY(org_unit_id,period_id) REFERENCES public.payroll_periods(org_unit_id,id)
);
CREATE UNIQUE INDEX payroll_one_regular_run ON public.payroll_runs(period_id,currency_code) WHERE kind='regular';
CREATE UNIQUE INDEX payroll_one_live_replacement ON public.payroll_runs(replaces_run_id)
 WHERE replaces_run_id IS NOT NULL AND status NOT IN ('payment_cancelled','reversed');
CREATE INDEX payroll_runs_period ON public.payroll_runs(period_id,id);

CREATE TABLE public.payroll_run_inputs(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 run_id uuid NOT NULL REFERENCES public.payroll_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 component_code text NOT NULL CHECK(length(btrim(component_code)) BETWEEN 1 AND 80),
 effective_on date NOT NULL,
 amount numeric(28,8) CHECK(amount>=0),quantity numeric(28,8) CHECK(quantity>=0),
 reference text NOT NULL CHECK(length(btrim(reference)) BETWEEN 1 AND 240),
 created_by uuid NOT NULL REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(),
 approved_by uuid REFERENCES auth.users(id), approved_at timestamptz,
 voided_by uuid REFERENCES auth.users(id),voided_at timestamptz,void_reason text CHECK(length(void_reason)<=1000),
 CHECK((amount IS NULL)<>(quantity IS NULL)),
 CHECK(approved_by IS NULL OR approved_by<>created_by)
);
CREATE UNIQUE INDEX payroll_input_reference_idx ON public.payroll_run_inputs(run_id,employee_id,component_code,reference) WHERE voided_at IS NULL;
CREATE INDEX payroll_inputs_run_idx ON public.payroll_run_inputs(run_id,employee_id);

CREATE TABLE private.payroll_recovery_plans(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 org_unit_id uuid NOT NULL REFERENCES public.organizational_units(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code),
 kind text NOT NULL CHECK(kind IN ('loan','advance')),
 originated_on date NOT NULL,origination_reference text NOT NULL CHECK(length(btrim(origination_reference)) BETWEEN 1 AND 240),
 principal numeric(28,8) NOT NULL CHECK(principal>0),
 component_code text NOT NULL CHECK(component_code ~ '^[A-Za-z0-9_.-]{1,80}$'),
 created_by uuid NOT NULL REFERENCES auth.users(id),created_at timestamptz NOT NULL DEFAULT now(),
 approved_by uuid REFERENCES auth.users(id),approved_at timestamptz,
 CHECK(approved_by IS NULL OR approved_by<>created_by),
 UNIQUE(employee_id,origination_reference)
);
CREATE INDEX payroll_recovery_org_idx ON private.payroll_recovery_plans(org_unit_id,employee_id);
CREATE TABLE private.payroll_recovery_installments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 plan_id uuid NOT NULL REFERENCES private.payroll_recovery_plans(id) ON DELETE RESTRICT,
 due_on date NOT NULL,amount numeric(28,8) NOT NULL CHECK(amount>0),
 UNIQUE(plan_id,due_on)
);
ALTER TABLE public.payroll_run_inputs
 ADD COLUMN recovery_installment_id uuid REFERENCES private.payroll_recovery_installments(id) ON DELETE RESTRICT,
 ADD COLUMN historical_period_id uuid REFERENCES public.payroll_periods(id) ON DELETE RESTRICT,
 ADD CHECK(recovery_installment_id IS NULL OR historical_period_id IS NULL);
CREATE UNIQUE INDEX payroll_input_recovery_run_idx ON public.payroll_run_inputs(run_id,recovery_installment_id) WHERE recovery_installment_id IS NOT NULL AND voided_at IS NULL;

CREATE TABLE private.payroll_attendance_links(
 run_id uuid NOT NULL REFERENCES public.payroll_runs(id) ON DELETE RESTRICT,
 handoff_period_id uuid NOT NULL REFERENCES public.attendance_payroll_handoff_periods(id) ON DELETE RESTRICT,
 batch_id uuid NOT NULL REFERENCES public.attendance_payroll_handoff_batches(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 created_by uuid NOT NULL REFERENCES auth.users(id), created_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(run_id,handoff_period_id)
);
CREATE INDEX payroll_attendance_handoff_idx ON private.payroll_attendance_links(batch_id,run_id);
-- Upstream Attendance only exports initial batches with a monetary item. Payroll also needs
-- independent evidence of approved no-impact windows, without treating them as deductions.
CREATE TABLE private.payroll_no_impact_coverage(
 run_id uuid NOT NULL REFERENCES public.payroll_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 attendance_period_id uuid NOT NULL REFERENCES public.attendance_financial_impact_periods(id) ON DELETE RESTRICT,
 recorded_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(run_id,employee_id)
);
CREATE TABLE private.payroll_attendance_consumption(
 handoff_period_id uuid NOT NULL REFERENCES public.attendance_payroll_handoff_periods(id) ON DELETE RESTRICT,
 run_id uuid NOT NULL REFERENCES public.payroll_runs(id) ON DELETE RESTRICT,
 consumed_at timestamptz NOT NULL DEFAULT now(),
 retired_at timestamptz,
 PRIMARY KEY(handoff_period_id,run_id)
);
CREATE UNIQUE INDEX payroll_attendance_one_active ON private.payroll_attendance_consumption(handoff_period_id) WHERE retired_at IS NULL;
CREATE INDEX payroll_attendance_consumption_run_idx ON private.payroll_attendance_consumption(run_id);

CREATE TABLE public.payroll_run_results(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 run_id uuid NOT NULL REFERENCES public.payroll_runs(id) ON DELETE RESTRICT,
 employee_id uuid NOT NULL REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 employee_number text NOT NULL, employee_name text NOT NULL,
 gross_pay numeric(28,8) NOT NULL DEFAULT 0 CHECK(gross_pay>=0),
 deductions numeric(28,8) NOT NULL DEFAULT 0 CHECK(deductions>=0),
 net_pay numeric(28,8) NOT NULL DEFAULT 0 CHECK(net_pay>=0),
 employer_contributions numeric(28,8) NOT NULL DEFAULT 0 CHECK(employer_contributions>=0),
 CHECK(net_pay=gross_pay-deductions),
 UNIQUE(run_id,employee_id)
);
CREATE INDEX payroll_result_employee_idx ON public.payroll_run_results(employee_id,run_id);

CREATE TABLE public.payroll_result_lines(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 result_id uuid NOT NULL REFERENCES public.payroll_run_results(id) ON DELETE RESTRICT,
 component_code text NOT NULL, component_kind text NOT NULL CHECK(component_kind IN ('earning','deduction','employer_contribution')),
 amount numeric(28,8) NOT NULL CHECK(amount>=0),
 policy_id uuid NOT NULL REFERENCES public.payroll_policy_versions(id) ON DELETE RESTRICT,
 compensation_id uuid REFERENCES public.payroll_compensations(id) ON DELETE RESTRICT,
 source_input_id uuid REFERENCES public.payroll_run_inputs(id) ON DELETE RESTRICT,
 attendance_item_id uuid REFERENCES public.attendance_payroll_handoff_items(id) ON DELETE RESTRICT,
 detail jsonb NOT NULL DEFAULT '{}' CHECK(jsonb_typeof(detail)='object'),
 CHECK(source_input_id IS NULL OR attendance_item_id IS NULL)
);
CREATE INDEX payroll_lines_result_idx ON public.payroll_result_lines(result_id);

CREATE TABLE public.payroll_payments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), run_id uuid NOT NULL UNIQUE REFERENCES public.payroll_runs(id) ON DELETE RESTRICT,
 preparation_reference text NOT NULL UNIQUE, prepared_by uuid NOT NULL REFERENCES auth.users(id),
 authorized_by uuid REFERENCES auth.users(id), authorized_at timestamptz,
 settlement_reference text UNIQUE, settled_by uuid REFERENCES auth.users(id), settled_at timestamptz,
 reconciliation_reference text UNIQUE, reconciled_by uuid REFERENCES auth.users(id),
 cancellation_reference text UNIQUE, cancelled_by uuid REFERENCES auth.users(id),
 reversal_reference text UNIQUE,reversed_by uuid REFERENCES auth.users(id),
 CHECK(authorized_by IS NULL OR authorized_by<>prepared_by),
 CHECK(settled_by IS NULL OR (settled_by<>prepared_by AND settled_by<>authorized_by))
);

CREATE TABLE private.payroll_command_log(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 org_unit_id uuid NOT NULL REFERENCES public.organizational_units(id),
 request_id uuid NOT NULL, actor uuid NOT NULL REFERENCES auth.users(id),
 action text NOT NULL, request jsonb NOT NULL, result jsonb NOT NULL, created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(org_unit_id,request_id)
);
CREATE INDEX payroll_commands_org_idx ON private.payroll_command_log(org_unit_id,created_at DESC);

DO $$
DECLARE n text; q text;
BEGIN
 FOREACH n IN ARRAY ARRAY['private.payroll_scope_grants','private.payroll_unit_mappings','private.payroll_attendance_links',
  'private.payroll_attendance_consumption','private.payroll_no_impact_coverage','private.payroll_recovery_plans','private.payroll_recovery_installments','private.payroll_command_log','public.payroll_policy_versions','public.payroll_compensations',
  'public.payroll_salary_scales','public.payroll_periods','public.payroll_runs','public.payroll_run_inputs',
  'public.payroll_run_results','public.payroll_result_lines','public.payroll_payments'] LOOP
   q:=format('%I.%I',split_part(n,'.',1),split_part(n,'.',2));
   EXECUTE 'ALTER TABLE '||q||' ENABLE ROW LEVEL SECURITY';
   EXECUTE 'ALTER TABLE '||q||' FORCE ROW LEVEL SECURITY';
   EXECUTE 'REVOKE ALL ON TABLE '||q||' FROM PUBLIC,anon,authenticated,service_role';
 END LOOP;
END $$;
REVOKE ALL ON FUNCTION private.payroll_permitted(uuid,text) FROM PUBLIC,anon,authenticated,service_role;
