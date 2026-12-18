-- Fixed Assets: auditable asset register, straight-line estimates, and controlled disposal.
-- Depreciation is an operational estimate only; no journal posting is performed.

INSERT INTO public.permissions (module, action, description)
VALUES
 ('assets','view','View the fixed asset register and depreciation estimates'),
 ('assets','create','Create fixed asset records'),
 ('assets','edit','Edit descriptive fixed asset details'),
 ('assets','dispose','Record fixed asset disposals'),
 ('assets','view_audit','View fixed asset audit events')
ON CONFLICT (module,action) DO NOTHING;

CREATE TABLE public.fixed_assets (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 asset_tag varchar(50) NOT NULL UNIQUE,
 asset_name varchar(200) NOT NULL,
 category varchar(100) NOT NULL,
 description text NULL,
 serial_number varchar(100) NULL,
 acquisition_date date NOT NULL,
 depreciation_start_date date NOT NULL,
 acquisition_cost numeric(20,2) NOT NULL,
 residual_value numeric(20,2) NOT NULL DEFAULT 0,
 useful_life_months integer NOT NULL,
 currency_code varchar(3) NOT NULL REFERENCES public.currencies(currency_code) ON DELETE RESTRICT,
 location text NULL,
 custodian_name text NULL,
 status varchar(20) NOT NULL DEFAULT 'active',
 disposal_date date NULL,
 disposal_proceeds numeric(20,2) NULL,
 disposal_reason text NULL,
 created_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 created_at timestamptz NOT NULL DEFAULT now(),
 updated_at timestamptz NOT NULL DEFAULT now(),
 CONSTRAINT fixed_assets_tag_nonblank CHECK (length(btrim(asset_tag)) BETWEEN 1 AND 50),
 CONSTRAINT fixed_assets_name_nonblank CHECK (length(btrim(asset_name)) BETWEEN 1 AND 200),
 CONSTRAINT fixed_assets_category_nonblank CHECK (length(btrim(category)) BETWEEN 1 AND 100),
 CONSTRAINT fixed_assets_dates_check CHECK (depreciation_start_date >= acquisition_date),
 CONSTRAINT fixed_assets_cost_check CHECK (acquisition_cost > 0 AND acquisition_cost <> 'NaN'::numeric),
 CONSTRAINT fixed_assets_residual_check CHECK (residual_value >= 0 AND residual_value <= acquisition_cost AND residual_value <> 'NaN'::numeric),
 CONSTRAINT fixed_assets_life_check CHECK (useful_life_months BETWEEN 1 AND 1200),
 CONSTRAINT fixed_assets_status_check CHECK (status IN ('active','disposed')),
 CONSTRAINT fixed_assets_disposal_check CHECK (
   (status='active' AND disposal_date IS NULL AND disposal_proceeds IS NULL AND disposal_reason IS NULL)
   OR
   (status='disposed' AND disposal_date IS NOT NULL AND disposal_date >= acquisition_date
    AND disposal_proceeds IS NOT NULL AND disposal_proceeds >= 0
    AND disposal_reason IS NOT NULL AND length(btrim(disposal_reason)) BETWEEN 1 AND 2000)
 )
);

CREATE INDEX fixed_assets_status_idx ON public.fixed_assets(status, asset_tag);
CREATE INDEX fixed_assets_acquisition_date_idx ON public.fixed_assets(acquisition_date DESC);

ALTER TABLE public.fixed_assets ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fixed_assets FORCE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.fixed_assets FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.fixed_assets TO authenticated;
GRANT INSERT (asset_tag,asset_name,category,description,serial_number,acquisition_date,
 depreciation_start_date,acquisition_cost,residual_value,useful_life_months,currency_code,
 location,custodian_name) ON TABLE public.fixed_assets TO authenticated;
GRANT UPDATE (asset_name,category,description,serial_number,depreciation_start_date,
 residual_value,useful_life_months,location,custodian_name) ON TABLE public.fixed_assets TO authenticated;

CREATE POLICY fixed_assets_select_permission ON public.fixed_assets
 FOR SELECT TO authenticated USING (public.has_permission('assets','view'));
CREATE POLICY fixed_assets_insert_permission ON public.fixed_assets
 FOR INSERT TO authenticated WITH CHECK (public.has_permission('assets','create') AND created_by=auth.uid());
CREATE POLICY fixed_assets_update_permission ON public.fixed_assets
 FOR UPDATE TO authenticated USING (public.has_permission('assets','edit'))
 WITH CHECK (public.has_permission('assets','edit'));

CREATE OR REPLACE FUNCTION public.set_fixed_asset_updated_at()
RETURNS trigger LANGUAGE plpgsql SET search_path=''
AS $function$
BEGIN NEW.updated_at:=now(); RETURN NEW; END;
$function$;
REVOKE ALL ON FUNCTION public.set_fixed_asset_updated_at() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER fixed_assets_updated_at BEFORE UPDATE ON public.fixed_assets
 FOR EACH ROW EXECUTE FUNCTION public.set_fixed_asset_updated_at();

CREATE OR REPLACE FUNCTION public.audit_fixed_asset_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
BEGIN
 IF TG_OP='INSERT' THEN
  INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,new_values)
  VALUES(auth.uid(),'CREATE','assets','fixed_assets',NEW.id,'Created fixed asset record',
   jsonb_build_object('asset_tag',NEW.asset_tag,'asset_name',NEW.asset_name,'category',NEW.category,
    'acquisition_date',NEW.acquisition_date,'acquisition_cost',NEW.acquisition_cost::text,
    'currency_code',NEW.currency_code,'useful_life_months',NEW.useful_life_months));
  RETURN NEW;
 END IF;
 INSERT INTO public.audit_logs(user_id,action,module,table_name,record_id,description,old_values,new_values)
 VALUES(auth.uid(),CASE WHEN OLD.status='active' AND NEW.status='disposed' THEN 'DISPOSE' ELSE 'UPDATE' END,
  'assets','fixed_assets',NEW.id,
  CASE WHEN OLD.status='active' AND NEW.status='disposed' THEN 'Disposed fixed asset' ELSE 'Updated fixed asset record' END,
  jsonb_build_object('asset_name',OLD.asset_name,'category',OLD.category,'location',OLD.location,
   'custodian_name',OLD.custodian_name,'status',OLD.status),
  jsonb_build_object('asset_name',NEW.asset_name,'category',NEW.category,'location',NEW.location,
   'custodian_name',NEW.custodian_name,'status',NEW.status,'disposal_date',NEW.disposal_date,
   'disposal_proceeds',NEW.disposal_proceeds::text,'disposal_reason',NEW.disposal_reason));
 RETURN NEW;
END;
$function$;
ALTER FUNCTION public.audit_fixed_asset_change() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.audit_fixed_asset_change() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER fixed_assets_audit_change AFTER INSERT OR UPDATE ON public.fixed_assets
 FOR EACH ROW EXECUTE FUNCTION public.audit_fixed_asset_change();

CREATE OR REPLACE FUNCTION public.list_fixed_asset_register(p_as_of_date date)
RETURNS TABLE (
 id uuid,asset_tag text,asset_name text,category text,description text,serial_number text,
 acquisition_date date,depreciation_start_date date,acquisition_cost text,residual_value text,
 useful_life_months integer,currency_code text,location text,custodian_name text,status text,
 disposal_date date,disposal_proceeds text,disposal_reason text,monthly_depreciation text,
 accumulated_depreciation text,net_book_value text
)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=''
AS $function$
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('assets','view') THEN
  RAISE EXCEPTION 'Permission denied: assets.view is required' USING ERRCODE='42501';
 END IF;
 IF p_as_of_date IS NULL THEN RAISE EXCEPTION 'An as-of date is required.' USING ERRCODE='22023'; END IF;

 RETURN QUERY
 WITH asset_months AS (
  SELECT a.*,
   least(p_as_of_date,coalesce(a.disposal_date,p_as_of_date)) AS effective_date,
   CASE WHEN least(p_as_of_date,coalesce(a.disposal_date,p_as_of_date)) < a.depreciation_start_date THEN 0
    ELSE least(a.useful_life_months,
     (extract(year from least(p_as_of_date,coalesce(a.disposal_date,p_as_of_date)))::integer
      - extract(year from a.depreciation_start_date)::integer)*12
     + extract(month from least(p_as_of_date,coalesce(a.disposal_date,p_as_of_date)))::integer
      - extract(month from a.depreciation_start_date)::integer + 1)
   END AS months_in_service
  FROM public.fixed_assets a
 ), asset_values AS (
  SELECT m.*,
   round((m.acquisition_cost-m.residual_value)/m.useful_life_months,2) AS monthly_amount,
   CASE WHEN m.months_in_service >= m.useful_life_months THEN m.acquisition_cost-m.residual_value
    ELSE least(m.acquisition_cost-m.residual_value,
      round((m.acquisition_cost-m.residual_value)/m.useful_life_months,2)*m.months_in_service)
   END AS accumulated_amount
  FROM asset_months m
 )
 SELECT v.id,v.asset_tag::text,v.asset_name::text,v.category::text,v.description::text,v.serial_number::text,
  v.acquisition_date,v.depreciation_start_date,v.acquisition_cost::text,v.residual_value::text,
  v.useful_life_months,v.currency_code::text,v.location::text,v.custodian_name::text,v.status::text,
  v.disposal_date,v.disposal_proceeds::text,v.disposal_reason::text,
  v.monthly_amount::text,v.accumulated_amount::text,(v.acquisition_cost-v.accumulated_amount)::text
 FROM asset_values v
 ORDER BY v.asset_tag,v.id;
END;
$function$;
ALTER FUNCTION public.list_fixed_asset_register(date) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.list_fixed_asset_register(date) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.list_fixed_asset_register(date) TO authenticated;

CREATE OR REPLACE FUNCTION public.dispose_fixed_asset(
 p_asset_id uuid,p_disposal_date date,p_proceeds numeric,p_reason text
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $function$
DECLARE v_asset public.fixed_assets%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('assets','dispose') THEN
  RAISE EXCEPTION 'Permission denied: assets.dispose is required' USING ERRCODE='42501';
 END IF;
 IF p_asset_id IS NULL OR p_disposal_date IS NULL OR p_proceeds IS NULL OR p_proceeds='NaN'::numeric OR p_proceeds<0 OR p_proceeds>=1000000000000000000
  OR p_proceeds<>round(p_proceeds,2) OR p_reason IS NULL OR length(btrim(p_reason)) NOT BETWEEN 1 AND 2000 THEN
  RAISE EXCEPTION 'Valid disposal date, proceeds and reason are required.' USING ERRCODE='22023';
 END IF;
 SELECT * INTO v_asset FROM public.fixed_assets WHERE id=p_asset_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Fixed asset not found.' USING ERRCODE='P0002'; END IF;
 IF v_asset.status<>'active' THEN RAISE EXCEPTION 'Only active assets can be disposed.' USING ERRCODE='22023'; END IF;
 IF p_disposal_date<v_asset.acquisition_date THEN RAISE EXCEPTION 'Disposal date cannot precede acquisition.' USING ERRCODE='22023'; END IF;
 UPDATE public.fixed_assets SET status='disposed',disposal_date=p_disposal_date,
  disposal_proceeds=p_proceeds,disposal_reason=btrim(p_reason) WHERE id=p_asset_id;
END;
$function$;
ALTER FUNCTION public.dispose_fixed_asset(uuid,date,numeric,text) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.dispose_fixed_asset(uuid,date,numeric,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.dispose_fixed_asset(uuid,date,numeric,text) TO authenticated;
