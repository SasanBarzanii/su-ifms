-- Align classification metadata with the ordinary financial-policy access boundary.
-- Live installations read current institution-managed policy families and
-- scoped payroll/attendance configurations. No AI policy mutation privileges.
CREATE OR REPLACE FUNCTION private.ai_sib_live_policy_context(p_module text,p_on_date date)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $$
DECLARE result jsonb; prefix text[]; k text; s public.institutional_policy_settings%ROWTYPE; item record; n integer:=0;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('ai_sib','use') OR NOT private.ai_sib_module_allowed(p_module) THEN
  RAISE EXCEPTION 'AI policy access is not authorized.' USING ERRCODE='42501';
 END IF;
 IF p_on_date IS NULL THEN RAISE EXCEPTION 'A valid effective date is required.' USING ERRCODE='22023'; END IF;
 result:=private.ai_sib_policy_context(p_module,p_on_date);
 -- Ordinary module users retain only the already established policy grants;
 -- policy viewers can discover later-added approved keys without a code change.
 IF public.has_permission('policy_settings','view') THEN
  prefix:=CASE p_module
   WHEN 'students' THEN ARRAY['student_finance.']
   WHEN 'tuition' THEN ARRAY['tuition.']
   WHEN 'grants' THEN ARRAY['student_grants.']
   WHEN 'hr' THEN ARRAY['hr.']
   WHEN 'attendance' THEN ARRAY['attendance.']
   WHEN 'payroll' THEN ARRAY['payroll.']
   WHEN 'procurement' THEN CASE WHEN public.has_permission('procurement','view') THEN ARRAY['procurement.'] ELSE ARRAY[]::text[] END
   WHEN 'expenses' THEN ARRAY['expenses.']
   WHEN 'budget' THEN ARRAY['budget.']
   WHEN 'assets' THEN ARRAY['assets.']
   WHEN 'reports' THEN ARRAY['reports.']
   WHEN 'ledger' THEN ARRAY['accounting.','ledger.']
   WHEN 'journals' THEN ARRAY['accounting.','ledger.']
   WHEN 'currencies' THEN ARRAY['currencies.','exchange_rates.']
   WHEN 'periods' THEN ARRAY['accounting.','periods.']
   WHEN 'accounts' THEN ARRAY['accounting.','accounts.']
   ELSE ARRAY[]::text[] END;
  FOR k IN
   SELECT DISTINCT v.setting_key::text FROM public.institutional_policy_settings v
   WHERE (p_module='settings' OR EXISTS(SELECT 1 FROM unnest(prefix) AS prefixes(value) WHERE left(v.setting_key,length(prefixes.value))=prefixes.value))
    AND NOT EXISTS(SELECT 1 FROM jsonb_array_elements(result) x WHERE x->>'key'=v.setting_key)
    AND EXISTS(SELECT 1 FROM private.effective_institutional_policy(v.setting_key,p_on_date))
   ORDER BY v.setting_key::text LIMIT 26
  LOOP
   n:=n+1;
   IF n>25 THEN result:=result||jsonb_build_array(jsonb_build_object('key','settings.additional_effective_policies','state','too_large')); EXIT; END IF;
   SELECT * INTO s FROM private.effective_institutional_policy(k,p_on_date);
   IF FOUND THEN
    result:=result||jsonb_build_array(jsonb_build_object('key',k,'state',CASE WHEN length(COALESCE(s.value_text,''))>5000 THEN 'too_large' ELSE 'approved_effective' END,'version',s.version,'effective_from',s.effective_from,'effective_to',s.effective_to,'value_type',s.value_type,'value',CASE WHEN length(COALESCE(s.value_text,''))<=5000 THEN s.value_text ELSE NULL END));
   END IF;
  END LOOP;
 END IF;
 -- The same independent organizational scope grant used by the actual Payroll
 -- calculation is required. Scope-administration alone does not disclose policy.
 IF p_module='payroll' THEN
  n:=0;
  FOR item IN
   SELECT DISTINCT ON (p.org_unit_id,p.currency_code) p.version,p.currency_code,p.effective_from,p.effective_to,p.configuration,
    (SELECT uv.unit_code FROM public.organizational_unit_versions uv WHERE uv.organizational_unit_id=p.org_unit_id ORDER BY uv.recorded_at DESC,uv.id LIMIT 1) AS unit_code
   FROM public.payroll_policy_versions p
   WHERE private.payroll_permitted(p.org_unit_id,'view') AND p.approved_by IS NOT NULL
    AND p.effective_from<=p_on_date AND (p.effective_to IS NULL OR p.effective_to>=p_on_date)
   ORDER BY p.org_unit_id,p.currency_code,p.effective_from DESC,p.version DESC LIMIT 13
  LOOP
   n:=n+1;
   IF n>12 THEN result:=result||jsonb_build_array(jsonb_build_object('key','payroll.additional_scoped_policies','state','too_large')); EXIT; END IF;
   result:=result||jsonb_build_array(jsonb_build_object('key','payroll.scoped_configuration','scope',COALESCE(item.unit_code,'Authorized unit')||' / '||item.currency_code,'state',CASE WHEN length(item.configuration::text)>5000 THEN 'too_large' ELSE 'approved_effective' END,'version',item.version,'effective_from',item.effective_from,'effective_to',item.effective_to,'value_type','json','value',CASE WHEN length(item.configuration::text)<=5000 THEN item.configuration::text ELSE NULL END));
  END LOOP;
 END IF;
 -- These are approved effective classification policies, not proof that a
 -- particular employee has the classification or that payroll can deduct.
 IF p_module='attendance' AND public.has_permission('hr','view') THEN
  n:=0;
  FOR item IN
   SELECT p.version,p.policy_code,p.effective_from,p.effective_to,p.rules,c.classification_code,c.classification_type
   FROM public.attendance_financial_policy_versions p
   JOIN public.attendance_financial_policy_decisions d ON d.policy_version_id=p.id AND d.decision='approved'
   JOIN public.attendance_financial_classification_values c ON c.id=p.classification_value_id
   JOIN public.attendance_financial_classification_value_decisions cd ON cd.classification_value_id=c.id AND cd.decision='approved'
   WHERE p.effective_from<=p_on_date AND (p.effective_to IS NULL OR p.effective_to>=p_on_date)
   ORDER BY p.policy_code,p.version DESC LIMIT 13
  LOOP
   n:=n+1;
   IF n>12 THEN result:=result||jsonb_build_array(jsonb_build_object('key','attendance.additional_financial_policies','state','too_large')); EXIT; END IF;
   result:=result||jsonb_build_array(jsonb_build_object('key','attendance.scoped_financial_rules','scope',item.classification_type||'/'||item.classification_code||'/'||item.policy_code,'state',CASE WHEN length(item.rules::text)>5000 THEN 'too_large' ELSE 'approved_effective' END,'version',item.version,'effective_from',item.effective_from,'effective_to',item.effective_to,'value_type','json','value',CASE WHEN length(item.rules::text)<=5000 THEN item.rules::text ELSE NULL END));
  END LOOP;
 END IF;
 RETURN result;
END $$;
