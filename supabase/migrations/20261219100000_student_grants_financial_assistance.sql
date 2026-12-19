-- Student Grants & Financial Assistance.
-- Configurable programme and award records; no statutory amounts or eligibility rules are hardcoded.
-- Payment entries are records of payment evidence, not accounting postings or payment execution.

INSERT INTO public.permissions(module,action,description) VALUES
 ('student_grants','view','View student grant programmes, awards and payment records'),
 ('student_grants','manage_programs','Create and manage student grant programmes'),
 ('student_grants','award','Record approved student grant awards'),
 ('student_grants','record_disbursements','Record grant payment or disbursement evidence')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.student_grant_programs (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 program_code varchar(40) NOT NULL,
 name varchar(200) NOT NULL,
 name_ku varchar(200),
 name_ar varchar(200),
 grant_type text NOT NULL CHECK(grant_type IN ('government_monthly','dormitory_support','emergency_assistance','external_scholarship','other')),
 funding_source text NOT NULL CHECK(funding_source IN ('krg','federal','university','external','other')),
 funding_organization varchar(200) NOT NULL,
 administration_mode text NOT NULL CHECK(administration_mode IN ('university_administered','funder_direct','record_only')),
 academic_year varchar(9),
 payment_frequency text NOT NULL CHECK(payment_frequency IN ('monthly','term','one_time','custom')),
 default_amount numeric(18,2) CHECK(default_amount IS NULL OR default_amount>0),
 currency text NOT NULL DEFAULT 'IQD' CHECK(currency IN ('IQD','USD')),
 effective_from date NOT NULL,
 effective_to date,
 source_reference text NOT NULL CHECK(length(btrim(source_reference)) BETWEEN 1 AND 1000),
 status text NOT NULL DEFAULT 'draft' CHECK(status IN ('draft','active','closed')),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT student_grant_program_code_check CHECK(length(btrim(program_code)) BETWEEN 1 AND 40),
 CONSTRAINT student_grant_program_name_check CHECK(length(btrim(name)) BETWEEN 1 AND 200),
 CONSTRAINT student_grant_program_funder_check CHECK(length(btrim(funding_organization)) BETWEEN 1 AND 200),
 CONSTRAINT student_grant_program_year_check CHECK(academic_year IS NULL OR (academic_year ~ '^[0-9]{4}-[0-9]{4}$' AND substring(academic_year,6,4)::int=substring(academic_year,1,4)::int+1)),
 CONSTRAINT student_grant_program_dates_check CHECK(effective_to IS NULL OR effective_to>=effective_from)
);
COMMENT ON COLUMN public.student_grant_programs.default_amount IS 'Default amount per scheduled payment period; for one-time programmes this is the total award amount.';

CREATE UNIQUE INDEX student_grant_program_code_ci_uq ON public.student_grant_programs(lower(btrim(program_code)));
CREATE INDEX student_grant_program_status_idx ON public.student_grant_programs(status,effective_from DESC);

CREATE TABLE public.student_grant_awards (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 program_id uuid NOT NULL REFERENCES public.student_grant_programs(id) ON DELETE RESTRICT,
 student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE RESTRICT,
 enrollment_id uuid REFERENCES public.student_enrollments(id) ON DELETE RESTRICT,
 award_amount numeric(18,2) NOT NULL CHECK(award_amount>0),
 currency text NOT NULL CHECK(currency IN ('IQD','USD')),
 start_date date NOT NULL,
 end_date date,
 eligibility_category text CHECK(eligibility_category IS NULL OR length(btrim(eligibility_category))<=200),
 eligibility_reference text NOT NULL CHECK(length(btrim(eligibility_reference)) BETWEEN 1 AND 1000),
 approval_reference text NOT NULL CHECK(length(btrim(approval_reference)) BETWEEN 1 AND 1000),
 status text NOT NULL DEFAULT 'approved' CHECK(status IN ('approved','suspended','completed','cancelled')),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CHECK(end_date IS NULL OR end_date>=start_date)
);
CREATE INDEX student_grant_awards_student_idx ON public.student_grant_awards(student_id,start_date DESC);
CREATE INDEX student_grant_awards_program_idx ON public.student_grant_awards(program_id,status,start_date DESC);
COMMENT ON COLUMN public.student_grant_awards.award_amount IS 'Approved amount per scheduled payment period; for one-time programmes this is the total award amount.';

CREATE TABLE public.student_grant_disbursements (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 award_id uuid NOT NULL REFERENCES public.student_grant_awards(id) ON DELETE RESTRICT,
 period_start date,
 period_end date,
 amount numeric(18,2) NOT NULL CHECK(amount>0),
 currency text NOT NULL CHECK(currency IN ('IQD','USD')),
 payment_date date NOT NULL,
 payer_type text NOT NULL CHECK(payer_type IN ('university','government','external','student_reported')),
 payment_channel text NOT NULL CHECK(payment_channel IN ('cash','bank_transfer','pos','other')),
 payment_reference varchar(120) NOT NULL,
 source_reference text NOT NULL CHECK(length(btrim(source_reference)) BETWEEN 1 AND 1000),
 recorded_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 recorded_at timestamptz NOT NULL DEFAULT now(),
 CHECK((period_start IS NULL)=(period_end IS NULL) AND (period_end IS NULL OR period_end>=period_start))
);
CREATE UNIQUE INDEX student_grant_disbursement_reference_uq ON public.student_grant_disbursements(award_id,lower(btrim(payment_reference)));
CREATE INDEX student_grant_disbursements_date_idx ON public.student_grant_disbursements(payment_date DESC,id);
CREATE INDEX student_grant_disbursements_award_idx ON public.student_grant_disbursements(award_id,payment_date DESC);

ALTER TABLE public.student_grant_programs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.student_grant_programs FORCE ROW LEVEL SECURITY;
ALTER TABLE public.student_grant_awards ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.student_grant_awards FORCE ROW LEVEL SECURITY;
ALTER TABLE public.student_grant_disbursements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.student_grant_disbursements FORCE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.student_grant_programs,public.student_grant_awards,public.student_grant_disbursements FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT ON TABLE public.student_grant_programs,public.student_grant_awards,public.student_grant_disbursements TO authenticated;

CREATE POLICY student_grant_programs_select_permission ON public.student_grant_programs
 FOR SELECT TO authenticated USING((SELECT auth.uid()) IS NOT NULL AND public.has_permission('student_grants','view'));
CREATE POLICY student_grant_awards_select_permission ON public.student_grant_awards
 FOR SELECT TO authenticated USING((SELECT auth.uid()) IS NOT NULL AND public.has_permission('student_grants','view') AND public.has_permission('student_finance','view'));
CREATE POLICY student_grant_disbursements_select_permission ON public.student_grant_disbursements
 FOR SELECT TO authenticated USING((SELECT auth.uid()) IS NOT NULL AND public.has_permission('student_grants','view') AND public.has_permission('student_finance','view'));

CREATE FUNCTION public.audit_student_grant_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_action text; v_description text; v_record uuid; v_fields text[];
BEGIN
 IF TG_TABLE_NAME='student_grant_programs' THEN
  v_record:=NEW.id;
  IF TG_OP='INSERT' THEN
   v_action:='GRANT_PROGRAM_CREATED'; v_description:='Student grant programme created';
   v_fields:=ARRAY['program_code','grant_type','funding_source','funding_organization','administration_mode','academic_year','payment_frequency','currency','effective_dates','source_reference'];
  ELSE
   v_action:='GRANT_PROGRAM_STATUS_CHANGED'; v_description:='Student grant programme status changed';
   v_fields:=ARRAY['status'];
  END IF;
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES(auth.uid(),v_action,'student_grants',TG_TABLE_NAME,v_record,v_description,jsonb_build_object('changed_fields',to_jsonb(v_fields)));
 ELSIF TG_TABLE_NAME='student_grant_awards' THEN
  v_record:=NEW.id;
  v_action:='STUDENT_GRANT_AWARDED'; v_description:='Student grant award recorded';
  v_fields:=ARRAY['program_id','student_id','enrollment_id','award_amount','currency','award_dates','eligibility_category','eligibility_reference','approval_reference','created_by'];
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES(auth.uid(),v_action,'student_grants',TG_TABLE_NAME,v_record,v_description,jsonb_build_object('changed_fields',to_jsonb(v_fields)));
 ELSE
  v_record:=NEW.id;
  v_action:='STUDENT_GRANT_DISBURSEMENT_RECORDED'; v_description:='Student grant payment evidence recorded';
  v_fields:=ARRAY['award_id','amount','currency','payment_date','payer_type','payment_channel','payment_reference','source_reference'];
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES(auth.uid(),v_action,'student_grants',TG_TABLE_NAME,v_record,v_description,jsonb_build_object('changed_fields',to_jsonb(v_fields)));
 END IF;
 RETURN NEW;
END;
$function$;
ALTER FUNCTION public.audit_student_grant_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.audit_student_grant_change() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER student_grant_programs_audit AFTER INSERT OR UPDATE OF status ON public.student_grant_programs
 FOR EACH ROW EXECUTE FUNCTION public.audit_student_grant_change();
CREATE TRIGGER student_grant_awards_audit AFTER INSERT ON public.student_grant_awards
 FOR EACH ROW EXECUTE FUNCTION public.audit_student_grant_change();
CREATE TRIGGER student_grant_disbursements_audit AFTER INSERT ON public.student_grant_disbursements
 FOR EACH ROW EXECUTE FUNCTION public.audit_student_grant_change();

CREATE FUNCTION public.set_student_grants_updated_at()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$ BEGIN NEW.updated_at:=pg_catalog.now(); RETURN NEW; END; $function$;
ALTER FUNCTION public.set_student_grants_updated_at() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.set_student_grants_updated_at() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER student_grant_programs_updated_at BEFORE UPDATE ON public.student_grant_programs
 FOR EACH ROW EXECUTE FUNCTION public.set_student_grants_updated_at();
CREATE TRIGGER student_grant_awards_updated_at BEFORE UPDATE ON public.student_grant_awards
 FOR EACH ROW EXECUTE FUNCTION public.set_student_grants_updated_at();

CREATE FUNCTION public.create_student_grant_program(
 p_code text,p_name text,p_name_ku text,p_name_ar text,p_grant_type text,p_funding_source text,
 p_funding_organization text,p_administration_mode text,p_academic_year text,p_payment_frequency text,
 p_default_amount numeric,p_currency text,p_effective_from date,p_effective_to date,p_source_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','manage_programs') THEN
  RAISE EXCEPTION 'Grant programme management permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_code IS NULL OR length(btrim(p_code)) NOT BETWEEN 1 AND 40
  OR p_name IS NULL OR length(btrim(p_name)) NOT BETWEEN 1 AND 200
  OR (p_name_ku IS NOT NULL AND length(p_name_ku)>200) OR (p_name_ar IS NOT NULL AND length(p_name_ar)>200)
  OR p_grant_type NOT IN('government_monthly','dormitory_support','emergency_assistance','external_scholarship','other')
  OR p_funding_source NOT IN('krg','federal','university','external','other')
  OR p_funding_organization IS NULL OR length(btrim(p_funding_organization)) NOT BETWEEN 1 AND 200
  OR p_administration_mode NOT IN('university_administered','funder_direct','record_only')
  OR (p_administration_mode='funder_direct' AND p_funding_source='university')
  OR (p_academic_year IS NOT NULL AND (p_academic_year !~ '^[0-9]{4}-[0-9]{4}$' OR substring(p_academic_year,6,4)::int<>substring(p_academic_year,1,4)::int+1))
  OR p_payment_frequency NOT IN('monthly','term','one_time','custom')
  OR (p_default_amount IS NOT NULL AND p_default_amount<=0)
  OR p_currency NOT IN('IQD','USD') OR p_effective_from IS NULL
  OR (p_effective_to IS NOT NULL AND p_effective_to<p_effective_from)
  OR p_source_reference IS NULL OR length(btrim(p_source_reference)) NOT BETWEEN 1 AND 1000
 THEN RAISE EXCEPTION 'Invalid grant programme details.' USING ERRCODE='22023'; END IF;
 INSERT INTO public.student_grant_programs(program_code,name,name_ku,name_ar,grant_type,funding_source,funding_organization,
  administration_mode,academic_year,payment_frequency,default_amount,currency,effective_from,effective_to,source_reference,created_by)
 VALUES(btrim(p_code),btrim(p_name),NULLIF(btrim(p_name_ku),''),NULLIF(btrim(p_name_ar),''),p_grant_type,p_funding_source,
  btrim(p_funding_organization),p_administration_mode,NULLIF(p_academic_year,''),p_payment_frequency,p_default_amount,
  p_currency,p_effective_from,p_effective_to,btrim(p_source_reference),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE FUNCTION public.set_student_grant_program_status(p_program_id uuid,p_status text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_status text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','manage_programs') THEN
  RAISE EXCEPTION 'Grant programme management permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_status NOT IN('active','closed') THEN RAISE EXCEPTION 'Invalid programme status.' USING ERRCODE='22023'; END IF;
 SELECT status INTO v_status FROM public.student_grant_programs WHERE id=p_program_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Grant programme not found.' USING ERRCODE='P0002'; END IF;
 IF v_status='closed' OR (v_status='active' AND p_status<>'closed') THEN
  RAISE EXCEPTION 'Invalid grant programme status transition.' USING ERRCODE='22023';
 END IF;
 UPDATE public.student_grant_programs SET status=p_status WHERE id=p_program_id;
END;
$function$;

CREATE FUNCTION public.create_student_grant_award(
 p_program_id uuid,p_student_id uuid,p_enrollment_id uuid,p_award_amount numeric,p_currency text,
 p_start_date date,p_end_date date,p_eligibility_category text,p_eligibility_reference text,p_approval_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid; v_program public.student_grant_programs%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','award') THEN
  RAISE EXCEPTION 'Student grant award permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_program_id IS NULL OR p_student_id IS NULL OR p_award_amount IS NULL OR p_award_amount<=0
  OR p_currency NOT IN('IQD','USD') OR p_start_date IS NULL OR (p_end_date IS NOT NULL AND p_end_date<p_start_date)
  OR (p_eligibility_category IS NOT NULL AND length(btrim(p_eligibility_category))>200)
  OR p_eligibility_reference IS NULL OR length(btrim(p_eligibility_reference)) NOT BETWEEN 1 AND 1000
  OR p_approval_reference IS NULL OR length(btrim(p_approval_reference)) NOT BETWEEN 1 AND 1000
 THEN RAISE EXCEPTION 'Invalid student grant award details.' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_program FROM public.student_grant_programs WHERE id=p_program_id AND status='active' FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active grant programme not found.' USING ERRCODE='P0002'; END IF;
 IF p_currency<>v_program.currency OR p_start_date<v_program.effective_from OR
  (v_program.effective_to IS NOT NULL AND (p_start_date>v_program.effective_to OR p_end_date IS NULL OR p_end_date>v_program.effective_to)) THEN
  RAISE EXCEPTION 'Award currency or dates do not match the grant programme.' USING ERRCODE='22023';
 END IF;
 PERFORM 1 FROM public.students WHERE id=p_student_id AND archived_at IS NULL FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Active student record not found.' USING ERRCODE='P0002'; END IF;
 IF p_enrollment_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.student_enrollments WHERE id=p_enrollment_id AND student_id=p_student_id) THEN
  RAISE EXCEPTION 'Enrollment does not belong to the selected student.' USING ERRCODE='22023';
 END IF;
 IF v_program.academic_year IS NOT NULL AND (p_enrollment_id IS NULL OR NOT EXISTS(
  SELECT 1 FROM public.student_enrollments WHERE id=p_enrollment_id AND student_id=p_student_id AND academic_year=v_program.academic_year
 )) THEN
  RAISE EXCEPTION 'A matching academic-year enrollment is required for this grant programme.' USING ERRCODE='22023';
 END IF;
 INSERT INTO public.student_grant_awards(program_id,student_id,enrollment_id,award_amount,currency,start_date,end_date,
  eligibility_category,eligibility_reference,approval_reference,created_by)
 VALUES(p_program_id,p_student_id,p_enrollment_id,p_award_amount,p_currency,p_start_date,p_end_date,
  NULLIF(btrim(p_eligibility_category),''),btrim(p_eligibility_reference),btrim(p_approval_reference),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

CREATE FUNCTION public.record_student_grant_disbursement(
 p_award_id uuid,p_period_start date,p_period_end date,p_amount numeric,p_currency text,p_payment_date date,
 p_payer_type text,p_payment_channel text,p_payment_reference text,p_source_reference text
) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_id uuid; v_award public.student_grant_awards%ROWTYPE; v_mode text; v_funding_source text; v_frequency text; v_paid numeric(18,2);
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('student_grants','view') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('student_grants','record_disbursements') THEN
  RAISE EXCEPTION 'Grant disbursement recording permission is required.' USING ERRCODE='42501';
 END IF;
 IF p_award_id IS NULL OR p_amount IS NULL OR p_amount<=0 OR p_currency NOT IN('IQD','USD')
  OR p_payment_date IS NULL OR p_payer_type NOT IN('university','government','external','student_reported')
  OR p_payment_channel NOT IN('cash','bank_transfer','pos','other')
  OR p_payment_reference IS NULL OR length(btrim(p_payment_reference)) NOT BETWEEN 1 AND 120
  OR p_source_reference IS NULL OR length(btrim(p_source_reference)) NOT BETWEEN 1 AND 1000
  OR ((p_period_start IS NULL)<>(p_period_end IS NULL)) OR (p_period_end IS NOT NULL AND p_period_end<p_period_start)
 THEN RAISE EXCEPTION 'Invalid grant payment record.' USING ERRCODE='22023'; END IF;
 SELECT a.* INTO v_award FROM public.student_grant_awards a
 WHERE a.id=p_award_id AND a.status='approved' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Approved student grant award not found.' USING ERRCODE='P0002'; END IF;
 SELECT administration_mode,funding_source,payment_frequency INTO v_mode,v_funding_source,v_frequency FROM public.student_grant_programs WHERE id=v_award.program_id;
 IF v_frequency<>'one_time' AND p_period_start IS NULL THEN
  RAISE EXCEPTION 'A covered period is required for recurring grant payments.' USING ERRCODE='22023';
 END IF;
 IF p_currency<>v_award.currency OR p_payment_date<v_award.start_date OR (v_award.end_date IS NOT NULL AND p_payment_date>v_award.end_date)
  OR (p_period_start IS NOT NULL AND (p_period_start<v_award.start_date OR p_period_end>p_payment_date OR p_period_start>p_payment_date OR (v_award.end_date IS NOT NULL AND p_period_end>v_award.end_date))) THEN
  RAISE EXCEPTION 'Payment currency or date does not match the award.' USING ERRCODE='22023';
 END IF;
 IF (v_mode='university_administered' AND p_payer_type<>'university')
  OR (v_mode='funder_direct' AND ((v_funding_source IN('krg','federal') AND p_payer_type<>'government')
    OR (v_funding_source IN('external','other') AND p_payer_type<>'external') OR v_funding_source='university')) THEN
  RAISE EXCEPTION 'Payer type does not match the programme administration mode.' USING ERRCODE='22023';
 END IF;
 IF v_frequency='one_time' THEN
  SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.student_grant_disbursements WHERE award_id=p_award_id;
 ELSE
  SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.student_grant_disbursements
   WHERE award_id=p_award_id AND period_start=p_period_start AND period_end=p_period_end;
 END IF;
 IF v_paid+p_amount>v_award.award_amount THEN
  RAISE EXCEPTION 'Payment exceeds the remaining approved amount for this award period.' USING ERRCODE='22023';
 END IF;
 INSERT INTO public.student_grant_disbursements(award_id,period_start,period_end,amount,currency,payment_date,payer_type,
  payment_channel,payment_reference,source_reference,recorded_by)
 VALUES(p_award_id,p_period_start,p_period_end,p_amount,p_currency,p_payment_date,p_payer_type,p_payment_channel,
  btrim(p_payment_reference),btrim(p_source_reference),auth.uid()) RETURNING id INTO v_id;
 RETURN v_id;
END;
$function$;

ALTER FUNCTION public.create_student_grant_program(text,text,text,text,text,text,text,text,text,text,numeric,text,date,date,text) OWNER TO postgres;
ALTER FUNCTION public.set_student_grant_program_status(uuid,text) OWNER TO postgres;
ALTER FUNCTION public.create_student_grant_award(uuid,uuid,uuid,numeric,text,date,date,text,text,text) OWNER TO postgres;
ALTER FUNCTION public.record_student_grant_disbursement(uuid,date,date,numeric,text,date,text,text,text,text) OWNER TO postgres;

REVOKE ALL ON FUNCTION public.create_student_grant_program(text,text,text,text,text,text,text,text,text,text,numeric,text,date,date,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.set_student_grant_program_status(uuid,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.create_student_grant_award(uuid,uuid,uuid,numeric,text,date,date,text,text,text) FROM PUBLIC,anon,service_role;
REVOKE ALL ON FUNCTION public.record_student_grant_disbursement(uuid,date,date,numeric,text,date,text,text,text,text) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.create_student_grant_program(text,text,text,text,text,text,text,text,text,text,numeric,text,date,date,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.set_student_grant_program_status(uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_student_grant_award(uuid,uuid,uuid,numeric,text,date,date,text,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_student_grant_disbursement(uuid,date,date,numeric,text,date,text,text,text,text) TO authenticated;
