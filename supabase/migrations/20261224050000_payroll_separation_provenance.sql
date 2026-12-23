-- Preserve the last employed day and the exact prior terms when separation is approved.
CREATE TABLE private.hr_payroll_separation_history (
 employee_id uuid PRIMARY KEY REFERENCES public.hr_employees(id) ON DELETE RESTRICT,
 decision_id uuid NOT NULL UNIQUE REFERENCES public.hr_employee_separation_decisions(id) ON DELETE RESTRICT,
 last_employed_on date NOT NULL,
 prior_type text NOT NULL, prior_status text NOT NULL,
 resulting_type text NOT NULL, resulting_status text NOT NULL
);
ALTER TABLE private.hr_payroll_separation_history ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.hr_payroll_separation_history FROM PUBLIC,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION private.apply_hr_employee_separation()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE req public.hr_employee_separations%ROWTYPE;
 employee public.hr_employees%ROWTYPE;
BEGIN
 IF NEW.decision<>'approved' THEN RETURN NEW; END IF;
 SELECT * INTO req FROM public.hr_employee_separations WHERE id=NEW.separation_id;
 -- Lock the employee before preserving the pre-separation terms.
 SELECT * INTO employee FROM public.hr_employees
 WHERE id=req.employee_id AND archived_at IS NULL AND separation_date IS NULL FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Employee separation could not be applied because the employee record changed.'; END IF;
 INSERT INTO private.hr_payroll_separation_history(employee_id,decision_id,last_employed_on,prior_type,prior_status,resulting_type,resulting_status)
 VALUES(employee.id,NEW.id,req.proposed_separation_date,employee.employment_type,employee.employment_status,
        employee.employment_type,req.resulting_employment_status);
 PERFORM set_config('app.hr_separation_approval','on',true);
 UPDATE public.hr_employees
 SET separation_date=req.proposed_separation_date,employment_status=req.resulting_employment_status,updated_by=NEW.decided_by,updated_at=now()
 WHERE id=req.employee_id AND archived_at IS NULL AND separation_date IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'Employee separation could not be applied because the employee record changed.'; END IF;
 PERFORM set_config('app.hr_separation_approval','off',true);
 RETURN NEW;
END $$;

CREATE OR REPLACE FUNCTION private.payroll_eligible(p_employee public.hr_employees,p_day date,p_config jsonb,p_include_separated boolean)
RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE history private.hr_payroll_separation_history%ROWTYPE;
        employment_type_ text:=p_employee.employment_type;
        employment_status_ text:=p_employee.employment_status;
BEGIN
 IF p_employee.appointment_date>p_day
    OR (p_employee.separation_date<p_day AND NOT p_include_separated)
    OR (p_employee.archived_at::date<=p_day AND NOT p_include_separated) THEN RETURN false; END IF;
 IF p_employee.separation_date IS NOT NULL THEN
  SELECT * INTO history FROM private.hr_payroll_separation_history h
   WHERE h.employee_id=p_employee.id AND h.last_employed_on=p_employee.separation_date;
  IF NOT FOUND AND p_day<=p_employee.separation_date THEN
   -- Previous status cannot be recovered from a legacy audit event containing no values.
   RAISE EXCEPTION 'payroll_employment_history_missing' USING ERRCODE='23514',DETAIL=p_employee.employee_number;
  ELSIF FOUND THEN
   IF p_day<=history.last_employed_on THEN
    employment_type_:=history.prior_type; employment_status_:=history.prior_status;
   ELSE
    employment_type_:=history.resulting_type; employment_status_:=history.resulting_status;
   END IF;
  END IF;
 END IF;
 RETURN (p_config->'employment_types') ? employment_type_
    AND (p_config->'employment_statuses') ? employment_status_
    AND (NOT (p_config->>'contract_required')::boolean OR EXISTS(
      SELECT 1 FROM public.hr_employment_contracts ec WHERE ec.employee_id=p_employee.id AND ec.start_date<=p_day
       AND (ec.end_date IS NULL OR ec.end_date>=p_day) AND (p_config->'contract_statuses') ? ec.contract_status));
END $$;
