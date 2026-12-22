import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import { validateExpenseTransition } from "@/src/lib/expense-validation";

export async function POST(request:Request,{params}:{params:Promise<{id:string}>}){
 try{
  let body:unknown;try{body=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}
  const v=validateExpenseTransition(body);if(!v.data)return NextResponse.json({error:v.error??"Invalid action."},{status:400});
  const action=v.data.action,permission=action==="submit"?"submit":action==="approve"?"approve":action==="reject"?"reject":"cancel";
  if(!(await requirePermission("expenses",permission)))return NextResponse.json({error:"You do not have permission to perform this action."},{status:403});
  const {id}=await params,supabase=await createClient();
  const {data,error}=await supabase.rpc("transition_expense_record",{p_expense_record_id:id,p_action:action,p_reason:v.data.reason});
  if(error){if(error.message.startsWith("expense_")||error.message.startsWith("budget_"))return NextResponse.json({error:error.message},{status:error.code==="42501"?403:error.code==="P0002"?404:409});if(error.code==="42501")return NextResponse.json({error:"This action is not authorized. A different approver may be required."},{status:403});if(error.code==="P0002")return NextResponse.json({error:"Expense record not found."},{status:404});console.error("Expense transition failed.");return NextResponse.json({error:"Unable to complete this action. Check record status and requirements."},{status:409});}
  return NextResponse.json({success:true,action:data});
 }catch{return NextResponse.json({error:"Unable to process the expense action."},{status:500});}
}
