import type { AiModuleId } from "./catalog";
import type { JournalProposal } from "./contract";

export type PendingAiProposal={proposal:JournalProposal;actorId:string;modules:AiModuleId[];fingerprint:string;effectiveDate:string};
let pending:PendingAiProposal|null=null;
/** In-memory handoff only. Never persists chat, data or a proposal to local storage. */
export function setPendingAiProposal(proposal:PendingAiProposal){pending=proposal;}
export function clearPendingAiProposal(){pending=null;}
export function takePendingAiProposal(){const value=pending;pending=null;return value;}
export async function checkPendingAiProposal(p:PendingAiProposal):Promise<boolean>{
  try {
    const status=await fetch("/api/ai-sib/proposal-check",{method:"POST",cache:"no-store",headers:{"Content-Type":"application/json"},
      body:JSON.stringify({actorId:p.actorId,modules:p.modules,fingerprint:p.fingerprint,effectiveDate:p.effectiveDate,reference:p.proposal.reference_number})});
    const data=await status.json();return status.ok&&data.current===true;
  }catch{return false;}
}
