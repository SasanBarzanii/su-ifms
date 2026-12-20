CREATE OR REPLACE FUNCTION public.archive_hr_employee(p_employee_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('hr','archive') THEN
  RAISE EXCEPTION 'HR archive permission is required.' USING ERRCODE='42501';
 END IF;
 UPDATE public.hr_employees SET archived_at=now(),archived_by=auth.uid(),updated_by=auth.uid(),updated_at=now()
 WHERE id=p_employee_id AND archived_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Employee record was not found or is already archived.' USING ERRCODE='P0002'; END IF;
END $$;
ALTER FUNCTION public.archive_hr_employee(uuid) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.archive_hr_employee(uuid) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.archive_hr_employee(uuid) TO authenticated;
