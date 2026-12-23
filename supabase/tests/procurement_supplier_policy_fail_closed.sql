-- Regression coverage for fail-closed Procurement supplier requirements.
-- Runs after all migrations in the disposable local database harness.

\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (
  id, aud, role, email, encrypted_password, raw_app_meta_data,
  raw_user_meta_data, created_at, updated_at
)
VALUES (
  'cccccccc-1000-4000-8000-000000000001',
  'authenticated', 'authenticated',
  'procurement-policy-fail-closed@example.invalid', '',
  '{}'::jsonb, '{}'::jsonb, now(), now()
);

INSERT INTO auth.users(id,aud,role,email) VALUES
 ('cccccccc-1000-4000-8000-000000000002','authenticated','authenticated','procurement-checker@example.invalid');

INSERT INTO public.institutional_policy_settings (
  setting_key, category, label, value_text, value_type,
  effective_from, effective_to, version, status,
  created_by, approved_by, approved_at, approval_reference
)
VALUES (
  'procurement.options', 'Procurement', 'Synthetic valid supplier policy',
  '{"procurement_methods":[],"purchasing_categories":[],"currencies":[],"supplier_requirements":{"require_email":false,"require_phone":false,"require_address":false,"require_tax_id":false}}',
  'json', DATE '2026-01-01', DATE '2026-12-31', 9001, 'active',
  'cccccccc-1000-4000-8000-000000000001',
  'cccccccc-1000-4000-8000-000000000002',
  now(), 'SYNTHETIC-PROCUREMENT-POLICY'
);

DO $assert_fail_closed_supplier_requirements$
DECLARE
  v_bad_values jsonb[] := ARRAY[
    '{"supplier_requirements":{}}'::jsonb,
    '{"supplier_requirements":{"require_email":null,"require_phone":false,"require_address":false,"require_tax_id":false}}'::jsonb,
    '{"supplier_requirements":{"require_email":"yes","require_phone":false,"require_address":false,"require_tax_id":false}}'::jsonb,
    '{"supplier_requirements":null}'::jsonb
  ];
  v_bad jsonb;
  v_index integer := 0;
  v_rejected boolean;
BEGIN
  IF private.procurement_supplier_requirements_met(
    NULL, NULL, NULL, NULL, DATE '2025-12-31'
  ) THEN
    RAISE EXCEPTION 'Supplier requirements passed without an effective Procurement policy.';
  END IF;

  IF NOT private.procurement_supplier_requirements_met(
    NULL, NULL, NULL, NULL, DATE '2026-06-01'
  ) THEN
    RAISE EXCEPTION 'Explicit false supplier requirements should permit omitted optional fields.';
  END IF;

  -- A configured true flag requires the corresponding supplier field.
  INSERT INTO public.institutional_policy_settings (
    setting_key, category, label, value_text, value_type,
    effective_from, effective_to, version, status,
    created_by, approved_by, approved_at, approval_reference
  )
  VALUES (
    'procurement.options', 'Procurement', 'Synthetic email-required policy',
    '{"procurement_methods":[],"purchasing_categories":[],"currencies":[],"supplier_requirements":{"require_email":true,"require_phone":false,"require_address":false,"require_tax_id":false}}',
    'json', DATE '2027-01-01', NULL, 9002, 'active',
    'cccccccc-1000-4000-8000-000000000001',
    'cccccccc-1000-4000-8000-000000000002',
    now(), 'SYNTHETIC-PROCUREMENT-POLICY-EMAIL'
  );

  IF private.procurement_supplier_requirements_met(
    NULL, NULL, NULL, NULL, DATE '2027-02-01'
  ) THEN
    RAISE EXCEPTION 'A required email field was accepted when empty.';
  END IF;

  IF NOT private.procurement_supplier_requirements_met(
    'supplier@example.invalid', NULL, NULL, NULL, DATE '2027-02-01'
  ) THEN
    RAISE EXCEPTION 'A present required email field was rejected.';
  END IF;

  -- Malformed active policy versions must be rejected at the activation
  -- boundary, not interpreted as "not required" by supplier creation.
  FOREACH v_bad IN ARRAY v_bad_values
  LOOP
    v_index := v_index + 1;
    v_rejected := false;
    BEGIN
      INSERT INTO public.institutional_policy_settings (
        setting_key, category, label, value_text, value_type,
        effective_from, version, status,
        created_by, approved_by, approved_at, approval_reference
      )
      VALUES (
        'procurement.options', 'Procurement', 'Synthetic malformed policy',
        v_bad::text, 'json', DATE '2030-01-01', 9100 + v_index, 'active',
        'cccccccc-1000-4000-8000-000000000001',
        'cccccccc-1000-4000-8000-000000000002',
        now(), 'SYNTHETIC-MALFORMED-POLICY'
      );
    EXCEPTION WHEN check_violation THEN
      v_rejected := true;
    END;
    IF NOT v_rejected THEN
      RAISE EXCEPTION 'Malformed active Procurement supplier policy % was accepted.', v_index;
    END IF;
  END LOOP;
END;
$assert_fail_closed_supplier_requirements$;

INSERT INTO public.permissions(module,action,description) VALUES
 ('procurement','create','Synthetic procurement test'),('procurement','view','Synthetic procurement test')
 ON CONFLICT (module,action) DO NOTHING;
INSERT INTO public.roles(name,description) VALUES
 ('synthetic-purchase-maker','Synthetic procurement maker'),('synthetic-purchase-checker','Synthetic procurement checker');
INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p WHERE p.module='procurement' AND
 ((r.name='synthetic-purchase-maker' AND p.action IN ('view','create','submit','approve')) OR
  (r.name='synthetic-purchase-checker' AND p.action IN ('view','approve','receive')));
INSERT INTO public.user_roles(user_id,role_id)
SELECT CASE r.name WHEN 'synthetic-purchase-maker' THEN 'cccccccc-1000-4000-8000-000000000001'::uuid
 ELSE 'cccccccc-1000-4000-8000-000000000002'::uuid END,r.id
FROM public.roles r WHERE r.name IN ('synthetic-purchase-maker','synthetic-purchase-checker');

INSERT INTO public.role_permissions(role_id,permission_id)
SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p WHERE p.module='purchase_requisitions' AND
 ((r.name='synthetic-purchase-maker' AND p.action IN ('create','view_own','review')) OR
  (r.name='synthetic-purchase-checker' AND p.action='review'));

INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,
 created_by,approved_by,approved_at,approval_reference)
VALUES
 ('procurement.options','Procurement','Synthetic options for order execution',
  '{"procurement_methods":[{"value":"synthetic_method"}],"purchasing_categories":[{"value":"synthetic_category"}],
    "currencies":[{"value":"IQD"}],"payment_terms":[{"value":"synthetic_terms"}],
    "supplier_requirements":{"require_email":false,"require_phone":false,"require_address":false,"require_tax_id":false}}',
  'json',CURRENT_DATE,9999,'active','cccccccc-1000-4000-8000-000000000001','cccccccc-1000-4000-8000-000000000002',now(),'SYN-PROCUREMENT-OPTIONS'),
 ('procurement.requisitions','Procurement','Synthetic requisition policy',
  '{"quantity_scale":2,"require_unit":false,"require_evidence":true,"required_categories":["synthetic_category"]}',
  'json',CURRENT_DATE,1,'active','cccccccc-1000-4000-8000-000000000001','cccccccc-1000-4000-8000-000000000002',now(),'SYN-REQUISITION-POLICY'),
 ('procurement.workflow','Procurement','Synthetic order policy',
  '{"currencies":{"IQD":{"tax_percent":10,"high_approval_from":null}},"quantity_scale":2,"rounding":"round_2",
    "allow_partial_receipts":true,"require_receipt_evidence":true,"independent_receiver":false}',
  'json',CURRENT_DATE,1,'active','cccccccc-1000-4000-8000-000000000001','cccccccc-1000-4000-8000-000000000002',now(),'SYN-PROCUREMENT-WORKFLOW'),
 ('budget.options','Budget','Synthetic optional budget',
  '{"fiscal_start_month":1,"allocation_scope":"account","currencies":{"IQD":{"high_approval_from":null}},
    "procurement_control":"disabled","expense_control":"disabled","enforce_spending_limit":true,
    "allow_transfers":false,"allow_cross_unit_transfers":false,"allow_carry_forward":false}',
  'json',CURRENT_DATE,1,'active','cccccccc-1000-4000-8000-000000000001','cccccccc-1000-4000-8000-000000000002',now(),'SYN-PROCUREMENT-BUDGET');

DO $purchase_workflow$
DECLARE
 maker uuid:='cccccccc-1000-4000-8000-000000000001';
 checker uuid:='cccccccc-1000-4000-8000-000000000002';
 supplier uuid;
 order_id uuid;
 requisition_id uuid;
 line_id uuid;
 receipt uuid;
 received jsonb;
 result jsonb;
BEGIN
 SET LOCAL ROLE authenticated;
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 INSERT INTO public.suppliers(supplier_code,supplier_name) VALUES('SYN-WORKFLOW-SUPPLIER','Synthetic supplier') RETURNING id INTO supplier;
 INSERT INTO public.purchase_orders(po_number,supplier_id,order_date,currency_code,procurement_method,purchasing_category)
 VALUES('SYN-WORKFLOW-PO',supplier,CURRENT_DATE,'IQD','synthetic_method','synthetic_category') RETURNING id INTO order_id;
 PERFORM public.purchase_order_operation(order_id,'save_lines',
   '{"payment_terms":"synthetic_terms","lines":[{"description":"Synthetic item","unit":"test unit","quantity":"4","unit_price":"10.50"}]}');
 BEGIN
  PERFORM public.purchase_order_operation(order_id,'submit','{"reference":"SYN-SUBMISSION"}');
  RAISE EXCEPTION 'Purchase order submitted without its required requisition';
 EXCEPTION WHEN check_violation THEN IF SQLERRM<>'requisition_required' THEN RAISE; END IF;
 END;
 requisition_id:=public.purchase_requisition_action('create',jsonb_build_object(
   'request_id',gen_random_uuid(),'reference','SYN-REQ','justification','Synthetic request','evidence','SYN-REQ-EVIDENCE',
   'needed_on',CURRENT_DATE,'category','synthetic_category','currency','IQD',
   'lines','[{"description":"Synthetic item","unit":"test unit","quantity":"4"}]'::jsonb));
 BEGIN
  PERFORM public.purchase_requisition_action('approved',jsonb_build_object('id',requisition_id,'reference','SELF-REQUEST'));
  RAISE EXCEPTION 'Requisition self-approval was possible';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 PERFORM public.purchase_requisition_action('approved',jsonb_build_object('id',requisition_id,'reference','SYN-APPROVED-REQ'));
 PERFORM set_config('request.jwt.claim.sub',maker::text,true);
 PERFORM public.purchase_requisition_action('link',jsonb_build_object('id',requisition_id,'order_id',order_id));
 PERFORM public.purchase_order_operation(order_id,'submit','{"reference":"SYN-SUBMISSION"}');
 BEGIN
  PERFORM public.purchase_order_operation(order_id,'approve','{"reference":"SYN-SELF-APPROVAL"}');
  RAISE EXCEPTION 'Purchase order self-approval was possible';
 EXCEPTION WHEN insufficient_privilege THEN NULL;
 END;
 PERFORM set_config('request.jwt.claim.sub',checker::text,true);
 PERFORM public.purchase_order_operation(order_id,'approve','{"reference":"SYN-APPROVAL"}');
 result:=public.read_purchase_order_workflow(order_id);
 line_id:=(result->'lines'->0->>'id')::uuid;
 IF (result->>'total')::numeric<>46.20 OR line_id IS NULL THEN RAISE EXCEPTION 'Purchase amount or line is wrong'; END IF;
 received:=jsonb_build_object('received_on',CURRENT_DATE,'reference','SYN-RECEIVED-ONE',
   'evidence','SYN-EVIDENCE','lines',jsonb_build_array(jsonb_build_object('id',line_id,'quantity','3.5')));
 receipt:=public.purchase_order_operation(order_id,'receive',received);
 IF receipt IS DISTINCT FROM public.purchase_order_operation(order_id,'receive',received) THEN
  RAISE EXCEPTION 'A receipt replay was not idempotent';
 END IF;
 BEGIN
  PERFORM public.purchase_order_operation(order_id,'receive',jsonb_build_object('received_on',CURRENT_DATE,'reference','SYN-OVER-RECEIPT',
   'evidence','SYN-EVIDENCE','lines',jsonb_build_array(jsonb_build_object('id',line_id,'quantity','1'))));
  RAISE EXCEPTION 'Excess receipt was possible';
 EXCEPTION WHEN check_violation THEN NULL;
 END;
 PERFORM public.purchase_order_operation(order_id,'receive',jsonb_build_object('received_on',CURRENT_DATE,'reference','SYN-RECEIVED-TWO',
   'evidence','SYN-EVIDENCE','lines',jsonb_build_array(jsonb_build_object('id',line_id,'quantity','0.5'))));
 result:=public.read_purchase_order_workflow(order_id);
 IF result->>'status'<>'completed' OR jsonb_array_length(result->'receipts')<>2 THEN
  RAISE EXCEPTION 'Completed order or receipt history was not correct';
 END IF;
 RESET ROLE;
END;
$purchase_workflow$;

ROLLBACK;
