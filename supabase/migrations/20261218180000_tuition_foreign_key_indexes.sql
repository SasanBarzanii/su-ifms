CREATE INDEX IF NOT EXISTS student_tuition_accounts_fee_schedule_idx ON public.student_tuition_accounts(fee_schedule_id);
CREATE INDEX IF NOT EXISTS student_tuition_accounts_plan_idx ON public.student_tuition_accounts(plan_id);
CREATE INDEX IF NOT EXISTS student_tuition_accounts_assessed_by_idx ON public.student_tuition_accounts(assessed_by);
CREATE INDEX IF NOT EXISTS tuition_adjustments_account_idx ON public.tuition_adjustments(account_id);
CREATE INDEX IF NOT EXISTS tuition_adjustments_created_by_idx ON public.tuition_adjustments(created_by);
CREATE INDEX IF NOT EXISTS tuition_fee_schedules_created_by_idx ON public.tuition_fee_schedules(created_by);
CREATE INDEX IF NOT EXISTS tuition_installment_plans_created_by_idx ON public.tuition_installment_plans(created_by);
CREATE INDEX IF NOT EXISTS tuition_payments_received_by_idx ON public.tuition_payments(received_by);