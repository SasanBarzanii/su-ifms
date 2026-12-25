-- Export a single preserved run (or one employee's payslip), not the entire workspace.
-- Authorization, result selection and the immutable metadata-only audit occur together.
CREATE FUNCTION private.payroll_export_document(p_org_unit_id uuid,p_period_id uuid,p_run_id uuid,p_format text,p_employee_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE actor uuid:=auth.uid(); r public.payroll_runs%ROWTYPE; p public.payroll_periods%ROWTYPE; rows jsonb; unit_name text;
BEGIN
 IF actor IS NULL OR NOT private.payroll_permitted(p_org_unit_id,'view') OR NOT private.payroll_permitted(p_org_unit_id,'export') THEN
  RAISE EXCEPTION 'payroll_forbidden' USING ERRCODE='42501';
 END IF;
 IF p_org_unit_id IS NULL OR p_period_id IS NULL OR p_run_id IS NULL OR p_format IS NULL
 OR p_format NOT IN ('csv','print') OR ((p_format='print')<>(p_employee_id IS NOT NULL)) THEN
  RAISE EXCEPTION 'payroll_invalid' USING ERRCODE='22023';
 END IF;
 SELECT * INTO r FROM public.payroll_runs WHERE id=p_run_id AND org_unit_id=p_org_unit_id AND period_id=p_period_id FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'payroll_not_found' USING ERRCODE='P0002'; END IF;
 IF r.status NOT IN ('finalized','payment_prepared','payment_authorized','payment_cancel_requested','settled','confirmed','reconciled','reversal_requested','reversed','payment_cancelled') THEN
  RAISE EXCEPTION 'payroll_export_not_final' USING ERRCODE='23514';
 END IF;
 SELECT * INTO p FROM public.payroll_periods WHERE id=p_period_id AND org_unit_id=p_org_unit_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'payroll_not_found' USING ERRCODE='P0002'; END IF;
 SELECT uv.unit_name INTO unit_name FROM public.organizational_unit_versions uv WHERE uv.organizational_unit_id=p_org_unit_id ORDER BY uv.recorded_at DESC,uv.id DESC LIMIT 1;
 SELECT COALESCE(jsonb_agg(jsonb_build_object(
  'run_id',v.run_id,'employee_id',v.employee_id,'employee_name',v.employee_name,'employee_number',v.employee_number,
  'gross_pay',v.gross_pay::text,'deductions',v.deductions::text,'net_pay',v.net_pay::text,'employer_contributions',v.employer_contributions::text,
  'lines',CASE WHEN p_format='print' THEN COALESCE((SELECT jsonb_agg(jsonb_build_object(
    'component_code',ln.component_code,'component_kind',ln.component_kind,'amount',ln.amount::text)
     ORDER BY ln.component_code,ln.id) FROM public.payroll_result_lines ln WHERE ln.result_id=v.id),'[]'::jsonb) ELSE '[]'::jsonb END
 ) ORDER BY v.employee_name,v.id),'[]'::jsonb) INTO rows
 FROM public.payroll_run_results v WHERE v.run_id=p_run_id AND (p_employee_id IS NULL OR v.employee_id=p_employee_id);
 IF p_format='print' AND jsonb_array_length(rows)<>1 THEN RAISE EXCEPTION 'payroll_not_found' USING ERRCODE='P0002'; END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
 VALUES(actor,'export','payroll','payroll_runs',p_run_id,'Payroll document export authorized',
   jsonb_build_object('organizational_unit_id',p_org_unit_id,'period_id',p_period_id,'format',p_format,'employee_id',p_employee_id));
 RETURN jsonb_build_object('units',jsonb_build_array(jsonb_build_object('id',p_org_unit_id,'name',unit_name)),
  'periods',jsonb_build_array(jsonb_build_object('id',p.id,'name',p.name,'starts_on',p.starts_on,'ends_on',p.ends_on)),
  'runs',jsonb_build_array(jsonb_build_object('id',r.id,'period_id',r.period_id,'status',r.status,'currency_code',r.currency_code,'kind',r.kind,'replaces_run_id',r.replaces_run_id)),
  'results',rows);
END $$;
ALTER FUNCTION private.payroll_export_document(uuid,uuid,uuid,text,uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION private.payroll_export_document(uuid,uuid,uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION private.payroll_export_document(uuid,uuid,uuid,text,uuid) TO authenticated;
CREATE FUNCTION public.payroll_export_document(p_org_unit_id uuid,p_period_id uuid,p_run_id uuid,p_format text,p_employee_id uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path='' AS $$
 SELECT private.payroll_export_document(p_org_unit_id,p_period_id,p_run_id,p_format,p_employee_id)
$$;
REVOKE ALL ON FUNCTION public.payroll_export_document(uuid,uuid,uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.payroll_export_document(uuid,uuid,uuid,text,uuid) TO authenticated;
