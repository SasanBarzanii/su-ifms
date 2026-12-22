CREATE OR REPLACE FUNCTION private.financial_journal_policy_key(p_kind text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path='' AS $$
 SELECT CASE
   WHEN p_kind IN ('tuition_receipt','tuition_refund','tuition_reversal','tuition_assessment',
     'tuition_adjustment_increase','tuition_adjustment_reduction','tuition_adjustment_expiry') THEN 'tuition.accounting_mappings'
   WHEN p_kind IN ('expense_recognition','expense_payment') THEN 'expenses.accounting_mappings'
   WHEN p_kind='grant_disbursement' THEN 'student_grants.accounting_mappings'
   WHEN p_kind IN ('asset_acquisition','asset_depreciation','asset_disposal') THEN 'assets.accounting_mappings'
 END
$$;

CREATE OR REPLACE FUNCTION private.financial_journal_can_view(p_kind text)
RETURNS boolean LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT CASE private.financial_journal_policy_key(p_kind)
   WHEN 'tuition.accounting_mappings' THEN public.has_permission('tuition','view')
     AND public.has_permission('student_finance','view') AND
     CASE
       WHEN p_kind IN ('tuition_receipt','tuition_assessment') THEN true
       WHEN p_kind IN ('tuition_refund','tuition_reversal') THEN public.has_permission('tuition','approve_payment_corrections')
       ELSE public.has_permission('tuition','approve_adjustments')
     END
   WHEN 'expenses.accounting_mappings' THEN public.has_permission('expenses','view')
   WHEN 'student_grants.accounting_mappings' THEN public.has_permission('student_grants','view')
     AND public.has_permission('student_finance','view')
   WHEN 'assets.accounting_mappings' THEN public.has_permission('assets','view')
   ELSE false END
$$;

CREATE FUNCTION private.tuition_journal_basis(p_date date)
RETURNS text LANGUAGE sql STABLE SET search_path='' AS $$
 SELECT s.value_text::jsonb->>'recognition_basis' FROM public.institutional_policy_settings s
 WHERE s.setting_key='tuition.accounting_mappings' AND s.status IN ('active','superseded')
   AND s.value_type='json' AND s.approved_at IS NOT NULL
   AND p_date BETWEEN s.effective_from AND COALESCE(s.effective_to,'infinity'::date)
 ORDER BY s.effective_from DESC,s.version DESC LIMIT 1
$$;

CREATE FUNCTION private.validate_tuition_journal_basis()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE options jsonb;
BEGIN
 IF NEW.value_type<>'json' THEN RAISE EXCEPTION 'Tuition recognition requires a JSON policy.' USING ERRCODE='23514'; END IF;
 options:=NEW.value_text::jsonb;
 IF COALESCE(options->>'recognition_basis','') NOT IN ('cash','accrual') THEN
   RAISE EXCEPTION 'Choose an explicit Tuition accounting recognition basis.' USING ERRCODE='23514';
 END IF;
 IF options->>'recognition_basis'='cash' AND EXISTS(
   SELECT 1 FROM jsonb_array_elements(options->'mappings') x
   WHERE x->>'event' IN ('tuition_assessment','tuition_adjustment_increase','tuition_adjustment_reduction','tuition_adjustment_expiry')) THEN
   RAISE EXCEPTION 'Assessment and adjustment journals require an accrual accounting policy.' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END
$$;
CREATE TRIGGER validate_tuition_journal_basis BEFORE INSERT OR UPDATE OF status ON public.institutional_policy_settings
FOR EACH ROW WHEN (NEW.setting_key='tuition.accounting_mappings' AND NEW.status='active')
EXECUTE FUNCTION private.validate_tuition_journal_basis();

CREATE VIEW private.tuition_accrual_journal_events AS
 SELECT 'tuition_assessment'::text AS kind,a.id AS event_id,a.assessed_at::date AS event_date,
   a.currency,a.annual_fee::numeric AS amount,f.study_mode::text AS dimension,a.academic_year::text AS reference,NULL::uuid AS receipt_id
 FROM public.student_tuition_accounts a JOIN public.tuition_fee_schedules f ON f.id=a.fee_schedule_id
 WHERE a.status<>'void'
 UNION ALL
 SELECT CASE WHEN x.adjustment_type='increase' THEN 'tuition_adjustment_increase' ELSE 'tuition_adjustment_reduction' END,
   x.id,x.effective_from,x.currency,x.amount,x.adjustment_type,a.academic_year,NULL::uuid
 FROM public.tuition_adjustments x JOIN public.student_tuition_accounts a ON a.id=x.account_id
 WHERE x.approved_at IS NOT NULL AND a.status<>'void'
 UNION ALL
 SELECT 'tuition_adjustment_expiry',x.id,x.effective_to+1,x.currency,x.amount,x.adjustment_type,a.academic_year,NULL::uuid
 FROM public.tuition_adjustments x JOIN public.student_tuition_accounts a ON a.id=x.account_id
 WHERE x.approved_at IS NOT NULL AND x.effective_to IS NOT NULL AND x.effective_to<CURRENT_DATE AND a.status<>'void';
REVOKE ALL ON private.tuition_accrual_journal_events FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE VIEW private.financial_journal_events AS
 SELECT * FROM private.tuition_journal_events
 UNION ALL SELECT * FROM private.grant_journal_events
 UNION ALL SELECT * FROM private.expense_journal_events
 UNION ALL SELECT * FROM private.asset_journal_events
 UNION ALL SELECT e.* FROM private.tuition_accrual_journal_events e
 WHERE private.tuition_journal_basis(e.event_date) IS DISTINCT FROM 'cash'
   OR EXISTS(SELECT 1 FROM private.financial_journal_links l WHERE l.kind=e.kind AND l.event_id=e.event_id);

CREATE FUNCTION private.link_tuition_accrual_parent()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE
 basis text;
 parent_id uuid;
 parent_kind text;
 parent_link private.financial_journal_links%ROWTYPE;
 posting_date date;
BEGIN
 SELECT s.value_text::jsonb->>'recognition_basis' INTO basis FROM public.institutional_policy_settings s WHERE id=NEW.mapping_id;
 IF COALESCE(basis,'') NOT IN ('cash','accrual') THEN RAISE EXCEPTION 'source_mapping_required' USING ERRCODE='23514'; END IF;
 IF basis='cash' THEN
   IF NEW.kind NOT IN ('tuition_receipt','tuition_refund','tuition_reversal') THEN
     RAISE EXCEPTION 'source_mapping_required' USING ERRCODE='23514';
   END IF;
   RETURN NEW;
 END IF;
 IF NEW.kind IN ('tuition_assessment','tuition_refund','tuition_reversal') THEN RETURN NEW; END IF;
 IF NEW.kind='tuition_receipt' THEN
   SELECT i.account_id INTO parent_id FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
   WHERE p.id=NEW.event_id;
   parent_kind:='tuition_assessment';
 ELSIF NEW.kind='tuition_adjustment_expiry' THEN
   SELECT CASE WHEN x.adjustment_type='increase' THEN 'tuition_adjustment_increase' ELSE 'tuition_adjustment_reduction' END
   INTO parent_kind FROM public.tuition_adjustments x WHERE x.id=NEW.event_id;
   parent_id:=NEW.event_id;
 ELSE
   SELECT x.account_id INTO parent_id FROM public.tuition_adjustments x WHERE x.id=NEW.event_id;
   parent_kind:='tuition_assessment';
 END IF;
 SELECT l.* INTO parent_link FROM private.financial_journal_links l JOIN public.journal_entries j ON j.id=l.journal_id
 WHERE l.kind=parent_kind AND l.event_id=parent_id AND j.status='posted' FOR UPDATE OF j;
 SELECT entry_date INTO posting_date FROM public.journal_entries WHERE id=NEW.journal_id;
 IF parent_link.journal_id IS NULL OR EXISTS(SELECT 1 FROM public.journal_entries
   WHERE id=parent_link.journal_id AND entry_date>posting_date OR reversal_of_id=parent_link.journal_id) THEN
   RAISE EXCEPTION 'source_original_required' USING ERRCODE='23514';
 END IF;
 IF NEW.kind='tuition_adjustment_expiry' AND (NEW.journal_amount<>parent_link.journal_amount
    OR NEW.debit_account_id<>parent_link.credit_account_id OR NEW.credit_account_id<>parent_link.debit_account_id) THEN
   RAISE EXCEPTION 'source_expiry_mapping' USING ERRCODE='23514';
 END IF;
 NEW.receipt_journal_id:=parent_link.journal_id;
 RETURN NEW;
END
$$;
CREATE TRIGGER link_tuition_accrual_parent BEFORE INSERT ON private.financial_journal_links
FOR EACH ROW WHEN (NEW.kind IN ('tuition_receipt','tuition_refund','tuition_reversal','tuition_assessment',
  'tuition_adjustment_increase','tuition_adjustment_reduction','tuition_adjustment_expiry'))
EXECUTE FUNCTION private.link_tuition_accrual_parent();
REVOKE ALL ON FUNCTION private.tuition_journal_basis(date),private.validate_tuition_journal_basis(),private.link_tuition_accrual_parent()
 FROM PUBLIC,anon,authenticated,service_role;
