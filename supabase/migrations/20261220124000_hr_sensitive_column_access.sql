-- Restrict sensitive HR reference columns from direct authenticated Data API reads.
-- Dedicated hr.view_sensitive endpoints can be introduced separately with explicit authorization.
REVOKE SELECT ON public.hr_employees FROM authenticated;
GRANT SELECT (id,employee_number,full_name,full_name_ku,full_name_ar,work_email,work_phone,job_title,employment_type,employment_status,appointment_date,separation_date,archived_at,archived_by,created_by,updated_by,created_at,updated_at)
 ON public.hr_employees TO authenticated;
REVOKE SELECT ON public.hr_employment_contracts FROM authenticated;
GRANT SELECT (id,employee_id,contract_type,contract_reference,start_date,end_date,contract_status,created_by,created_at)
 ON public.hr_employment_contracts TO authenticated;
