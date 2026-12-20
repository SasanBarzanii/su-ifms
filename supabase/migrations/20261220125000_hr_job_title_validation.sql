-- Validate configured job titles on creation and on every employee edit.
CREATE OR REPLACE FUNCTION private.validate_hr_employee_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF NOT private.hr_option_allowed('employment_types',NEW.employment_type,NEW.appointment_date)
 OR NOT private.hr_option_allowed('employment_statuses',NEW.employment_status,NEW.appointment_date) THEN
  RAISE EXCEPTION 'Employment type and status must match approved HR policy effective on the appointment date.';
 END IF;
 IF NEW.job_title IS NOT NULL AND btrim(NEW.job_title)<>'' AND
    NOT private.hr_option_allowed('job_titles',NEW.job_title,NEW.appointment_date) THEN
  RAISE EXCEPTION 'Job title must match approved HR policy effective on the appointment date.';
 END IF;
 IF TG_OP='UPDATE' AND NEW.archived_at IS DISTINCT FROM OLD.archived_at AND NEW.archived_at IS NOT NULL
 AND NOT public.has_permission('hr','archive') THEN
  RAISE EXCEPTION 'HR archive permission is required.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_hr_employee_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_employee_policy() FROM PUBLIC,anon,authenticated,service_role;
