import assert from "node:assert/strict";
import { spawn, spawnSync } from "node:child_process";
import { setTimeout as delay } from "node:timers/promises";
import { randomUUID } from "node:crypto";

// Run only in the unique, repository-owned disposable Supabase container.
const [container, project] = process.argv.slice(2);
if (!/^su-ifms-r1r2-[a-z0-9-]+$/.test(project ?? "") || container !== `supabase_db_${project}`) {
  throw new Error("Financial operations check requires the owned disposable database.");
}
function run(args, input) {
  const result = spawnSync("docker", args, { input, encoding: "utf8", maxBuffer: 4 * 1024 * 1024 });
  if (result.status !== 0) throw new Error((result.stderr || "Docker command failed.").slice(-2000));
  return result.stdout.trim();
}
assert.equal(run(["inspect", "--format", '{{index .Config.Labels "com.supabase.cli.project"}}', container]), project);
const args = ["exec", "-i", container, "psql", "-U", "postgres", "-d", "postgres", "-X", "-qAt", "-v", "ON_ERROR_STOP=1"];
const sql = (query) => run(args, query);
const maker = "be260000-0000-4000-8000-000000000001";
const reviewer = "be260000-0000-4000-8000-000000000002";
const refs = ["payment-rc","payment-rr","payment-retry","correction-rc","correction-rr"];
const orders = ["receive-rc","receive-rr","receive-retry"];
const policies = [
 ["procurement.options","Procurement",{"procurement_methods":[{"value":"fixture_method"}],"purchasing_categories":[{"value":"fixture_category"}],"currencies":[{"value":"IQD"}],"payment_terms":[{"value":"fixture_terms"}],"supplier_requirements":{"require_email":false,"require_phone":false,"require_address":false,"require_tax_id":false}}],
 ["procurement.requisitions","Procurement",{"quantity_scale":2,"require_unit":false,"require_evidence":false,"required_categories":[]}],
 ["procurement.workflow","Procurement",{"currencies":{"IQD":{"tax_percent":0,"high_approval_from":null}},"quantity_scale":2,"rounding":"round_2","allow_partial_receipts":true,"require_receipt_evidence":false,"independent_receiver":false}],
 ["expenses.options","Expenses",{"categories":[{"value":"fixture_category"}],"currencies":[{"value":"IQD"}],"payment_methods":[{"value":"cash"}]}],
 ["expenses.workflow","Expenses",{"currencies":{"IQD":{"tax_percent":0,"fixed_fee":0,"high_approval_from":null,"reimbursement_max":null}},"recognition":"cash","rounding":"round_2","invoice_match":"received","allow_partial_payments":true,"allow_prior_payment_date":true,"require_supporting_document":true,"require_reimbursement_evidence":true}],
 ["budget.options","Budget",{"fiscal_start_month":1,"allocation_scope":"account","currencies":{"IQD":{"high_approval_from":null}},"procurement_control":"disabled","expense_control":"disabled","enforce_spending_limit":true,"allow_transfers":false,"allow_cross_unit_transfers":false,"allow_carry_forward":false}],
 ["expenses.corrections","Expenses",{"allow_recovery":true,"allow_reissue":true,"allow_partial":true,"recovery_budget_mode":"retain","partial_journal_rounding":"exact","journal_date_rule":"open_period_date"}],
];
const values = policies.map(([key,category,body])=>`('${key}','${category}','Synthetic financial concurrency fixture', '${JSON.stringify(body)}','json',CURRENT_DATE,1,'active','${maker}','${reviewer}',now(),'SYN-CONCURRENCY')`).join(",");
sql(`
BEGIN;
INSERT INTO auth.users(id,aud,role,email) VALUES
 ('${maker}','authenticated','authenticated','financial-race-maker@example.invalid'),
 ('${reviewer}','authenticated','authenticated','financial-race-reviewer@example.invalid');
INSERT INTO public.roles(name,description) VALUES ('synthetic-financial-race','Synthetic concurrency checks only');
INSERT INTO public.role_permissions(role_id,permission_id)
 SELECT r.id,p.id FROM public.roles r CROSS JOIN public.permissions p WHERE r.name='synthetic-financial-race'
 AND p.module IN ('expenses','procurement');
INSERT INTO public.user_roles(user_id,role_id)
 SELECT u.id,r.id FROM auth.users u CROSS JOIN public.roles r
 WHERE r.name='synthetic-financial-race' AND u.id IN ('${maker}','${reviewer}');
INSERT INTO public.institutional_policy_settings(setting_key,category,label,value_text,value_type,effective_from,version,status,created_by,approved_by,approved_at,approval_reference)
 VALUES ${values};
DO $fixture$
DECLARE expense uuid; payment uuid; supplier uuid; po uuid; ref text;
BEGIN
 SET LOCAL ROLE authenticated;
 FOREACH ref IN ARRAY ARRAY[${refs.map(x=>"'"+x+"'").join(",")}] LOOP
  PERFORM set_config('request.jwt.claim.sub','${maker}',true);
  expense:=public.create_expense_record('SYN-RACE-'||ref,'direct','fixture_category','Synthetic expense',CURRENT_DATE,NULL,100,'IQD',NULL,NULL,NULL,'SYN-DOC');
  PERFORM public.transition_expense_record(expense,'submit',NULL);
  PERFORM set_config('request.jwt.claim.sub','${reviewer}',true);
  PERFORM public.transition_expense_record(expense,'approve',NULL);
  IF ref LIKE 'correction-%' THEN
   payment:=public.record_expense_payment(expense,100,'IQD',CURRENT_DATE,'cash','SYN-BASE',NULL);
   PERFORM set_config('request.jwt.claim.sub','${maker}',true);
   PERFORM public.decide_expense_payment(expense,payment,'confirmed','SYN-BASE-SETTLED');
  END IF;
 END LOOP;
 PERFORM set_config('request.jwt.claim.sub','${maker}',true);
 INSERT INTO public.suppliers(supplier_code,supplier_name) VALUES ('SYN-RACE-SUP','Synthetic supplier') RETURNING id INTO supplier;
 FOREACH ref IN ARRAY ARRAY[${orders.map(x=>"'"+x+"'").join(",")}] LOOP
  PERFORM set_config('request.jwt.claim.sub','${maker}',true);
  INSERT INTO public.purchase_orders(po_number,supplier_id,order_date,currency_code,procurement_method,purchasing_category)
   VALUES('SYN-RACE-'||ref,supplier,CURRENT_DATE,'IQD','fixture_method','fixture_category') RETURNING id INTO po;
  PERFORM public.purchase_order_operation(po,'save_lines','{"payment_terms":"fixture_terms","lines":[{"description":"Synthetic part","unit":"unit","quantity":"10","unit_price":"10.00"}]}');
  PERFORM public.purchase_order_operation(po,'submit','{"reference":"SYN-SUBMIT"}');
  PERFORM set_config('request.jwt.claim.sub','${reviewer}',true);
  PERFORM public.purchase_order_operation(po,'approve','{"reference":"SYN-APPROVE"}');
 END LOOP;
 RESET ROLE;
END $fixture$;
COMMIT;
`);
function session(tag) {
  const c=spawn("docker",args,{stdio:["pipe","pipe","pipe"]});
  let stdout="",stderr="",closed=false,status=null;
  c.stdout.on("data",x=>{stdout+=x});c.stderr.on("data",x=>{stderr+=x});
  c.stdin.on("error",()=>{});c.on("close",code=>{closed=true;status=code});
  c.stdin.write(`\\set VERBOSITY verbose\nSET application_name='${tag}'; SET statement_timeout='20s';\n`);
  async function until(mark) {
    const start=Date.now();
    while(!stdout.split(/\r?\n/).includes(mark)&&!closed&&Date.now()-start<15000)await delay(25);
    if(!stdout.split(/\r?\n/).includes(mark))throw new Error("Fixture transaction failed: "+stderr.slice(-600));
  }
  return {c,write(q){c.stdin.write(q+"\n")},until,get stdout(){return stdout},get stderr(){return stderr},
    get closed(){return closed},get status(){return status},end(){if(!closed)c.stdin.end()}};
}
const idOf = (ref) => sql(`SELECT id FROM public.expense_records WHERE reference_number='SYN-RACE-${ref}';`);
const poOf = (ref) => sql(`SELECT id FROM public.purchase_orders WHERE po_number='SYN-RACE-${ref}';`);
function operationId(output, marker) {
  const lines=output.split(/\r?\n/);
  const ids=lines.slice(lines.lastIndexOf("READY")+1,lines.lastIndexOf(marker)).filter(x=>/^[0-9a-f-]{36}$/i.test(x));
  assert.equal(ids.length,1,"A successful operation must return exactly one identifier.");
  return ids[0];
}
async function simulate({label,iso,actor,read,first,second,expected,check}) {
  const tag="su-finance-race-"+label;
  const a=session(tag+"-a"), b=session(tag+"-b");
  try {
    // Both contexts establish their isolation snapshot before either writes.
    const begin=`BEGIN ISOLATION LEVEL ${iso}; SET LOCAL ROLE authenticated; SELECT set_config('request.jwt.claim.sub','${actor}',true); ${read};\n\\echo READY`;
    a.write(begin);b.write(begin);
    await Promise.all([a.until("READY"),b.until("READY")]);
    a.write(first+";\n\\echo FIRST");
    await a.until("FIRST");
    const firstId=operationId(a.stdout,"FIRST");
    b.write(second+";\n\\echo SECOND");
    let contended=false;
    for(let j=0;j<50;j++){
      if(sql(`SELECT count(*) FROM pg_stat_activity WHERE application_name='${tag}-b' AND wait_event_type='Lock';`)==="1"){contended=true;break;}
      await delay(50);
    }
    assert.ok(contended,"Both operations must overlap under the same parent transaction guard.");
    a.write("COMMIT;\n\\echo COMMITTED");await a.until("COMMITTED");
    if(expected==="retry"){
      await b.until("SECOND");
      const secondId=operationId(b.stdout,"SECOND");
      assert.equal(secondId,firstId,"Identical retry must return the original ID.");
      b.write("COMMIT;\n\\echo COMMITTED");await b.until("COMMITTED");
    }else{
      for(let j=0;j<150&&!b.closed;j++)await delay(50);
      assert.ok(b.closed&&b.status!==0,"The second operation must be rejected.");
      assert.match(b.stderr,new RegExp(expected),"Expected safe transaction rejection.");
    }
    check();
    console.log("FINANCIAL_OPERATION_PASS",label,iso,expected);
  } finally {a.end();b.end();if(!a.closed)a.c.kill("SIGTERM");if(!b.closed)b.c.kill("SIGTERM");}
}
for (const [ref,iso,expected] of [["payment-rc","READ COMMITTED","22023"],["payment-rr","REPEATABLE READ","40001"],["payment-retry","READ COMMITTED","retry"]]){
 const id=idOf(ref);
 const pay=reference=>`SELECT public.record_expense_payment('${id}',60,'IQD',CURRENT_DATE,'cash','${reference}',NULL)`;
 await simulate({label:ref,iso,actor:reviewer,read:`SELECT id FROM public.expense_records WHERE id='${id}'`,
   first:pay("SYN-A"),second:pay(expected==="retry"?"SYN-A":"SYN-B"),expected,
   check(){assert.equal(sql(`SELECT count(*)||'|'||sum(amount)::text FROM public.expense_payments WHERE expense_record_id='${id}'`),"1|60.00")}});
}
for(const [ref,iso,expected] of [["correction-rc","READ COMMITTED","23514"],["correction-rr","REPEATABLE READ","40001"]]){
 const id=idOf(ref), payment=sql(`SELECT id FROM public.expense_payments WHERE expense_record_id='${id}'`);
 const create=()=>`SELECT public.change_expense_correction('${id}','${payment}','request',jsonb_build_object('amount','60.00','mode','recovery','reason','Synthetic correction','reference','SYN-'||'${randomUUID()}','request_key','${randomUUID()}'))`;
 await simulate({label:ref,iso,actor:maker,read:`SELECT id FROM public.expense_records WHERE id='${id}'`,
   first:create(),second:create(),expected,
   check(){assert.equal(sql(`SELECT count(*)||'|'||sum(amount)::text FROM private.expense_payment_corrections WHERE payment_id='${payment}'`),"1|60.00")}});
}
for(const [ref,iso,expected] of [["receive-rc","READ COMMITTED","23514"],["receive-rr","REPEATABLE READ","40001"],["receive-retry","READ COMMITTED","retry"]]){
 const id=poOf(ref),line=sql(`SELECT id FROM private.purchase_order_lines WHERE order_id='${id}'`);
 const receipt=reference=>`SELECT public.purchase_order_operation('${id}','receive',jsonb_build_object('reference','${reference}','received_on',CURRENT_DATE,'lines',jsonb_build_array(jsonb_build_object('id','${line}','quantity','6'))))`;
 await simulate({label:ref,iso,actor:reviewer,read:`SELECT id FROM public.purchase_orders WHERE id='${id}'`,
   first:receipt("SYN-A"),second:receipt(expected==="retry"?"SYN-A":"SYN-B"),expected,
   check(){assert.equal(sql(`SELECT count(*)||'|'||sum(quantity)::text FROM private.purchase_receipt_lines WHERE order_line_id='${line}'`),"1|6.000000");assert.equal(sql(`SELECT status FROM public.purchase_orders WHERE id='${id}'`),"approved")}});
}
console.log("FINANCIAL_OPERATIONS_CONCURRENCY_PASS 8 independent overlapping transaction scenarios");
