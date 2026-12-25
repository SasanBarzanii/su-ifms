import {NextResponse} from "next/server";
import {requirePermission} from "@/src/lib/authorization";
import {GET as getApprovedOptions} from "../approved-options/route";

// Compatibility entry point for earlier clients. All department selection now uses
// the same bounded, searchable, effective-dated picker rather than a capped list.
export async function GET(request:Request){
 try{
  if(!(await requirePermission("attendance","manage_assignments"))||!(await requirePermission("hr","view")))return NextResponse.json({error:"Attendance assignment management and HR access are required."},{status:403});
  const url=new URL(request.url);url.searchParams.set("kind","department");
  const response=await getApprovedOptions(new Request(url));
  if(!response.ok)return response;
  const result=await response.json();
  return NextResponse.json({...result,success:true,departments:(result.rows??[]).map((row:{schedule_code?:string})=>({...row,unit_code:row.schedule_code}))},{headers:{"Cache-Control":"no-store"}});
 }catch{return NextResponse.json({error:"Unable to retrieve organisational units."},{status:500});}
}
