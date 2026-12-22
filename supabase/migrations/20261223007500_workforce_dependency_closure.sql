-- Restore the job-title policy guard without replacing the later separation controls.
CREATE OR REPLACE FUNCTION private.validate_hr_employee_policy()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF (TG_OP='INSERT' AND NEW.separation_date IS NOT NULL)
  OR (TG_OP='UPDATE' AND NEW.separation_date IS DISTINCT FROM OLD.separation_date
  AND current_setting('app.hr_separation_approval',true) IS DISTINCT FROM 'on') THEN
  RAISE EXCEPTION 'Employee separation dates may only be changed by an approved separation decision.' USING ERRCODE='42501';
 END IF;
 IF NOT private.hr_option_allowed('employment_types',NEW.employment_type,NEW.appointment_date)
  OR NOT private.hr_option_allowed('employment_statuses',NEW.employment_status,COALESCE(NEW.separation_date,NEW.appointment_date)) THEN
  RAISE EXCEPTION 'Employment type must match policy at appointment and employment status must match policy at its effective employment date.';
 END IF;
 IF NEW.job_title IS NOT NULL
  AND (TG_OP='INSERT' OR NEW.job_title IS DISTINCT FROM OLD.job_title OR NEW.appointment_date IS DISTINCT FROM OLD.appointment_date)
  AND NOT private.hr_option_allowed('job_titles',NEW.job_title,NEW.appointment_date) THEN
  RAISE EXCEPTION 'Job title must match approved HR policy effective on the appointment date.';
 END IF;
 IF TG_OP='UPDATE' AND NEW.archived_at IS DISTINCT FROM OLD.archived_at AND NEW.archived_at IS NOT NULL
  AND NOT public.has_permission('hr','archive') THEN
  RAISE EXCEPTION 'HR archive permission is required.' USING ERRCODE='42501';
 END IF;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.validate_hr_employee_policy() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_hr_employee_policy() FROM PUBLIC,anon,authenticated,service_role;
DROP TRIGGER hr_employee_policy_validate ON public.hr_employees;
CREATE TRIGGER hr_employee_policy_validate
BEFORE INSERT OR UPDATE OF employment_type,employment_status,job_title,appointment_date,separation_date,archived_at
ON public.hr_employees FOR EACH ROW EXECUTE FUNCTION private.validate_hr_employee_policy();

-- Restrict normal table reads to operational fields. Existing permitted writes retain the
-- same interface, but restricted metadata changes require the dedicated permission.
REVOKE SELECT ON public.hr_employees,public.hr_employment_contracts FROM authenticated;
GRANT SELECT (id,employee_number,full_name,full_name_ku,full_name_ar,work_email,work_phone,job_title,employment_type,employment_status,appointment_date,separation_date,archived_at,archived_by,created_by,updated_by,created_at,updated_at)
 ON public.hr_employees TO authenticated;
GRANT SELECT (id,employee_id,contract_type,contract_reference,start_date,end_date,contract_status,created_by,created_at)
 ON public.hr_employment_contracts TO authenticated;

CREATE FUNCTION private.require_hr_restricted_metadata_access()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $hr$
DECLARE fields text[]; field_name text; row_after jsonb; row_before jsonb;
BEGIN
 IF TG_TABLE_NAME='hr_employees' THEN
  fields:=ARRAY['source_reference','notes'];
 ELSE
  fields:=ARRAY['supporting_document_reference','notes'];
 END IF;
 row_after:=to_jsonb(NEW);
 IF TG_OP='UPDATE' THEN row_before:=to_jsonb(OLD); END IF;
 FOREACH field_name IN ARRAY fields LOOP
  IF row_after->>field_name IS DISTINCT FROM row_before->>field_name
   AND (auth.uid() IS NULL OR NOT public.has_permission('hr','manage_sensitive')) THEN
   RAISE EXCEPTION 'Managing restricted HR metadata requires a dedicated permission.' USING ERRCODE='42501';
  END IF;
 END LOOP;
 RETURN NEW;
END $hr$;
ALTER FUNCTION private.require_hr_restricted_metadata_access() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.require_hr_restricted_metadata_access() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER hr_employees_restricted_metadata BEFORE INSERT OR UPDATE OF source_reference,notes
 ON public.hr_employees FOR EACH ROW EXECUTE FUNCTION private.require_hr_restricted_metadata_access();
CREATE TRIGGER hr_contracts_restricted_metadata BEFORE INSERT
 ON public.hr_employment_contracts FOR EACH ROW EXECUTE FUNCTION private.require_hr_restricted_metadata_access();

CREATE FUNCTION public.hr_employee_restricted_metadata(p_ids uuid[])
RETURNS TABLE(id uuid,source_reference text,notes text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','view') OR NOT public.has_permission('hr','view_sensitive') THEN
  RAISE EXCEPTION 'Restricted HR metadata requires dedicated view permission.' USING ERRCODE='42501';
 END IF;
 IF p_ids IS NULL OR cardinality(p_ids)>1000 THEN RAISE EXCEPTION 'Provide up to 1000 employee IDs.'; END IF;
 RETURN QUERY SELECT e.id,e.source_reference,e.notes FROM public.hr_employees e WHERE e.id=ANY(p_ids);
END $hr$;
ALTER FUNCTION public.hr_employee_restricted_metadata(uuid[]) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_employee_restricted_metadata(uuid[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_employee_restricted_metadata(uuid[]) TO authenticated;

CREATE FUNCTION public.hr_contract_restricted_metadata(p_ids uuid[])
RETURNS TABLE(id uuid,supporting_document_reference text,notes text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $hr$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','view') OR NOT public.has_permission('hr','view_sensitive') THEN
  RAISE EXCEPTION 'Restricted HR metadata requires dedicated view permission.' USING ERRCODE='42501';
 END IF;
 IF p_ids IS NULL OR cardinality(p_ids)>1000 THEN RAISE EXCEPTION 'Provide up to 1000 contract IDs.'; END IF;
 RETURN QUERY SELECT e.id,e.supporting_document_reference,e.notes FROM public.hr_employment_contracts e WHERE e.id=ANY(p_ids);
END $hr$;
ALTER FUNCTION public.hr_contract_restricted_metadata(uuid[]) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.hr_contract_restricted_metadata(uuid[]) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.hr_contract_restricted_metadata(uuid[]) TO authenticated;

-- The API and internal permission checks already exist. Make the biometric intake
-- reachable only for authenticated callers; manual attendance remains independent.
GRANT EXECUTE ON FUNCTION public.attendance_ingest_biometric_batch(uuid,text,timestamptz,timestamptz,jsonb,text) TO authenticated;

-- Independently enforce the approved employee, period, and currency boundary for each
-- appended handoff item. Any mismatch rolls back the batch and its canonical payload.
CREATE FUNCTION private.validate_attendance_handoff_item()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $attendance$
BEGIN
 IF NOT EXISTS (
  SELECT 1
  FROM public.attendance_payroll_handoff_periods hp
  JOIN public.attendance_financial_impact_periods p ON p.id=hp.period_id
  JOIN public.attendance_financial_impacts i ON i.id=NEW.impact_id
  WHERE hp.batch_id=NEW.batch_id AND hp.period_id=NEW.period_id
   AND hp.period_version=NEW.period_version AND hp.period_status='calculated'
   AND hp.period_decision_id=NEW.period_decision_id
   AND p.employee_id=NEW.employee_id AND i.employee_id=NEW.employee_id
   AND i.attendance_date=NEW.attendance_date AND i.attendance_date BETWEEN p.period_start AND p.period_end
   AND i.currency_code=NEW.currency_code AND i.currency_code=p.currency_code
   AND i.id=ANY(p.impact_ids)
 ) THEN
  RAISE EXCEPTION 'Attendance handoff item does not match its approved employee, period and currency.' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $attendance$;
ALTER FUNCTION private.validate_attendance_handoff_item() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_handoff_item() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_handoff_item_validate
 BEFORE INSERT ON public.attendance_payroll_handoff_items
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_handoff_item();
