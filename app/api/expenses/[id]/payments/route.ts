import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import { validateExpensePayment } from "@/src/lib/expense-validation";

export async function POST(request:Request,{params}:{params:Promise<{id:string}>}){
 try{
  if(!(await requirePermission("expenses","pay")))return NextResponse.json({error:"You do not have permission to record payments."},{status:403});
  let body:unknown;try{body=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const v=validateExpensePayment(body);if(!v.data)return NextResponse.json({error:v.error??"Invalid payment."},{status:400});
  const {id}=await params,d=v.data,supabase=await createClient();
  const {data,error}=await supabase.rpc("record_expense_payment",{p_expense_record_id:id,p_amount:d.amount,p_currency_code:d.currency_code,p_payment_date:d.payment_date,p_payment_method:d.payment_method,p_payment_reference:d.payment_reference,p_notes:d.notes});
  if(error){if(error.code==="40001")return NextResponse.json({error:"expense_transaction_retry"},{status:409});if(error.message.startsWith("expense_")||error.message.startsWith("budget_"))return NextResponse.json({error:error.message},{status:error.code==="42501"?403:error.code==="P0002"?404:409});if(error.code==="42501")return NextResponse.json({error:"You are not authorized to record this payment."},{status:403});if(error.code==="P0002")return NextResponse.json({error:"Expense record not found."},{status:404});console.error("Expense payment RPC failed.");return NextResponse.json({error:"Unable to record payment. Check approval status, currency and outstanding balance."},{status:409});}
  return NextResponse.json({success:true,payment_id:data},{status:201});
 }catch{return NextResponse.json({error:"Unable to record the expense payment."},{status:500});}
}
