import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";

const validDate=(value:string|null)=>Boolean(value&&/^\d{4}-\d{2}-\d{2}$/.test(value)&&!Number.isNaN(Date.parse(value+"T00:00:00Z"))&&new Date(value+"T00:00:00Z").toISOString().slice(0,10)===value);

export async function GET(request:Request){
 try{
  if(!(await requirePermission("assets","view")) && !(await requirePermission("assets","create")) && !(await requirePermission("assets","edit")) )return NextResponse.json({error:"You do not have permission to view fixed asset policy options."},{status:403});
  const date=new URL(request.url).searchParams.get("date");
  if(!validDate(date))return NextResponse.json({error:"Enter a valid acquisition date."},{status:400});
  const supabase=await createClient();
  const {data,error}=await supabase.rpc("asset_policy_options",{p_on_date:date});
  if(error){console.error("Fixed asset policy options query failed.");return NextResponse.json({error:"Unable to retrieve fixed asset policy options."},{status:500});}
  return NextResponse.json({success:true,policyOptions:data??{}},{headers:{"Cache-Control":"no-store"}});
 }catch{return NextResponse.json({error:"Unable to retrieve fixed asset policy options."},{status:500});}
}
