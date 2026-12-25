import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { UUID_REGEX } from "@/src/lib/journal-entry-validation";

export async function accountingRecordAudit(request: Request, id: string, kind: "journal" | "period") {
  const name = kind === "journal" ? "journal entry" : "accounting period";
  const history = kind === "journal" ? "journal audit history" : "accounting period audit history";
  try {
    if (!(await requirePermission("accounting", "view"))) return NextResponse.json({error: `You do not have permission to view ${kind === "journal" ? "journal entries" : "accounting periods"}.`}, {status:403});
    if (!UUID_REGEX.test(id)) return NextResponse.json({error:`Invalid ${name} ID.`},{status:400});
    if (!(await requirePermission("audit","view"))) return NextResponse.json({success:true,audit_history:null,audit_history_available:false});
    const params=new URL(request.url).searchParams, at=params.get("before_at"), key=params.get("before_id");
    if ((at===null)!==(key===null) || (at!==null && (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?(?:Z|[+-]\d{2}:\d{2})$/.test(at) || !Number.isFinite(Date.parse(at)) || !UUID_REGEX.test(key!)))) return NextResponse.json({error:"Invalid audit history page."},{status:400});
    const supabase=await createClient();
    const {data,error}=await supabase.rpc("accounting_record_audit_page",{p_kind:kind,p_record_id:id,p_before_at:at,p_before_id:key});
    if(error?.code==="P0002") return NextResponse.json({error:`${kind==="journal"?"Journal entry":"Accounting period"} not found.`},{status:404});
    if(error?.code==="42501") return NextResponse.json({error:"You do not have permission to view audit history."},{status:403});
    if(error || !data || !Array.isArray(data.records)) throw new Error();
    const audit_history=data.records.map((r:{action:string;table_name:string;record_id:string;description:string|null;created_at:string})=>({
      action:r.action, ...(kind==="journal"?{table_name:r.table_name,record_id:r.record_id}:{}),description:r.description,created_at:r.created_at
    }));
    return NextResponse.json({success:true,audit_history,audit_history_available:true,next_cursor:data.next_cursor??null},{headers:{"Cache-Control":"no-store"}});
  } catch {
    return NextResponse.json({error:`Unable to retrieve ${history}.`},{status:500});
  }
}
