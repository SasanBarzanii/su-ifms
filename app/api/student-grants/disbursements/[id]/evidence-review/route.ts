import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";

const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
export async function PATCH(request:Request, context:{params:Promise<{id:string}>}) {
 try {
  if (!await requirePermission("student_grants","view") || !await requirePermission("student_finance","view") ||
      !await requirePermission("student_grants","approve_payment_evidence"))
   return NextResponse.json({error:"GRANT_PAYMENT_EVIDENCE_REVIEW_FORBIDDEN"},{status:403});
  const {id}=await context.params;
  const b=await request.json().catch(()=>null) as {evidence?:unknown}|null;
  if(!uuid.test(id)||typeof b?.evidence!=="string"||!b.evidence.trim()||b.evidence.trim().length>1000)
   return NextResponse.json({error:"GRANT_PAYMENT_EVIDENCE_REVIEW_INVALID"},{status:400});
  const db=await createClient();
  const {data,error}=await db.rpc("approve_student_grant_payment_evidence",{p_payment_id:id,p_evidence:b.evidence.trim()});
  if(error){
   if(error.code==="42501")return NextResponse.json({error:"GRANT_PAYMENT_EVIDENCE_REVIEW_FORBIDDEN"},{status:403});
   if(error.message==="GRANT_PAYMENT_FUTURE_DATE")return NextResponse.json({error:error.message},{status:409});
   if(error.code==="P0002")return NextResponse.json({error:"GRANT_PAYMENT_EVIDENCE_REVIEW_UNAVAILABLE"},{status:404});
   if(error.code==="23514"||error.code==="23505"||error.code==="40001")
    return NextResponse.json({error:"GRANT_PAYMENT_EVIDENCE_REVIEW_UNAVAILABLE"},{status:409});
   return NextResponse.json({error:"GRANT_PAYMENT_EVIDENCE_REVIEW_UNAVAILABLE"},{status:500});
  }
  return NextResponse.json({success:true,id:data});
 } catch {return NextResponse.json({error:"GRANT_PAYMENT_EVIDENCE_REVIEW_UNAVAILABLE"},{status:500});}
}
