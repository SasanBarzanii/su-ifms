-- Tuition & Installments: versioned schedules, flexible plans, controlled adjustments and immutable payment receipts.
INSERT INTO public.permissions(module,action,description) VALUES
('tuition','view','View tuition schedules, student accounts and collections'),
('tuition','manage_schedules','Manage versioned tuition fee schedules and installment plans'),
('tuition','create_accounts','Assess tuition fees for student enrollments'),
('tuition','adjust','Record approved student discounts, waivers and increases'),
('tuition','record_payments','Register installment payments and issue receipts'),
('tuition','view_audit','View tuition audit history')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.tuition_fee_schedules(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),academic_year varchar(9) NOT NULL CHECK(academic_year~'^[0-9]{4}-[0-9]{4}$' AND substring(academic_year,6,4)::int=substring(academic_year,1,4)::int+1),
 faculty_name varchar(200) NOT NULL,department_name varchar(200) NOT NULL,study_level varchar(60) NOT NULL,
 study_mode text NOT NULL CHECK(study_mode IN('morning','parallel','evening')),annual_fee numeric(18,2) NOT NULL CHECK(annual_fee>0),
 currency text NOT NULL CHECK(currency IN('IQD','USD')),effective_from date NOT NULL,effective_to date,
 source_reference text,version int NOT NULL DEFAULT 1 CHECK(version>0),status text NOT NULL DEFAULT 'draft' CHECK(status IN('draft','active','superseded','withdrawn')),
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(effective_to IS NULL OR effective_to>=effective_from),CHECK(source_reference IS NULL OR length(source_reference)<=1000));
CREATE UNIQUE INDEX tuition_fee_schedule_version_uq ON public.tuition_fee_schedules(academic_year,lower(faculty_name),lower(department_name),study_level,study_mode,version);
CREATE TABLE public.tuition_installment_plans(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),name varchar(120) NOT NULL,academic_year varchar(9) NOT NULL CHECK(academic_year~'^[0-9]{4}-[0-9]{4}$' AND substring(academic_year,6,4)::int=substring(academic_year,1,4)::int+1),
 status text NOT NULL DEFAULT 'draft' CHECK(status IN('draft','active','withdrawn')),source_reference text,created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,created_at timestamptz NOT NULL DEFAULT now());
CREATE TABLE public.tuition_installment_plan_lines(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),plan_id uuid NOT NULL REFERENCES public.tuition_installment_plans(id) ON DELETE RESTRICT,
 sequence_no int NOT NULL CHECK(sequence_no BETWEEN 1 AND 24),percentage numeric(7,4) NOT NULL CHECK(percentage>0 AND percentage<=100),
 due_date date NOT NULL,label varchar(120) NOT NULL,UNIQUE(plan_id,sequence_no));
CREATE TABLE public.student_tuition_accounts(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),student_id uuid NOT NULL REFERENCES public.students(id) ON DELETE RESTRICT,
 enrollment_id uuid NOT NULL REFERENCES public.student_enrollments(id) ON DELETE RESTRICT,
 fee_schedule_id uuid NOT NULL REFERENCES public.tuition_fee_schedules(id) ON DELETE RESTRICT,
 plan_id uuid NOT NULL REFERENCES public.tuition_installment_plans(id) ON DELETE RESTRICT,
 academic_year varchar(9) NOT NULL,annual_fee numeric(18,2) NOT NULL CHECK(annual_fee>0),currency text NOT NULL CHECK(currency IN('IQD','USD')),
 assessed_at timestamptz NOT NULL DEFAULT now(),assessed_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 status text NOT NULL DEFAULT 'active' CHECK(status IN('active','closed','void')),UNIQUE(enrollment_id));
CREATE INDEX student_tuition_accounts_student_idx ON public.student_tuition_accounts(student_id,academic_year DESC);
CREATE TABLE public.tuition_installments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),account_id uuid NOT NULL REFERENCES public.student_tuition_accounts(id) ON DELETE RESTRICT,
 sequence_no int NOT NULL CHECK(sequence_no BETWEEN 1 AND 100),installment_type text NOT NULL DEFAULT 'scheduled' CHECK(installment_type IN('scheduled','discount','waiver','increase')),
 label varchar(120) NOT NULL,due_date date NOT NULL,original_amount numeric(18,2) NOT NULL,currency text NOT NULL CHECK(currency IN('IQD','USD')),
 created_at timestamptz NOT NULL DEFAULT now(),UNIQUE(account_id,sequence_no));
CREATE INDEX tuition_installments_due_idx ON public.tuition_installments(due_date,account_id);
CREATE TABLE public.tuition_adjustments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),account_id uuid NOT NULL REFERENCES public.student_tuition_accounts(id) ON DELETE RESTRICT,
 installment_id uuid NOT NULL REFERENCES public.tuition_installments(id) ON DELETE RESTRICT,
 adjustment_type text NOT NULL CHECK(adjustment_type IN('discount','waiver','increase')),
 calculation_type text NOT NULL CHECK(calculation_type IN('percentage','fixed')),rate numeric(9,4) NOT NULL CHECK(rate>0),
 amount numeric(18,2) NOT NULL CHECK(amount>0),currency text NOT NULL CHECK(currency IN('IQD','USD')),
 effective_from date NOT NULL,effective_to date,reason text NOT NULL CHECK(length(btrim(reason)) BETWEEN 5 AND 1000),
 policy_reference text,approval_reference text,created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,created_at timestamptz NOT NULL DEFAULT now(),
 CHECK(effective_to IS NULL OR effective_to>=effective_from));
CREATE TABLE public.tuition_payments(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),receipt_number varchar(40) NOT NULL UNIQUE,
 installment_id uuid NOT NULL REFERENCES public.tuition_installments(id) ON DELETE RESTRICT,
 amount numeric(18,2) NOT NULL CHECK(amount>0),currency text NOT NULL CHECK(currency IN('IQD','USD')),payment_date date NOT NULL,
 payment_method text NOT NULL CHECK(payment_method IN('cash','bank_transfer','pos','other')),reference_number varchar(120),
 received_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,created_at timestamptz NOT NULL DEFAULT now());
CREATE INDEX tuition_payments_date_idx ON public.tuition_payments(payment_date DESC,id);
CREATE UNIQUE INDEX tuition_fee_schedule_one_active_idx ON public.tuition_fee_schedules(academic_year,lower(faculty_name),lower(department_name),study_level,study_mode) WHERE status='active';
CREATE INDEX tuition_plan_lines_plan_idx ON public.tuition_installment_plan_lines(plan_id,sequence_no);
CREATE INDEX tuition_adjustments_installment_idx ON public.tuition_adjustments(installment_id,adjustment_type);
CREATE INDEX tuition_payments_installment_idx ON public.tuition_payments(installment_id,payment_date DESC);
CREATE SEQUENCE public.tuition_receipt_number_seq START 1;
REVOKE ALL ON SEQUENCE public.tuition_receipt_number_seq FROM PUBLIC,anon,authenticated,service_role;

DO $rls$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['tuition_fee_schedules','tuition_installment_plans','tuition_installment_plan_lines','student_tuition_accounts','tuition_installments','tuition_adjustments','tuition_payments'] LOOP
 EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
 EXECUTE format('ALTER TABLE public.%I FORCE ROW LEVEL SECURITY',t);
 EXECUTE format('REVOKE ALL ON public.%I FROM PUBLIC,anon,authenticated,service_role',t);
 EXECUTE format('GRANT SELECT ON public.%I TO authenticated',t);
 EXECUTE format('CREATE POLICY %I ON public.%I FOR SELECT TO authenticated USING ((SELECT auth.uid()) IS NOT NULL AND public.has_permission(''tuition'',''view''))',t||'_select_permission',t);
 END LOOP;
END;$rls$;

CREATE FUNCTION public.create_tuition_fee_schedule(p_year text,p_faculty text,p_department text,p_level text,p_mode text,p_fee numeric,p_currency text,p_effective date,p_source text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_id uuid;v_version int;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','manage_schedules') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF p_year !~ '^[0-9]{4}-[0-9]{4}$' OR substring(p_year,6,4)::int<>substring(p_year,1,4)::int+1 OR length(btrim(p_faculty)) NOT BETWEEN 1 AND 200 OR length(btrim(p_department)) NOT BETWEEN 1 AND 200 OR length(btrim(p_level)) NOT BETWEEN 1 AND 60 OR p_mode NOT IN('morning','parallel','evening') OR p_fee<=0 OR p_currency NOT IN('IQD','USD') OR p_effective IS NULL THEN RAISE EXCEPTION 'Invalid fee schedule' USING ERRCODE='22023';END IF;
 SELECT coalesce(max(version),0)+1 INTO v_version FROM public.tuition_fee_schedules WHERE academic_year=p_year AND lower(faculty_name)=lower(btrim(p_faculty)) AND lower(department_name)=lower(btrim(p_department)) AND study_level=btrim(p_level) AND study_mode=p_mode;
 INSERT INTO public.tuition_fee_schedules(academic_year,faculty_name,department_name,study_level,study_mode,annual_fee,currency,effective_from,source_reference,version,created_by)
 VALUES(p_year,btrim(p_faculty),btrim(p_department),btrim(p_level),p_mode,p_fee,p_currency,p_effective,nullif(btrim(p_source),''),v_version,auth.uid()) RETURNING id INTO v_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values) VALUES(auth.uid(),'TUITION_FEE_SCHEDULE_CREATED','tuition','tuition_fee_schedules',v_id,'Tuition fee schedule created',jsonb_build_object('academic_year',p_year,'version',v_version,'study_mode',p_mode,'currency',p_currency));
 RETURN v_id;
END;$$;
CREATE FUNCTION public.activate_tuition_fee_schedule(p_id uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $tuition$
DECLARE v public.tuition_fee_schedules%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','manage_schedules') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 SELECT * INTO v FROM public.tuition_fee_schedules WHERE id=p_id AND status='draft' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Draft schedule not found' USING ERRCODE='P0002';END IF;
 UPDATE public.tuition_fee_schedules SET status='superseded' WHERE academic_year=v.academic_year AND lower(faculty_name)=lower(v.faculty_name) AND lower(department_name)=lower(v.department_name) AND study_level=v.study_level AND study_mode=v.study_mode AND status='active';
 UPDATE public.tuition_fee_schedules SET status='active' WHERE id=p_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values) VALUES(auth.uid(),'TUITION_FEE_SCHEDULE_ACTIVATED','tuition','tuition_fee_schedules',p_id,'Tuition fee schedule activated',jsonb_build_object('version',v.version,'academic_year',v.academic_year,'study_mode',v.study_mode));
END;$tuition$;
CREATE FUNCTION public.create_tuition_installment_plan(p_name text,p_year text,p_source text,p_lines jsonb)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE v_id uuid;v_total numeric;v_count int;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','manage_schedules') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF length(btrim(p_name)) NOT BETWEEN 1 AND 120 OR p_year !~ '^[0-9]{4}-[0-9]{4}$' OR substring(p_year,6,4)::int<>substring(p_year,1,4)::int+1 OR jsonb_typeof(p_lines)<>'array' OR jsonb_array_length(p_lines) NOT BETWEEN 1 AND 24 THEN RAISE EXCEPTION 'Invalid installment plan' USING ERRCODE='22023';END IF;
 SELECT sum((x->>'percentage')::numeric),count(*) INTO v_total,v_count FROM jsonb_array_elements(p_lines) x;
 IF v_total<>100 OR EXISTS(SELECT 1 FROM jsonb_array_elements(p_lines) x WHERE (x->>'percentage')::numeric<=0 OR (x->>'due_date') IS NULL OR (x->>'label') IS NULL OR length(x->>'label') NOT BETWEEN 1 AND 120) THEN RAISE EXCEPTION 'Installment percentages must total 100 and each line needs a date and label' USING ERRCODE='22023';END IF;
 INSERT INTO public.tuition_installment_plans(name,academic_year,source_reference,created_by) VALUES(btrim(p_name),p_year,nullif(btrim(p_source),''),auth.uid()) RETURNING id INTO v_id;
 INSERT INTO public.tuition_installment_plan_lines(plan_id,sequence_no,percentage,due_date,label) SELECT v_id,row_number() over(),(x->>'percentage')::numeric,(x->>'due_date')::date,x->>'label' FROM jsonb_array_elements(p_lines) x;
 RETURN v_id;
END;$$;
CREATE FUNCTION public.activate_tuition_installment_plan(p_id uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','manage_schedules') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 UPDATE public.tuition_installment_plans SET status='active' WHERE id=p_id AND status='draft' AND (SELECT sum(percentage)=100 FROM public.tuition_installment_plan_lines WHERE plan_id=p_id);
 IF NOT FOUND THEN RAISE EXCEPTION 'Invalid draft plan' USING ERRCODE='P0002';END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values) VALUES(auth.uid(),'TUITION_INSTALLMENT_PLAN_ACTIVATED','tuition','tuition_installment_plans',p_id,'Tuition installment plan activated',jsonb_build_object('name',(SELECT name FROM public.tuition_installment_plans WHERE id=p_id),'academic_year',(SELECT academic_year FROM public.tuition_installment_plans WHERE id=p_id)));
END;$$;
CREATE FUNCTION public.assess_student_tuition(p_student uuid,p_schedule uuid,p_plan uuid) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE e public.student_enrollments%ROWTYPE;s public.tuition_fee_schedules%ROWTYPE;pl public.tuition_installment_plans%ROWTYPE;v_id uuid;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','create_accounts') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 SELECT * INTO e FROM public.student_enrollments WHERE student_id=p_student AND is_current FOR UPDATE;
 SELECT * INTO s FROM public.tuition_fee_schedules WHERE id=p_schedule AND status='active' FOR SHARE;
 SELECT * INTO pl FROM public.tuition_installment_plans WHERE id=p_plan AND status='active' AND academic_year=e.academic_year FOR SHARE;
 IF e.id IS NULL OR s.id IS NULL OR pl.id IS NULL OR s.academic_year<>e.academic_year OR s.faculty_name<>e.faculty_name OR s.department_name<>e.department_name OR s.study_level<>e.study_level OR s.study_mode<>e.study_mode THEN RAISE EXCEPTION 'Active fee schedule and plan must match current enrollment' USING ERRCODE='22023';END IF;
 IF EXISTS(SELECT 1 FROM public.student_tuition_accounts WHERE enrollment_id=e.id AND fee_schedule_id=s.id) THEN RAISE EXCEPTION 'Tuition already assessed' USING ERRCODE='23505';END IF;
 IF (SELECT sum(percentage) FROM public.tuition_installment_plan_lines WHERE plan_id=pl.id)<>100 THEN RAISE EXCEPTION 'Plan percentages must total 100' USING ERRCODE='22023';END IF;
 INSERT INTO public.student_tuition_accounts(student_id,enrollment_id,fee_schedule_id,plan_id,academic_year,annual_fee,currency,assessed_by) VALUES(p_student,e.id,s.id,pl.id,e.academic_year,s.annual_fee,s.currency,auth.uid()) RETURNING id INTO v_id;
 INSERT INTO public.tuition_installments(account_id,sequence_no,label,due_date,original_amount,currency)
 SELECT v_id,l.sequence_no,l.label,l.due_date,round(s.annual_fee*l.percentage/100,2),s.currency FROM public.tuition_installment_plan_lines l WHERE l.plan_id=pl.id ORDER BY l.sequence_no;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values) VALUES(auth.uid(),'TUITION_ASSESSED','tuition','student_tuition_accounts',v_id,'Student tuition assessed',jsonb_build_object('student_id',p_student,'academic_year',e.academic_year,'annual_fee',s.annual_fee::text,'currency',s.currency));
 RETURN v_id;
END;$$;
CREATE FUNCTION public.add_tuition_adjustment(p_account uuid,p_installment uuid,p_type text,p_calc text,p_rate numeric,p_from date,p_to date,p_reason text,p_policy text,p_approval text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE a public.student_tuition_accounts%ROWTYPE;i public.tuition_installments%ROWTYPE;v_base numeric;v_amount numeric;v_existing_adjustments numeric;v_id uuid;v_seq int;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','adjust') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF p_type NOT IN('discount','waiver','increase') OR p_calc NOT IN('percentage','fixed') OR p_rate<=0 OR p_from IS NULL OR (p_to IS NOT NULL AND p_to<p_from) OR length(btrim(p_reason)) NOT BETWEEN 5 AND 1000 OR length(btrim(coalesce(p_approval,''))) NOT BETWEEN 1 AND 120 OR (p_policy IS NOT NULL AND length(p_policy)>1000) THEN RAISE EXCEPTION 'Invalid tuition adjustment' USING ERRCODE='22023';END IF;
 SELECT * INTO a FROM public.student_tuition_accounts WHERE id=p_account AND status='active' FOR UPDATE;
 SELECT * INTO i FROM public.tuition_installments WHERE id=p_installment AND account_id=p_account AND installment_type='scheduled' FOR UPDATE;
 IF a.id IS NULL OR i.id IS NULL THEN RAISE EXCEPTION 'Active account and scheduled installment required' USING ERRCODE='P0002';END IF;
 IF EXISTS(SELECT 1 FROM public.tuition_payments WHERE installment_id=i.id) THEN RAISE EXCEPTION 'Paid installments cannot be adjusted' USING ERRCODE='22023';END IF;
 IF p_type IN('discount','waiver') AND (i.due_date<p_from OR (p_to IS NOT NULL AND i.due_date>p_to)) THEN RAISE EXCEPTION 'Discount effective dates must include the installment due date' USING ERRCODE='22023';END IF;
 v_base:=i.original_amount;v_amount:=CASE WHEN p_calc='percentage' THEN round(v_base*p_rate/100,2) ELSE p_rate END;
 IF p_type='waiver' THEN v_amount:=v_base;END IF;
 IF v_amount<=0 OR v_amount>v_base THEN RAISE EXCEPTION 'Adjustment exceeds installment amount' USING ERRCODE='22023';END IF;
 IF p_type IN('discount','waiver') THEN
  SELECT coalesce(sum(amount),0) INTO v_existing_adjustments FROM public.tuition_adjustments WHERE installment_id=i.id AND adjustment_type IN('discount','waiver');
  IF v_existing_adjustments+v_amount>v_base THEN RAISE EXCEPTION 'Combined discounts cannot exceed the installment amount' USING ERRCODE='22023';END IF;
 END IF;
 SELECT coalesce(max(sequence_no),0)+1 INTO v_seq FROM public.tuition_installments WHERE account_id=p_account;
 INSERT INTO public.tuition_adjustments(account_id,installment_id,adjustment_type,calculation_type,rate,amount,currency,effective_from,effective_to,reason,policy_reference,approval_reference,created_by)
 VALUES(p_account,p_installment,p_type,p_calc,p_rate,v_amount,a.currency,p_from,p_to,btrim(p_reason),nullif(btrim(p_policy),''),nullif(btrim(p_approval),''),auth.uid()) RETURNING id INTO v_id;
 INSERT INTO public.tuition_installments(account_id,sequence_no,installment_type,label,due_date,original_amount,currency)
 VALUES(p_account,v_seq,p_type,upper(p_type)||' adjustment',p_from,CASE WHEN p_type='increase' THEN v_amount ELSE -v_amount END,a.currency);
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values) VALUES(auth.uid(),'TUITION_ADJUSTMENT_CREATED','tuition','tuition_adjustments',v_id,'Tuition adjustment recorded',jsonb_build_object('account_id',p_account,'installment_id',p_installment,'type',p_type,'calculation',p_calc,'rate',p_rate::text,'amount',v_amount::text,'reason',p_reason,'policy_reference',p_policy,'approval_reference',p_approval));
 RETURN v_id;
END;$$;
CREATE FUNCTION public.record_tuition_payment(p_installment uuid,p_amount numeric,p_date date,p_method text,p_reference text) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE i public.tuition_installments%ROWTYPE;v_paid numeric;v_adjustments numeric;v_due numeric;v_id uuid;v_receipt text;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','record_payments') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF p_amount<=0 OR p_date IS NULL OR p_method NOT IN('cash','bank_transfer','pos','other') OR (p_reference IS NOT NULL AND length(p_reference)>120) THEN RAISE EXCEPTION 'Invalid payment' USING ERRCODE='22023';END IF;
 SELECT * INTO i FROM public.tuition_installments WHERE id=p_installment FOR UPDATE;
 IF i.id IS NULL THEN RAISE EXCEPTION 'Installment not found' USING ERRCODE='P0002';END IF;
 SELECT coalesce(sum(amount),0) INTO v_paid FROM public.tuition_payments WHERE installment_id=i.id;
 SELECT coalesce(sum(amount),0) INTO v_adjustments FROM public.tuition_adjustments WHERE installment_id=i.id AND adjustment_type IN('discount','waiver');
 v_due:=i.original_amount-v_paid-v_adjustments;
 IF v_due<=0 OR p_amount>v_due THEN RAISE EXCEPTION 'Payment exceeds outstanding balance' USING ERRCODE='22023';END IF;
 v_receipt:='SU-TU-'||to_char(p_date,'YYYYMMDD')||'-'||lpad(nextval('public.tuition_receipt_number_seq')::text,8,'0');
 INSERT INTO public.tuition_payments(receipt_number,installment_id,amount,currency,payment_date,payment_method,reference_number,received_by) VALUES(v_receipt,i.id,p_amount,i.currency,p_date,p_method,nullif(btrim(p_reference),''),auth.uid()) RETURNING id INTO v_id;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values) VALUES(auth.uid(),'TUITION_PAYMENT_RECEIVED','tuition','tuition_payments',v_id,'Tuition payment received',jsonb_build_object('receipt_number',v_receipt,'installment_id',i.id,'amount',p_amount::text,'currency',i.currency,'payment_date',p_date,'method',p_method));
 RETURN v_id;
END;$$;
CREATE FUNCTION public.get_tuition_register(p_query text DEFAULT NULL,p_year text DEFAULT NULL,p_mode text DEFAULT NULL,p_status text DEFAULT NULL,p_start date DEFAULT NULL,p_end date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE v_rows jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 IF (p_query IS NOT NULL AND length(p_query)>80) OR (p_mode IS NOT NULL AND p_mode NOT IN('morning','parallel','evening')) OR (p_status IS NOT NULL AND p_status NOT IN('unpaid','partial','paid','overdue')) OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid filters' USING ERRCODE='22023';END IF;
 WITH q AS(SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,a.annual_fee::text annual_fee,e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.sequence_no,i.label,i.due_date,i.original_amount::text installment_amount,
 coalesce((SELECT sum(p.amount) FROM public.tuition_payments p WHERE p.installment_id=i.id),0)::text paid_amount,
 CASE WHEN i.installment_type IN('discount','waiver') THEN '0.00' ELSE (i.original_amount-coalesce((SELECT sum(p.amount) FROM public.tuition_payments p WHERE p.installment_id=i.id),0)-coalesce((SELECT sum(ad.amount) FROM public.tuition_adjustments ad WHERE ad.installment_id=i.id AND ad.adjustment_type IN('discount','waiver')),0))::text END outstanding_amount,
 CASE WHEN i.original_amount-coalesce((SELECT sum(ad.amount) FROM public.tuition_adjustments ad WHERE ad.installment_id=i.id AND ad.adjustment_type IN('discount','waiver')),0)<=coalesce((SELECT sum(p.amount) FROM public.tuition_payments p WHERE p.installment_id=i.id),0) THEN 'paid' WHEN coalesce((SELECT sum(p.amount) FROM public.tuition_payments p WHERE p.installment_id=i.id),0)>0 THEN 'partial' WHEN i.due_date<CURRENT_DATE THEN 'overdue' ELSE 'unpaid' END installment_status
 FROM public.student_tuition_accounts a JOIN public.students s ON s.id=a.student_id JOIN public.student_enrollments e ON e.id=a.enrollment_id JOIN public.tuition_installments i ON i.account_id=a.id
 WHERE a.status='active' AND (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%') AND (p_year IS NULL OR a.academic_year=p_year) AND (p_mode IS NULL OR e.study_mode=p_mode) AND (p_start IS NULL OR i.due_date>=p_start) AND (p_end IS NULL OR i.due_date<=p_end))
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.due_date DESC,x.student_number,x.sequence_no),'[]'::jsonb) INTO v_rows FROM q x WHERE p_status IS NULL OR x.installment_status=p_status;
 RETURN jsonb_build_object('rows',v_rows,'count',jsonb_array_length(v_rows));
END;$$;
CREATE FUNCTION public.get_tuition_receipt(p_payment uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE r jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') THEN RAISE EXCEPTION 'Permission denied' USING ERRCODE='42501';END IF;
 SELECT jsonb_build_object('receipt_number',p.receipt_number,'payment_id',p.id,'payment_date',p.payment_date,'amount',p.amount::text,'currency',p.currency,'payment_method',p.payment_method,'reference_number',p.reference_number,'received_by',p.received_by,'student_number',s.student_number,'student_name',s.full_name,'academic_year',a.academic_year,'faculty_name',e.faculty_name,'department_name',e.department_name,'study_mode',e.study_mode,'installment_label',i.label,'installment_amount',i.original_amount::text)
 INTO r FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id JOIN public.student_enrollments e ON e.id=a.enrollment_id WHERE p.id=p_payment;
 IF r IS NULL THEN RAISE EXCEPTION 'Receipt not found' USING ERRCODE='P0002';END IF;RETURN r;
END;$$;
CREATE FUNCTION public.get_tuition_receipt_register(p_query text DEFAULT NULL,p_year text DEFAULT NULL,p_start date DEFAULT NULL,p_end date DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $receipt$
DECLARE v_rows jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('tuition','view') OR NOT public.has_permission('student_finance','view') THEN RAISE EXCEPTION 'Receipt register permission denied' USING ERRCODE='42501';END IF;
 IF (p_query IS NOT NULL AND length(p_query)>80) OR (p_year IS NOT NULL AND p_year !~ '^[0-9]{4}-[0-9]{4}(p_report int,p_start date,p_end date,p_year text,p_limit int,p_offset int)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE v_rows jsonb;v_count bigint;v_totals jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('reports','view') OR NOT public.has_permission('reports','view_student_finance') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('tuition','view') THEN RAISE EXCEPTION 'Report permission denied' USING ERRCODE='42501';END IF;
 IF p_report NOT BETWEEN 15 AND 23 OR p_limit NOT BETWEEN 1 AND 101 OR p_offset NOT BETWEEN 0 AND 1000000 OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid report filters' USING ERRCODE='22023';END IF;
 IF p_report IN(17,18) THEN
  WITH q AS(
   SELECT CASE WHEN p_report=18 THEN to_char(p.payment_date,'YYYY') ELSE to_char(p.payment_date,'YYYY-MM') END period,
    s.student_number,s.full_name,a.academic_year,e.faculty_name,e.department_name,e.study_mode,p.currency,
    a.annual_fee::text annual_fee,p.amount::text installment_amount,p.amount::text paid_amount,'0.00'::text outstanding_amount,
    p.payment_date due_date,i.label||' · '||p.receipt_number label,'payment'::text installment_type,a.id account_id,a.student_id,p.receipt_number
   FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
   JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
   JOIN public.student_enrollments e ON e.id=a.enrollment_id
   WHERE a.status='active' AND (p_year IS NULL OR a.academic_year=p_year)
    AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
  )
  SELECT coalesce(jsonb_agg(to_jsonb(paged) ORDER BY paged.due_date DESC,paged.student_number),'[]'::jsonb),
   (SELECT count(*) FROM q),
   jsonb_build_object('assessed','—','collected','—','outstanding','—',
    'by_currency',coalesce((SELECT jsonb_agg(jsonb_build_object('currency',totals.currency,'collected',totals.collected::text) ORDER BY totals.currency)
     FROM (SELECT currency,sum(installment_amount::numeric) collected FROM q GROUP BY currency) totals),'[]'::jsonb))
  INTO v_rows,v_count,v_totals
  FROM (SELECT * FROM q ORDER BY due_date DESC,student_number LIMIT p_limit OFFSET p_offset) paged;
  RETURN jsonb_build_object('rows',v_rows,'count',v_count,'totals',v_totals,
   'currency_note','Collections are grouped by actual payment date and currency; IQD and USD are not combined.');
 END IF;
 WITH base AS(SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,a.annual_fee,e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.label,i.due_date,i.original_amount,coalesce((SELECT sum(p.amount) FROM public.tuition_payments p WHERE p.installment_id=i.id),0) paid,coalesce((SELECT sum(ad.amount) FROM public.tuition_adjustments ad WHERE ad.installment_id=i.id AND ad.adjustment_type IN('discount','waiver')),0) discounts,i.installment_type
 FROM public.student_tuition_accounts a JOIN public.students s ON s.id=a.student_id JOIN public.student_enrollments e ON e.id=a.enrollment_id JOIN public.tuition_installments i ON i.account_id=a.id WHERE a.status='active' AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR i.due_date>=p_start) AND (p_end IS NULL OR i.due_date<=p_end)),
 q AS(SELECT CASE WHEN p_report IN(16,18,20,22) THEN to_char(due_date,'YYYY') ELSE to_char(due_date,'YYYY-MM') END period,student_number,full_name,academic_year,faculty_name,department_name,study_mode,currency,annual_fee::text annual_fee,CASE WHEN p_report=21 THEN abs(original_amount)::text ELSE original_amount::text END installment_amount,paid::text paid_amount,CASE WHEN installment_type IN('discount','waiver') THEN '0.00' ELSE (original_amount-paid-discounts)::text END outstanding_amount,due_date,label,installment_type,account_id,student_id
 FROM base WHERE (p_report NOT IN(17,18) OR paid>0) AND (p_report NOT IN(19,20) OR original_amount-paid-discounts>0) AND (p_report NOT IN(21,22) OR installment_type IN('discount','waiver','increase')))
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.due_date DESC,x.student_number),'[]'::jsonb),count(*),jsonb_build_object('assessed',coalesce(sum(x.installment_amount::numeric),0)::text,'collected',coalesce(sum(x.paid_amount::numeric),0)::text,'outstanding',coalesce(sum(x.outstanding_amount::numeric),0)::text)
 INTO v_rows,v_count,v_totals FROM q x WHERE (p_report NOT IN(21,22) OR (p_report=21 AND x.installment_type IN('discount','waiver')) OR (p_report=22 AND x.installment_type='increase'));
 RETURN jsonb_build_object('rows',coalesce((SELECT jsonb_agg(to_jsonb(paged)) FROM (SELECT * FROM jsonb_to_recordset(v_rows) AS z(period text,student_number text,full_name text,academic_year text,faculty_name text,department_name text,study_mode text,currency text,annual_fee text,installment_amount text,paid_amount text,outstanding_amount text,due_date date,label text,installment_type text,account_id uuid,student_id uuid) ORDER BY due_date DESC,student_number LIMIT p_limit OFFSET p_offset) paged),'[]'::jsonb),'count',v_count,'totals',v_totals,'currency_note','IQD and USD are reported separately; do not combine currencies.');
END;$$;

ALTER FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,text) OWNER TO postgres;
ALTER FUNCTION public.activate_tuition_fee_schedule(uuid) OWNER TO postgres;
ALTER FUNCTION public.create_tuition_installment_plan(text,text,text,jsonb) OWNER TO postgres;
ALTER FUNCTION public.activate_tuition_installment_plan(uuid) OWNER TO postgres;
ALTER FUNCTION public.assess_student_tuition(uuid,uuid,uuid) OWNER TO postgres;
ALTER FUNCTION public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text) OWNER TO postgres;
ALTER FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text) OWNER TO postgres;
ALTER FUNCTION public.get_tuition_register(text,text,text,text,date,date) OWNER TO postgres;
ALTER FUNCTION public.get_tuition_receipt(uuid) OWNER TO postgres;
ALTER FUNCTION public.get_tuition_receipt_register(text,text,date,date) OWNER TO postgres;
ALTER FUNCTION public.get_tuition_financial_report_page(integer,date,date,text,integer,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,text),public.activate_tuition_fee_schedule(uuid),public.create_tuition_installment_plan(text,text,text,jsonb),public.activate_tuition_installment_plan(uuid),public.assess_student_tuition(uuid,uuid,uuid),public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text),public.record_tuition_payment(uuid,numeric,date,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_tuition_register(text,text,text,text,date,date),public.get_tuition_receipt(uuid),public.get_tuition_receipt_register(text,text,date,date),public.get_tuition_financial_report_page(integer,date,date,text,integer,integer) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,text),public.activate_tuition_fee_schedule(uuid),public.create_tuition_installment_plan(text,text,text,jsonb),public.activate_tuition_installment_plan(uuid),public.assess_student_tuition(uuid,uuid,uuid),public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text),public.record_tuition_payment(uuid,numeric,date,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_tuition_register(text,text,text,text,date,date),public.get_tuition_receipt(uuid),public.get_tuition_receipt_register(text,text,date,date),public.get_tuition_financial_report_page(integer,date,date,text,integer,integer) TO authenticated;
COMMENT ON TABLE public.tuition_payments IS 'Append-only payment register; each row is an immutable issued receipt, not proof of bank settlement.';
) OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid receipt filters' USING ERRCODE='22023';END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(q) ORDER BY q.payment_date DESC,q.receipt_number),'[]'::jsonb) INTO v_rows
 FROM (SELECT p.id receipt_id,p.receipt_number,p.amount::text amount,p.currency,p.payment_date,p.payment_method,p.reference_number,
  s.student_number,s.full_name,a.academic_year,e.faculty_name,e.department_name,i.label installment_label
  FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
  JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
  JOIN public.student_enrollments e ON e.id=a.enrollment_id
  WHERE (p_query IS NULL OR s.student_number ILIKE '%'||p_query||'%' OR s.full_name ILIKE '%'||p_query||'%' OR p.receipt_number ILIKE '%'||p_query||'%')
   AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
  ORDER BY p.payment_date DESC,p.receipt_number LIMIT 500) q;
 RETURN jsonb_build_object('rows',v_rows,'count',jsonb_array_length(v_rows));
END;$receipt$;
CREATE FUNCTION public.get_tuition_financial_report_page(p_report int,p_start date,p_end date,p_year text,p_limit int,p_offset int)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path='' AS $$
DECLARE v_rows jsonb;v_count bigint;v_totals jsonb;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('reports','view') OR NOT public.has_permission('reports','view_student_finance') OR NOT public.has_permission('student_finance','view') OR NOT public.has_permission('tuition','view') THEN RAISE EXCEPTION 'Report permission denied' USING ERRCODE='42501';END IF;
 IF p_report NOT BETWEEN 15 AND 23 OR p_limit NOT BETWEEN 1 AND 101 OR p_offset NOT BETWEEN 0 AND 1000000 OR (p_start IS NOT NULL AND p_end IS NOT NULL AND p_start>p_end) THEN RAISE EXCEPTION 'Invalid report filters' USING ERRCODE='22023';END IF;
 IF p_report IN(17,18) THEN
  WITH q AS(
   SELECT CASE WHEN p_report=18 THEN to_char(p.payment_date,'YYYY') ELSE to_char(p.payment_date,'YYYY-MM') END period,
    s.student_number,s.full_name,a.academic_year,e.faculty_name,e.department_name,e.study_mode,p.currency,
    a.annual_fee::text annual_fee,p.amount::text installment_amount,p.amount::text paid_amount,'0.00'::text outstanding_amount,
    p.payment_date due_date,i.label||' · '||p.receipt_number label,'payment'::text installment_type,a.id account_id,a.student_id,p.receipt_number
   FROM public.tuition_payments p JOIN public.tuition_installments i ON i.id=p.installment_id
   JOIN public.student_tuition_accounts a ON a.id=i.account_id JOIN public.students s ON s.id=a.student_id
   JOIN public.student_enrollments e ON e.id=a.enrollment_id
   WHERE a.status='active' AND (p_year IS NULL OR a.academic_year=p_year)
    AND (p_start IS NULL OR p.payment_date>=p_start) AND (p_end IS NULL OR p.payment_date<=p_end)
  )
  SELECT coalesce(jsonb_agg(to_jsonb(paged) ORDER BY paged.due_date DESC,paged.student_number),'[]'::jsonb),
   (SELECT count(*) FROM q),
   jsonb_build_object('assessed','—','collected','—','outstanding','—',
    'by_currency',coalesce((SELECT jsonb_agg(jsonb_build_object('currency',totals.currency,'collected',totals.collected::text) ORDER BY totals.currency)
     FROM (SELECT currency,sum(installment_amount::numeric) collected FROM q GROUP BY currency) totals),'[]'::jsonb))
  INTO v_rows,v_count,v_totals
  FROM (SELECT * FROM q ORDER BY due_date DESC,student_number LIMIT p_limit OFFSET p_offset) paged;
  RETURN jsonb_build_object('rows',v_rows,'count',v_count,'totals',v_totals,
   'currency_note','Collections are grouped by actual payment date and currency; IQD and USD are not combined.');
 END IF;
 WITH base AS(SELECT a.id account_id,a.student_id,s.student_number,s.full_name,a.academic_year,a.currency,a.annual_fee,e.faculty_name,e.department_name,e.study_mode,i.id installment_id,i.label,i.due_date,i.original_amount,coalesce((SELECT sum(p.amount) FROM public.tuition_payments p WHERE p.installment_id=i.id),0) paid,coalesce((SELECT sum(ad.amount) FROM public.tuition_adjustments ad WHERE ad.installment_id=i.id AND ad.adjustment_type IN('discount','waiver')),0) discounts,i.installment_type
 FROM public.student_tuition_accounts a JOIN public.students s ON s.id=a.student_id JOIN public.student_enrollments e ON e.id=a.enrollment_id JOIN public.tuition_installments i ON i.account_id=a.id WHERE a.status='active' AND (p_year IS NULL OR a.academic_year=p_year) AND (p_start IS NULL OR i.due_date>=p_start) AND (p_end IS NULL OR i.due_date<=p_end)),
 q AS(SELECT CASE WHEN p_report IN(16,18,20,22) THEN to_char(due_date,'YYYY') ELSE to_char(due_date,'YYYY-MM') END period,student_number,full_name,academic_year,faculty_name,department_name,study_mode,currency,annual_fee::text annual_fee,CASE WHEN p_report=21 THEN abs(original_amount)::text ELSE original_amount::text END installment_amount,paid::text paid_amount,CASE WHEN installment_type IN('discount','waiver') THEN '0.00' ELSE (original_amount-paid-discounts)::text END outstanding_amount,due_date,label,installment_type,account_id,student_id
 FROM base WHERE (p_report NOT IN(17,18) OR paid>0) AND (p_report NOT IN(19,20) OR original_amount-paid-discounts>0) AND (p_report NOT IN(21,22) OR installment_type IN('discount','waiver','increase')))
 SELECT coalesce(jsonb_agg(to_jsonb(x) ORDER BY x.due_date DESC,x.student_number),'[]'::jsonb),count(*),jsonb_build_object('assessed',coalesce(sum(x.installment_amount::numeric),0)::text,'collected',coalesce(sum(x.paid_amount::numeric),0)::text,'outstanding',coalesce(sum(x.outstanding_amount::numeric),0)::text)
 INTO v_rows,v_count,v_totals FROM q x WHERE (p_report NOT IN(21,22) OR (p_report=21 AND x.installment_type IN('discount','waiver')) OR (p_report=22 AND x.installment_type='increase'));
 RETURN jsonb_build_object('rows',coalesce((SELECT jsonb_agg(to_jsonb(paged)) FROM (SELECT * FROM jsonb_to_recordset(v_rows) AS z(period text,student_number text,full_name text,academic_year text,faculty_name text,department_name text,study_mode text,currency text,annual_fee text,installment_amount text,paid_amount text,outstanding_amount text,due_date date,label text,installment_type text,account_id uuid,student_id uuid) ORDER BY due_date DESC,student_number LIMIT p_limit OFFSET p_offset) paged),'[]'::jsonb),'count',v_count,'totals',v_totals,'currency_note','IQD and USD are reported separately; do not combine currencies.');
END;$$;

ALTER FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,text) OWNER TO postgres;
ALTER FUNCTION public.activate_tuition_fee_schedule(uuid) OWNER TO postgres;
ALTER FUNCTION public.create_tuition_installment_plan(text,text,text,jsonb) OWNER TO postgres;
ALTER FUNCTION public.activate_tuition_installment_plan(uuid) OWNER TO postgres;
ALTER FUNCTION public.assess_student_tuition(uuid,uuid,uuid) OWNER TO postgres;
ALTER FUNCTION public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text) OWNER TO postgres;
ALTER FUNCTION public.record_tuition_payment(uuid,numeric,date,text,text) OWNER TO postgres;
ALTER FUNCTION public.get_tuition_register(text,text,text,text,date,date) OWNER TO postgres;
ALTER FUNCTION public.get_tuition_receipt(uuid) OWNER TO postgres;
ALTER FUNCTION public.get_tuition_financial_report_page(integer,date,date,text,integer,integer) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,text),public.activate_tuition_fee_schedule(uuid),public.create_tuition_installment_plan(text,text,text,jsonb),public.activate_tuition_installment_plan(uuid),public.assess_student_tuition(uuid,uuid,uuid),public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text),public.record_tuition_payment(uuid,numeric,date,text,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.get_tuition_register(text,text,text,text,date,date),public.get_tuition_receipt(uuid),public.get_tuition_financial_report_page(integer,date,date,text,integer,integer) FROM PUBLIC,anon,service_role;
GRANT EXECUTE ON FUNCTION public.create_tuition_fee_schedule(text,text,text,text,text,numeric,text,date,text),public.activate_tuition_fee_schedule(uuid),public.create_tuition_installment_plan(text,text,text,jsonb),public.activate_tuition_installment_plan(uuid),public.assess_student_tuition(uuid,uuid,uuid),public.add_tuition_adjustment(uuid,uuid,text,text,numeric,date,date,text,text,text),public.record_tuition_payment(uuid,numeric,date,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_tuition_register(text,text,text,text,date,date),public.get_tuition_receipt(uuid),public.get_tuition_financial_report_page(integer,date,date,text,integer,integer) TO authenticated;
COMMENT ON TABLE public.tuition_payments IS 'Append-only payment register; each row is an immutable issued receipt, not proof of bank settlement.';
