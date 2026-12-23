import { registryPage, registrySearch, registryMeta } from "@/src/lib/operational-registry";
import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { getUserAuthorization, requirePermission } from "@/src/lib/authorization";
import { validateExpenseInsert } from "@/src/lib/expense-validation";

export async function GET(request?:Request) {
 try {
  const authorization=await getUserAuthorization();
  if(!authorization?.permissions.includes("expenses.view"))return NextResponse.json({error:"You do not have permission to view expenses."},{status:403});
  const paging=registryPage(request);if(!paging)return NextResponse.json({error:"Invalid page."},{status:400});
  const search=registrySearch(paging.params);
  const supabase=await createClient();
  let query=supabase.from("expense_records").select("id,reference_number,expense_type,category,description,expense_date,due_date,amount:amount::text,currency_code,net_amount:net_amount::text,tax_and_fees:tax_and_fees::text,supplier_id,purchase_order_id,supplier_invoice_number,claimant_user_id,supporting_reference,status,rejection_reason,created_by,created_at,submitted_by,submitted_at,approved_by,approved_at,suppliers(supplier_code,supplier_name),expense_payments(id,amount:amount::text,currency_code,payment_date,payment_method,payment_reference,recorded_at,recorded_by,expense_payment_decisions(decision,reference))",{count:"exact"}).order("created_at",{ascending:false}).order("id",{ascending:true});
  const status=paging.params.get("status");if(status&&!["all","draft","submitted","approved","rejected","cancelled"].includes(status))return NextResponse.json({error:"Invalid registry filters."},{status:400});if(status&&status!=="all")query=query.eq("status",status);if(search)query=query.or(`reference_number.ilike.%${search}%,description.ilike.%${search}%,supplier_invoice_number.ilike.%${search}%`);
  const {data,error,count}=await query.range(paging.offset,paging.end);
  if(error){console.error("Expense register query failed.");return NextResponse.json({error:"Unable to retrieve expense records."},{status:500});}
  const expenses=(data??[]).map(row=>{const payments=(row.expense_payments??[]).map(({recorded_by,expense_payment_decisions,...payment})=>{
   const decision=Array.isArray(expense_payment_decisions)?expense_payment_decisions[0]:expense_payment_decisions;
   return {...payment,settlement:decision??null,can_decide:!decision&&authorization.permissions.includes("expenses.confirm_payment")&&recorded_by!==authorization.userId};
  });return{...row,expense_payments:payments};});
  return NextResponse.json({success:true,expenses,pagination:registryMeta(paging.page,count,expenses.length)});
 }catch{return NextResponse.json({error:"Unable to load expense records."},{status:500});}
}
export async function POST(request:Request){
 try{
  if(!(await requirePermission("expenses","create")))return NextResponse.json({error:"You do not have permission to create expense records."},{status:403});
  let body:unknown;try{body=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const v=validateExpenseInsert(body);if(!v.data)return NextResponse.json({error:v.error??"Invalid expense record."},{status:400});
  const d=v.data,supabase=await createClient();
  const {data,error}=await supabase.rpc("create_configured_expense_record",{p_reference_number:d.reference_number,p_expense_type:d.expense_type,p_category:d.category,p_description:d.description,p_expense_date:d.expense_date,p_due_date:d.due_date,p_amount:d.amount,p_currency_code:d.currency_code,p_supplier_id:d.supplier_id,p_purchase_order_id:d.purchase_order_id,p_supplier_invoice_number:d.supplier_invoice_number,p_supporting_reference:d.supporting_reference,p_budget_allocation:d.budget_allocation_id??null});
  if(error?.message==="expense_order_financially_closed")return NextResponse.json({error:error.message},{status:409});
  if(error){if(error.code==="23505")return NextResponse.json({error:"That expense reference number already exists."},{status:409});if(error.code==="42501")return NextResponse.json({error:"You are not authorized to create this expense record."},{status:403});console.error("Expense creation RPC failed.");return NextResponse.json({error:"Unable to create the expense record. Check its details and supplier or purchase-order links."},{status:400});}
  return NextResponse.json({success:true,id:data,message:"Expense record saved as draft."},{status:201});
 }catch{return NextResponse.json({error:"Unable to create the expense record."},{status:500});}
}
