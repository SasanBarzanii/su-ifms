-- Ensure job-title changes are checked against the approved effective-dated HR policy.
DROP TRIGGER IF EXISTS hr_employee_policy_validate ON public.hr_employees;
CREATE TRIGGER hr_employee_policy_validate
BEFORE INSERT OR UPDATE OF employment_type,employment_status,job_title,appointment_date,archived_at
ON public.hr_employees FOR EACH ROW
EXECUTE FUNCTION private.validate_hr_employee_policy();
