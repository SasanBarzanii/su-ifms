CREATE INDEX IF NOT EXISTS tuition_adjustments_currency_policy_idx
  ON public.tuition_adjustments(currency_policy_setting_id);
