import { accountingRecordAudit } from "@/src/lib/accounting-record-audit";
export async function GET(request: Request, context: {params: Promise<{id:string}>}) {
  return accountingRecordAudit(request, (await context.params).id, "journal");
}
