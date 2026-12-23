import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
import {hrHistoryPage,HR_HISTORY_PAGE_SIZE} from "@/src/lib/hr-history-page";
const sections=["balances","adjustments","accrualBatches","carryForwardBatches","expiryBatches","entries","lots"] as const;
export async function GET(request?:Request) {
  try {
    const access=await Promise.all(["view_leave_balances","manage_leave_accruals","approve_leave_accruals","manage_leave_carry_forward","approve_leave_carry_forward","manage_leave_expiry","approve_leave_expiry"].map(a=>requirePermission("hr",a)));
    if(!(await requirePermission("hr","view"))||!access.some(Boolean))return NextResponse.json({error:"You do not have permission to view leave balances or accrual batches."},{status:403});
    const params=request?new URL(request.url).searchParams:new URLSearchParams();
    const filter=hrHistoryPage(request);
    const section=params.get("section");
    if(!filter||(section!==null&&!sections.some(s=>s===section)))return NextResponse.json({error:"Invalid HR history filters."},{status:400});
    const s=await createClient();
    const chosen=sections.filter(k=>section===null||k===section);
    const pages=await Promise.all(chosen.map(async k=>{
      const {data,error}=await s.rpc("hr_leave_history_page",{p_section:k,p_offset:filter.offset,p_limit:HR_HISTORY_PAGE_SIZE,p_employee:filter.employee,p_pending:filter.pending});
      if(error)throw error;
      return [k,data] as const;
    }));
    // Names are fetched only for the returned employee IDs and never from a capped directory.
    const ids=[...new Set(pages.flatMap(([,data])=>(data.rows??[]).flatMap((row:{employee_id?:string})=>row.employee_id?[row.employee_id]:[])))];
    const {data:employees,error}=ids.length?await s.from("hr_employees").select("id,employee_number,full_name").in("id",ids):{data:[],error:null};
    if(error)throw error;
    const byId=new Map((employees??[]).map(e=>[e.id,e]));
    return NextResponse.json({success:true,...Object.fromEntries(pages.map(([k,data])=>[k,(data.rows??[]).map((row:{employee_id?:string})=>({...row,employee:row.employee_id?byId.get(row.employee_id)??null:undefined}))])),has_more:Object.fromEntries(pages.map(([k,data])=>[k,data.has_more===true])),page:filter.page},{headers:{"Cache-Control":"no-store"}});
  } catch { console.error("HR leave balance query failed.");return NextResponse.json({error:"Unable to retrieve leave balances."},{status:500}); }
}
