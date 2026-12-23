-- Separate journal creation from posting, freeze financial account identity
-- after posting, and validate official statement currency without a default.
BEGIN;

CREATE FUNCTION private.require_independent_journal_poster() RETURNS trigger
 LANGUAGE plpgsql SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR NEW.created_by IS NULL OR NEW.created_by = auth.uid() THEN
  RAISE EXCEPTION 'journal_independent_poster_required' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.require_independent_journal_poster() FROM PUBLIC,anon,authenticated,service_role;

CREATE TRIGGER enforce_independent_journal_poster
 BEFORE UPDATE OF status ON public.journal_entries
 FOR EACH ROW WHEN (OLD.status='submitted' AND NEW.status='posted')
 EXECUTE FUNCTION private.require_independent_journal_poster();

-- Enforce the invariant on new completed rows without rewriting historical data.
ALTER TABLE public.journal_entries ADD CONSTRAINT journal_completed_with_independent_approval
 CHECK (status NOT IN ('posted','reversed') OR (
  approved_by IS NOT NULL AND created_by IS NOT NULL AND approved_by <> created_by
 )) NOT VALID;

ALTER TABLE public.chart_of_accounts
 ADD COLUMN posting_classification_anchor boolean NOT NULL DEFAULT false;

CREATE FUNCTION private.protect_posted_account_classification() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF (OLD.posting_classification_anchor AND NOT NEW.posting_classification_anchor)
 OR (
  ROW(NEW.account_code,NEW.account_type,NEW.normal_balance,NEW.parent_id,NEW.is_postable)
   IS DISTINCT FROM ROW(OLD.account_code,OLD.account_type,OLD.normal_balance,OLD.parent_id,OLD.is_postable)
  AND (OLD.posting_classification_anchor OR EXISTS (
   SELECT 1 FROM public.journal_entry_lines l
   JOIN public.journal_entries j ON j.id=l.journal_entry_id
   WHERE l.account_id=OLD.id AND j.status IN ('posted','reversed')
  ))
 ) THEN
  RAISE EXCEPTION 'posted_account_classification_locked' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.protect_posted_account_classification() FROM PUBLIC,anon,authenticated,service_role;

CREATE TRIGGER enforce_posted_account_classification
 BEFORE UPDATE OF account_code,account_type,normal_balance,parent_id,is_postable,posting_classification_anchor
 ON public.chart_of_accounts FOR EACH ROW
 EXECUTE FUNCTION private.protect_posted_account_classification();

-- Writing the account row on first posting serializes against account edits,
-- including repeatable-read transactions with a pre-posting snapshot. Existing
-- postings are covered by the legacy-reference check without rewriting history.
CREATE FUNCTION private.anchor_posted_account_classification() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_account uuid;
BEGIN
 FOR v_account IN
  SELECT DISTINCT l.account_id
  FROM public.journal_entry_lines l
  WHERE l.journal_entry_id=NEW.id
  ORDER BY l.account_id
 LOOP
  UPDATE public.chart_of_accounts SET posting_classification_anchor=true
   WHERE id=v_account AND NOT posting_classification_anchor;
 END LOOP;
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION private.anchor_posted_account_classification() FROM PUBLIC,anon,authenticated,service_role;

CREATE TRIGGER anchor_posted_account_classification
 AFTER UPDATE OF status ON public.journal_entries
 FOR EACH ROW WHEN (OLD.status='submitted' AND NEW.status='posted')
 EXECUTE FUNCTION private.anchor_posted_account_classification();

CREATE FUNCTION private.require_statement_ledger_currency(n integer,p jsonb) RETURNS void
 LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE declared_currency text; configured_currency text;
BEGIN
 IF n NOT IN (2,3,60) THEN RETURN; END IF;
 declared_currency:=private.statement_currency(p->>'ledger_currency');
 SELECT currency INTO configured_currency FROM private.financial_journal_currency WHERE singleton;
 IF configured_currency IS NULL THEN
  RAISE EXCEPTION 'statement_ledger_currency_missing' USING ERRCODE='23514';
 END IF;
 IF declared_currency IS DISTINCT FROM configured_currency THEN
  RAISE EXCEPTION 'statement_ledger_currency_mismatch' USING ERRCODE='23514';
 END IF;
END $$;
REVOKE ALL ON FUNCTION private.require_statement_ledger_currency(integer,jsonb) FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.statement_rows(n integer, p_from date,p_to date,p jsonb) RETURNS jsonb
 LANGUAGE plpgsql STABLE SET search_path='' AS $$
DECLARE rs jsonb;
BEGIN
 IF jsonb_typeof(p) IS DISTINCT FROM 'object' OR octet_length(p::text)>4000000 OR p->'certified_complete' IS DISTINCT FROM 'true'::jsonb THEN
  RAISE EXCEPTION 'statement_completeness_required' USING ERRCODE='23514';
 END IF;
 PERFORM private.require_statement_ledger_currency(n,p);
 CASE n
  WHEN 2 THEN rs:=private.statement_balance_rows(p,p_to);
  WHEN 3 THEN rs:=private.statement_cash_rows(p,p_from,p_to);
  WHEN 60 THEN rs:=private.statement_department_rows(p,p_from,p_to);
  WHEN 62 THEN rs:=private.statement_obligation_rows(p);
  WHEN 63 THEN rs:=private.statement_risk_rows(p);
  ELSE RAISE EXCEPTION 'statement_invalid_period' USING ERRCODE='22023';
 END CASE;
 IF jsonb_array_length(rs)>2000 THEN RAISE EXCEPTION 'statement_output_limit' USING ERRCODE='23514'; END IF;
 RETURN rs;
EXCEPTION WHEN invalid_text_representation OR numeric_value_out_of_range THEN
 RAISE EXCEPTION 'statement_invalid_rows' USING ERRCODE='23514';
END $$;

CREATE OR REPLACE FUNCTION private.statement_page(n integer,p_filters jsonb,p_limit integer,p_offset integer,p_format text)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE start_day date; end_day date; selected_version integer; s private.financial_statement_packages%ROWTYPE; result jsonb;
BEGIN
 PERFORM private.statement_access('read');
 IF p_format IS NULL OR p_format NOT IN ('view','csv','xlsx','pdf') OR p_limit IS NULL OR p_offset IS NULL OR p_offset<0 OR p_offset>1000000
  OR p_limit NOT BETWEEN 1 AND (CASE WHEN p_format='view' THEN 100 ELSE 2000 END) THEN
  RAISE EXCEPTION 'statement_invalid_period' USING ERRCODE='22023';
 END IF;
 IF p_format<>'view' AND NOT public.has_permission('reports','export_accounting') THEN
  RAISE EXCEPTION 'statement_forbidden' USING ERRCODE='42501';
 END IF;
 start_day:=private.statement_date(p_filters->>'start_date'); end_day:=private.statement_date(p_filters->>'end_date');
 PERFORM private.statement_validate_period(n,start_day,end_day);
 IF p_filters ? 'statement_version' THEN
  IF COALESCE(p_filters->>'statement_version','') !~ '^[1-9][0-9]{0,8}$' THEN RAISE EXCEPTION 'statement_invalid_period' USING ERRCODE='22023'; END IF;
  selected_version:=(p_filters->>'statement_version')::integer;
 END IF;
 SELECT * INTO s FROM private.financial_statement_packages
  WHERE report_number=n AND period_start=start_day AND period_end=end_day AND status='approved'
   AND (selected_version IS NULL OR version=selected_version)
  ORDER BY version DESC LIMIT 1;
 IF NOT FOUND THEN RAISE EXCEPTION 'statement_approved_package_required' USING ERRCODE='23514'; END IF;
 -- Preserve legacy evidence in setup, but never serve a mislabeled official statement.
 PERFORM private.require_statement_ledger_currency(n,s.payload);
 SELECT COALESCE(jsonb_agg(j.value||jsonb_build_object('statement_version',s.version) ORDER BY j.ordinality),'[]'::jsonb) INTO result
  FROM (SELECT * FROM jsonb_array_elements(s.result_rows) WITH ORDINALITY ORDER BY ordinality LIMIT p_limit OFFSET p_offset) j;
 -- Audit direct RPCs and pin the actual version even for a request for the latest one.
 PERFORM public.record_financial_report_request('financial-'||lpad(n::text,2,'0')||'-approved-statement',p_format,
    jsonb_build_object('start_date',start_day,'end_date',end_day,'statement_version',s.version));
 RETURN jsonb_build_object('rows',result,'count',jsonb_array_length(s.result_rows),'totals','{}'::jsonb,'version',s.version);
END $$;

COMMIT;
