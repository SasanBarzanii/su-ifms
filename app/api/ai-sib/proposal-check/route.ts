import { getUserAuthorization } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { authorizedAiModules, canPrepareJournalProposal } from "@/src/lib/ai-sib/catalog";
import { parseQuestion, readBoundedJson } from "@/src/lib/ai-sib/contract";
import { pilotAllowsUser,pilotProvider } from "@/src/lib/ai-sib/provider";
import { getContext,getJournalOptions,proposalFingerprint } from "@/src/lib/ai-sib/context";

const headers={"Cache-Control":"private, no-store"};
const deny=(status:number)=>Response.json({current:false},{status,headers});
export async function POST(request:Request){
  try{
    const provider=pilotProvider();if(!provider||request.headers.get("origin")!==new URL(request.url).origin)return deny(403);
    const actor=await getUserAuthorization();
    if(!actor||!pilotAllowsUser(actor.userId)||!canPrepareJournalProposal(actor.permissions))return deny(403);
    const raw=await readBoundedJson(request);
    if(!raw||typeof raw!=="object"||Array.isArray(raw))return deny(400);
    const body=raw as Record<string,unknown>;
    if(body.actorId!==actor.userId||typeof body.fingerprint!=="string"||!(/^[a-f0-9]{64}$/.test(body.fingerprint)))return deny(403);
    const reference=typeof body.reference==="string"&&body.reference.length<=100?body.reference:"";
    const q=parseQuestion({question:"Verify proposed journal context "+reference,modules:body.modules,effectiveDate:body.effectiveDate,language:"EN",allowJournalProposal:true,syntheticAcknowledgement:true,dataAcknowledgement:true},provider.dataMode??"synthetic");
    if(!q||!q.modules.includes("journals")||q.modules.some(id=>!authorizedAiModules(actor.permissions).some(m=>m.id===id)))return deny(400);
    const db=await createClient(),context=await getContext(db,q,actor.permissions,provider.dataMode??"synthetic");
    const options=await getJournalOptions(db,q,context,actor.permissions);
    const refreshed=await getUserAuthorization();
    if(!refreshed||refreshed.userId!==actor.userId||!canPrepareJournalProposal(refreshed.permissions)||actor.permissions.length!==refreshed.permissions.length||actor.permissions.some(p=>!refreshed.permissions.includes(p)))return deny(403);
    const current=proposalFingerprint(context,options);
    return Response.json({current:!!current&&current===body.fingerprint},{headers});
  }catch{return deny(503);}
}
