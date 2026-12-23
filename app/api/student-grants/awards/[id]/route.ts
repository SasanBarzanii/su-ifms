import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
export async function PATCH(request: Request, context: {params: Promise<{id: string}>}) {
 try {
  if (!await requirePermission("student_grants","view") || !await requirePermission("student_finance","view") ||
      !await requirePermission("student_grants","approve_awards")) return NextResponse.json({error:"GRANT_AWARD_DECISION_FORBIDDEN"},{status:403});
  const {id}=await context.params;
  let body: Record<string,unknown>;
  try {body=await request.json();} catch {return NextResponse.json({error:"GRANT_AWARD_DECISION_INVALID"},{status:400});}
  if (!uuid.test(id) || !body || (body.decision!=="approved"&&body.decision!=="rejected") ||
      typeof body.evidence!=="string" || !body.evidence.trim() || body.evidence.trim().length>1000) {
   return NextResponse.json({error:"GRANT_AWARD_DECISION_INVALID"},{status:400});
  }
  const db=await createClient();
  const {data,error}=await db.rpc("decide_student_grant_award",{p_award_id:id,p_decision:body.decision,p_evidence:body.evidence.trim()});
  if(error){
   const status=error.code==="42501"?403:error.code==="P0002"?404:["23514","23505","40001","P0001"].includes(error.code)?409:500;
   return NextResponse.json({error:status===403?"GRANT_AWARD_DECISION_FORBIDDEN":"GRANT_AWARD_DECISION_UNAVAILABLE"},{status});
  }
  return NextResponse.json({success:true,id:data});
 } catch {return NextResponse.json({error:"GRANT_AWARD_DECISION_UNAVAILABLE"},{status:500});}
}
