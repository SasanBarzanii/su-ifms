-- Forward-only correction for deployments that already applied the original tuition migration.
CREATE OR REPLACE FUNCTION public.add_tuition_adjustment(p_account uuid,p_installment uuid,p_type text,p_calc text,p_rate numeric,p_from date,p_to date,p_reason text,p_policy text,p_approval text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE a public.student_tuition_accounts%ROWTYPE;i public.tuition_installments%ROWTYPE;v_base numeric;v_amount numeric;v_existing_adjustments numeric;v_id uuid;v_seq int;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','adjust') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF p_type NOT IN('discount','waiver','increase') OR p_calc NOT IN('percentage','fixed') OR p_rate<=0 OR p_from IS NULL OR (p_to IS NOT NULL AND p_to<p_from) OR length(btrim(p_reason)) NOT BETWEEN 5 AND 1000 OR length(btrim(coalesce(p_approval,''))) NOT BETWEEN 1 AND 120 OR (p_policy IS NOT NULL AND length(p_policy)>1000) THEN RAISE EXCEPTION 'Invalid tuition adjustment' USING ERRCODE='22023';END IF;
 SELECT * INTO a FROM public.student_tuition_accounts WHERE id=p_account AND status='active' FOR UPDATE;
 SELECT * INTO i FROM public.tuition_installments WHERE id=p_installment AND account_id=p_account AND installment_type='scheduled' FOR UPDATE;
 IF a.id IS NULL OR i.id IS NULL THEN RAISE EXCEPTION 'Active account and scheduled installment required' USING ERRCODE='P0002';END IF;
 IF EXISTS(SELECT 1 FROM public.tuition_payments WHERE installment_id=i.id) THEN RAISE EXCEPTION 'Paid installments cannot be adjusted' USING ERRCODE='22023';END IF;
 IF i.due_date<p_from OR (p_to IS NOT NULL AND i.due_date>p_to) THEN RAISE EXCEPTION 'Adjustment effective dates must include the installment due date' USING ERRCODE='22023';END IF;
 v_base:=i.original_amount;v_amount:=CASE WHEN p_calc='percentage' THEN round(v_base*p_rate/100,2) ELSE p_rate END;
 IF p_type='waiver' THEN v_amount:=v_base;END IF;
 IF v_amount<=0 OR v_amount>v_base THEN RAISE EXCEPTION 'Adjustment exceeds installment amount' USING ERRCODE='22023';END IF;
 IF p_type IN('discount','waiver') THEN
  SELECT coalesce(sum(amount),0) INTO v_existing_adjustments FROM public.tuition_adjustments WHERE installment_id=i.id AND adjustment_type IN('discount','waiver');
  IF v_existing_adjustments+v_amount>v_base THEN RAISE EXCEPTION 'Combined discounts cannot exceed the installment amount' USING ERRCODE='22023';END IF;
 END IF;
 SELECT coalesce(max(sequence_no),0)+1 INTO v_seq FROM public.tuition_installments WHERE account_id=p_account;
 INSERT INTO public.tuition_adjustments(account_id,installment_id,adjustment_type,calculation_type,rate,amount,currency,effective_from,effective_to,reason,policy_reference,approval_reference,created_by)
 VALUES(p_account,p_installment,p_type,p_calc,p_rate,v_amount,a.currency,p_from,p_to,btrim(p_reason),nullif(btrim(p_policy),''),nullif(btrim(p_approval),''),auth.uid()) RETURNING id INTO v_id;
 INSERT INTO public.tuition_installments(account_id,sequence_no,installment_type,label,due_date,original_amount,currency)
 VALUES(p_account,v_seq,p_type,upper(p_type)||' adjustment',p_from,CASE WHEN p_type='increase' THEN v_amount ELSE -v_amount END,a.currency);
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values) VALUES(auth.uid(),'TUITION_ADJUSTMENT_CREATED','tuition','tuition_adjustments',v_id,'Tuition adjustment recorded',jsonb_build_object('account_id',p_account,'installment_id',p_installment,'type',p_type,'calculation',p_calc,'rate',p_rate::text,'amount',v_amount::text,'reason',p_reason,'policy_reference',p_policy,'approval_reference',p_approval));
 RETURN v_id;
END;$$;
