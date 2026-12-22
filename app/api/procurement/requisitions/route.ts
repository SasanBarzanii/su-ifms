import { NextResponse } from "next/server";
import { getUserAuthorization } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";

function failure(code?:string,message?:string) {
  const status=code==="42501"?403:code==="P0002"?404:code==="23505"?409:code==="23514"||code?.startsWith("22")?422:500;
  return NextResponse.json({
    error:message?.startsWith("requisition_")?message:status===422?"requisition_invalid":"requisition_failure",
  },{status});
}

export async function GET(request:Request) {
  try {
    const user=await getUserAuthorization();
    if (!user?.permissions.some(permission=>["purchase_requisitions.view_own","purchase_requisitions.review"].includes(permission))) {
      return failure("42501","requisition_forbidden");
    }
    const params=new URL(request.url).searchParams, page=Number(params.get("page")??1);
    if(!Number.isInteger(page)||page<1||page>2001)return failure("22023");
    const supabase=await createClient();
    const [rows,options]=await Promise.all([
      supabase.rpc("read_purchase_requisitions",{p_offset:(page-1)*50}),
      user.permissions.includes("purchase_requisitions.create")?supabase.rpc("purchase_requisition_options"):
        Promise.resolve({data:null,error:null}),
    ]);
    const error=rows.error??options.error;
    return error?failure(error.code,error.message):NextResponse.json({rows:rows.data,options:options.data});
  }catch{return failure();}
}

export async function POST(request:Request) {
  try {
    const user=await getUserAuthorization();
    const body=await request.json().catch(()=>null);
    if(!body||!["create","approved","rejected","link"].includes(body.action))return failure("22023");
    const capability=body.action==="create"?"purchase_requisitions.create":"purchase_requisitions.review";
    if(!user?.permissions.includes(capability))return failure("42501","requisition_forbidden");
    const supabase=await createClient();
    const {data,error}=await supabase.rpc("purchase_requisition_action",{p_action:body.action,p_data:body});
    return error?failure(error.code,error.message):NextResponse.json({id:data});
  }catch{return failure();}
}
