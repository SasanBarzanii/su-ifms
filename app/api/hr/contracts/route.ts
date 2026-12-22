import {NextResponse} from "next/server";
import {createClient} from "@/src/lib/supabase-server";
import {requirePermission} from "@/src/lib/authorization";
const dateOk=(v:unknown)=>typeof v==="string"&&/^\d{4}-\d{2}-\d{2}$/.test(v)&&!Number.isNaN(Date.parse(v+"T00:00:00Z"))&&new Date(v+"T00:00:00Z").toISOString().slice(0,10)===v;
const txt=(v:unknown,n:number,req=false)=>typeof v==="string"&&v.length<=n&&(!req||v.trim().length>0);
export async function GET() {
  try {
    if (!(await requirePermission("hr", "view"))) {
      return NextResponse.json({ error: "You do not have permission to view employment contracts." }, { status: 403 });
    }
    const supabase = await createClient();
    const { data, error } = await supabase.from("hr_employment_contracts")
      .select("id,employee_id,contract_type,contract_reference,start_date,end_date,contract_status,created_at")
      .order("start_date", { ascending: false }).limit(1000);
    if (error) throw error;
    let contracts = (data ?? []).map((row) => ({ ...row, notes: null as string | null }));
    if (contracts.length && await requirePermission("hr", "view_sensitive")) {
      const { data: metadata, error: metadataError } = await supabase.rpc("hr_contract_restricted_metadata", {
        p_ids: contracts.map((row) => row.id),
      });
      if (metadataError) throw metadataError;
      const byId = new Map<string, { id: string; supporting_document_reference: string | null; notes: string | null }>(
        (metadata ?? []).map((row: { id: string; supporting_document_reference: string | null; notes: string | null }) => [row.id, row]),
      );
      contracts = contracts.map((row) => ({ ...row, ...byId.get(row.id) }));
    }
    return NextResponse.json({ success: true, contracts }, { headers: { "Cache-Control": "no-store" } });
  } catch {
    console.error("HR contract register query failed.");
    return NextResponse.json({ error: "Unable to retrieve contracts." }, { status: 500 });
  }
}
export async function POST(request:Request){try{if(!(await requirePermission("hr","manage_employment")))return NextResponse.json({error:"You do not have permission to manage employment contracts."},{status:403});let b:Record<string,unknown>;try{b=await request.json();}catch{return NextResponse.json({error:"Invalid request body."},{status:400});}if(typeof b.employee_id!=="string"||!/^[0-9a-f-]{36}$/i.test(b.employee_id)||!txt(b.contract_type,100,true)||!txt(b.contract_reference,200,true)||!dateOk(b.start_date)||!(b.end_date===null||b.end_date===""||dateOk(b.end_date))||!txt(b.contract_status,100,true)||(b.supporting_document_reference!==undefined&&!txt(b.supporting_document_reference,500))||(b.notes!==undefined&&!txt(b.notes,4000)))return NextResponse.json({error:"Enter valid contract details."},{status:400});if(b.end_date&&String(b.end_date)<String(b.start_date))return NextResponse.json({error:"Contract end date cannot precede its start date."},{status:400});if((b.supporting_document_reference||b.notes)&&!(await requirePermission("hr","manage_sensitive")))return NextResponse.json({error:"You do not have permission to manage restricted HR metadata."},{status:403});const s=await createClient();const {data,error}=await s.from("hr_employment_contracts").insert({employee_id:b.employee_id,contract_type:String(b.contract_type).trim(),contract_reference:String(b.contract_reference).trim(),start_date:b.start_date,end_date:b.end_date||null,contract_status:String(b.contract_status).trim(),supporting_document_reference:b.supporting_document_reference?String(b.supporting_document_reference).trim():null,notes:b.notes?String(b.notes).trim():null}).select("id").single();if(error){if(error.code==="42501")return NextResponse.json({error:"Approved HR policy or permission requirements were not met."},{status:403});if(error.code==="P0001"||error.code==="23514")return NextResponse.json({error:"Contract details do not match approved HR policy."},{status:400});console.error("HR contract creation failed.");return NextResponse.json({error:"Unable to create contract."},{status:500});}return NextResponse.json({success:true,id:data.id},{status:201});}catch{return NextResponse.json({error:"Unable to create contract."},{status:500});}}
