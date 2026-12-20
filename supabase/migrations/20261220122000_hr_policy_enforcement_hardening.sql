-- Tighten HR policy enforcement for job titles and active employee contracts.
CREATE OR REPLACE FUNCTION private.validate_hr_employee_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF NOT private.hr_option_allowed('employment_types',NEW.employment_type,NEW.appointment_date)
 OR NOT private.hr_option_allowed('employment_statuses',NEW.employment_status,NEW.appointment_date)
 OR (NEW.job_title IS NOT NULL AND NOT private.hr_option_allowed('job_titles',NEW.job_title,NEW.appointment_date)) THEN
  RAISE EXCEPTION 'Employment type, status and job title must match approved HR policy effective on the appointment date.';
 END IF;
 IF TG_OP='UPDATE' AND NEW.archived_at IS DISTINCT FROM OLD.archived_at AND NEW.archived_at IS NOT NULL
 AND NOT public.has_permission('hr','archive') THEN
  RAISE EXCEPTION 'HR archive permission is required.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION private.validate_hr_contract_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_archived_at timestamptz;
BEGIN
 IF NOT private.hr_option_allowed('contract_types',NEW.contract_type,NEW.start_date)
 OR NOT private.hr_option_allowed('contract_statuses',NEW.contract_status,NEW.start_date) THEN
  RAISE EXCEPTION 'Contract type and status must match approved HR policy effective on the contract start date.';
 END IF;
 SELECT archived_at INTO v_archived_at FROM public.hr_employees WHERE id=NEW.employee_id FOR KEY SHARE;
 IF NOT FOUND OR v_archived_at IS NOT NULL THEN
  RAISE EXCEPTION 'A new contract can only be recorded for an active employee.' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
