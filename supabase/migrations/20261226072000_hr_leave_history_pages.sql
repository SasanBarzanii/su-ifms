-- Aggregate the complete visible ledger and each exact batch before pagination.
-- SECURITY INVOKER retains all existing HR table RLS and column privileges.
CREATE FUNCTION public.hr_leave_history_page(p_section text,p_offset integer DEFAULT 0,p_limit integer DEFAULT 50,p_employee uuid DEFAULT NULL,p_pending boolean DEFAULT false)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
 IF p_offset IS NULL OR p_offset<0 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_pending IS NULL THEN
  RAISE EXCEPTION 'Invalid leave history page' USING ERRCODE='22023';
 END IF;
 IF NOT public.has_permission('hr','view') THEN RAISE EXCEPTION 'HR access required' USING ERRCODE='42501'; END IF;
 IF p_section='balances' THEN
  WITH rows AS (SELECT e.employee_id,e.leave_type,e.measurement_unit,sum(e.units_delta) AS balance
 FROM public.hr_leave_balance_entries e
 WHERE e.effective_date<=((now() AT TIME ZONE 'UTC')::date) AND (p_employee IS NULL OR e.employee_id=p_employee)
 GROUP BY e.employee_id,e.leave_type,e.measurement_unit ORDER BY e.employee_id,e.leave_type,e.measurement_unit OFFSET p_offset LIMIT p_limit+1),
  numbered AS (SELECT rows.*,row_number() OVER(ORDER BY employee_id,leave_type,measurement_unit) AS rn FROM rows)
  SELECT jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(numbered)-'rn' ORDER BY rn) FILTER(WHERE rn<=p_limit),'[]'::jsonb),'has_more',count(*)>p_limit) INTO result FROM numbered;
 ELSIF p_section='adjustments' THEN
  WITH rows AS (SELECT a.*,coalesce(d.decision,'pending') AS status,to_jsonb(d) AS decision
 FROM public.hr_leave_balance_adjustments a LEFT JOIN public.hr_leave_balance_adjustment_decisions d ON d.adjustment_id=a.id
 WHERE (p_employee IS NULL OR a.employee_id=p_employee) AND (NOT p_pending OR d.adjustment_id IS NULL) ORDER BY a.created_at DESC,a.id DESC OFFSET p_offset LIMIT p_limit+1),
  numbered AS (SELECT rows.*,row_number() OVER(ORDER BY created_at DESC,id DESC) AS rn FROM rows)
  SELECT jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(numbered)-'rn' ORDER BY rn) FILTER(WHERE rn<=p_limit),'[]'::jsonb),'has_more',count(*)>p_limit) INTO result FROM numbered;
 ELSIF p_section='entries' THEN
  WITH rows AS (SELECT e.* FROM public.hr_leave_balance_entries e WHERE (p_employee IS NULL OR e.employee_id=p_employee)
 ORDER BY e.effective_date DESC,e.id DESC OFFSET p_offset LIMIT p_limit+1),
  numbered AS (SELECT rows.*,row_number() OVER(ORDER BY effective_date DESC,id DESC) AS rn FROM rows)
  SELECT jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(numbered)-'rn' ORDER BY rn) FILTER(WHERE rn<=p_limit),'[]'::jsonb),'has_more',count(*)>p_limit) INTO result FROM numbered;
 ELSIF p_section='lots' THEN
  WITH rows AS (SELECT l.*,greatest(0,l.granted_units-coalesce((SELECT sum(m.units) FROM public.hr_leave_lot_movements m WHERE m.lot_id=l.id),0)) AS remaining_units
 FROM public.hr_leave_balance_lots l WHERE (p_employee IS NULL OR l.employee_id=p_employee)
 ORDER BY l.grant_date DESC,l.id DESC OFFSET p_offset LIMIT p_limit+1),
  numbered AS (SELECT rows.*,row_number() OVER(ORDER BY grant_date DESC,id DESC) AS rn FROM rows)
  SELECT jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(numbered)-'rn' ORDER BY rn) FILTER(WHERE rn<=p_limit),'[]'::jsonb),'has_more',count(*)>p_limit) INTO result FROM numbered;
 ELSIF p_section='accrualBatches' THEN
  WITH rows AS (SELECT b.*,coalesce(d.decision,'pending') AS status,to_jsonb(d) AS decision,t.*
 FROM public.hr_leave_accrual_batches b LEFT JOIN public.hr_leave_accrual_decisions d ON d.batch_id=b.id
 CROSS JOIN LATERAL(SELECT count(*) AS employee_count,coalesce(sum(i.units),0) AS total_units FROM public.hr_leave_accrual_batch_items i WHERE i.batch_id=b.id) t
 WHERE (NOT p_pending OR d.batch_id IS NULL) ORDER BY b.created_at DESC,b.id DESC OFFSET p_offset LIMIT p_limit+1),
  numbered AS (SELECT rows.*,row_number() OVER(ORDER BY created_at DESC,id DESC) AS rn FROM rows)
  SELECT jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(numbered)-'rn' ORDER BY rn) FILTER(WHERE rn<=p_limit),'[]'::jsonb),'has_more',count(*)>p_limit) INTO result FROM numbered;
 ELSIF p_section='carryForwardBatches' THEN
  WITH rows AS (SELECT b.*,coalesce(d.decision,'pending') AS status,to_jsonb(d) AS decision,t.*
 FROM public.hr_leave_carry_forward_batches b LEFT JOIN public.hr_leave_carry_forward_decisions d ON d.batch_id=b.id
 CROSS JOIN LATERAL(SELECT count(*) AS employee_count,coalesce(sum(i.opening_balance),0) AS opening_total,coalesce(sum(i.carry_forward_units),0) AS carry_forward_total FROM public.hr_leave_carry_forward_batch_items i WHERE i.batch_id=b.id) t
 WHERE (NOT p_pending OR d.batch_id IS NULL) ORDER BY b.created_at DESC,b.id DESC OFFSET p_offset LIMIT p_limit+1),
  numbered AS (SELECT rows.*,row_number() OVER(ORDER BY created_at DESC,id DESC) AS rn FROM rows)
  SELECT jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(numbered)-'rn' ORDER BY rn) FILTER(WHERE rn<=p_limit),'[]'::jsonb),'has_more',count(*)>p_limit) INTO result FROM numbered;
 ELSIF p_section='expiryBatches' THEN
  WITH rows AS (SELECT b.*,coalesce(d.decision,'pending') AS status,to_jsonb(d) AS decision,t.*
 FROM public.hr_leave_expiry_batches b LEFT JOIN public.hr_leave_expiry_decisions d ON d.batch_id=b.id
 CROSS JOIN LATERAL(SELECT count(*) AS lot_count,coalesce(sum(i.available_units),0) AS total_units FROM public.hr_leave_expiry_batch_items i WHERE i.batch_id=b.id) t
 WHERE (NOT p_pending OR d.batch_id IS NULL) ORDER BY b.created_at DESC,b.id DESC OFFSET p_offset LIMIT p_limit+1),
  numbered AS (SELECT rows.*,row_number() OVER(ORDER BY created_at DESC,id DESC) AS rn FROM rows)
  SELECT jsonb_build_object('rows',coalesce(jsonb_agg(to_jsonb(numbered)-'rn' ORDER BY rn) FILTER(WHERE rn<=p_limit),'[]'::jsonb),'has_more',count(*)>p_limit) INTO result FROM numbered;
 ELSE RAISE EXCEPTION 'Invalid leave history section' USING ERRCODE='22023';
 END IF;
 RETURN result;
END
$$;
REVOKE ALL ON FUNCTION public.hr_leave_history_page(text,integer,integer,uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_leave_history_page(text,integer,integer,uuid,boolean) TO authenticated;

CREATE FUNCTION public.hr_organisational_unit_page(p_search text DEFAULT '',p_offset integer DEFAULT 0,p_limit integer DEFAULT 50,p_active boolean DEFAULT false,p_selected uuid DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path='' AS $$
DECLARE result jsonb; selection jsonb;
BEGIN
 IF NOT public.has_permission('hr','view') THEN RAISE EXCEPTION 'HR access required' USING ERRCODE='42501'; END IF;
 IF p_search IS NULL OR length(p_search)>200 OR p_offset IS NULL OR p_offset<0 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR p_active IS NULL THEN
  RAISE EXCEPTION 'Invalid organisational unit filters' USING ERRCODE='22023';
 END IF;
 WITH rows AS (
  SELECT u.id,u.unit_code,u.unit_type,u.name,u.name_ku,u.name_ar,u.parent_unit_id,u.effective_from,u.effective_to,u.is_active,u.notes,
   jsonb_build_object('id',p.id,'unit_code',p.unit_code,'name',p.name,'name_ku',p.name_ku,'name_ar',p.name_ar) AS parent
  FROM public.hr_organisational_units u LEFT JOIN public.hr_organisational_units p ON p.id=u.parent_unit_id
  WHERE (NOT p_active OR u.is_active) AND (p_search='' OR strpos(lower(u.unit_code),lower(p_search))>0 OR strpos(lower(u.name),lower(p_search))>0 OR strpos(lower(u.name_ku),lower(p_search))>0 OR strpos(lower(u.name_ar),lower(p_search))>0)
  ORDER BY u.unit_code,u.id OFFSET p_offset LIMIT p_limit+1
 ), numbered AS (SELECT rows.*,row_number() OVER(ORDER BY unit_code,id) AS rn FROM rows)
 SELECT jsonb_build_object('units',coalesce(jsonb_agg(to_jsonb(numbered)-'rn' ORDER BY rn) FILTER(WHERE rn<=p_limit),'[]'::jsonb),'has_more',count(*)>p_limit) INTO result FROM numbered;
 IF p_selected IS NOT NULL THEN
  SELECT jsonb_build_object('id',u.id,'unit_code',u.unit_code,'name',u.name,'name_ku',u.name_ku,'name_ar',u.name_ar) INTO selection FROM public.hr_organisational_units u WHERE u.id=p_selected;
 END IF;
 RETURN result||jsonb_build_object('selected',selection);
END
$$;
REVOKE ALL ON FUNCTION public.hr_organisational_unit_page(text,integer,integer,boolean,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_organisational_unit_page(text,integer,integer,boolean,uuid) TO authenticated;
