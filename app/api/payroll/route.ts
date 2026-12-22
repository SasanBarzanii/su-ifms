import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { parsePayrollCommand, payrollFailure, payrollPrivateHeaders, payrollQuery } from "@/src/lib/payroll-ui-contract";

export async function GET(request: Request) {
  try {
    const query = payrollQuery(request.url);
    if (!query) return payrollFailure("22023");
    if (!(await requirePermission("payroll", "view"))) return payrollFailure("42501");
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("payroll_workspace", { p_org_unit_id: query.orgUnit, p_period_id: query.period });
    return error ? payrollFailure(error.code, error.message) : Response.json(data, { headers: payrollPrivateHeaders });
  } catch {
    return payrollFailure();
  }
}

const maxPayloadBytes = 256 * 1024;

async function readBody(request: Request) {
  if (!request.body || !request.headers.get("content-type")?.toLowerCase().startsWith("application/json")) return null;
  if (Number(request.headers.get("content-length")) > maxPayloadBytes) return null;
  const reader = request.body.getReader();
  const decoder = new TextDecoder("utf-8", { fatal: true });
  let size = 0;
  let body = "";
  try {
    for (;;) {
      const result = await reader.read();
      if (result.done) break;
      size += result.value.byteLength;
      if (size > maxPayloadBytes) { await reader.cancel(); return null; }
      body += decoder.decode(result.value, { stream: true });
    }
    return JSON.parse(body + decoder.decode()) as unknown;
  } catch {
    return null;
  } finally {
    reader.releaseLock();
  }
}

export async function POST(request: Request) {
  try {
    const command = parsePayrollCommand(await readBody(request));
    if (!command) return payrollFailure("22023");
    if (!(await requirePermission("payroll", command.permission))) return payrollFailure("42501");
    const supabase = await createClient();
    const { data, error } = await supabase.rpc("payroll_workflow", {
      p_org_unit_id: command.orgUnit, p_action: command.action, p_payload: command.payload,
    });
    return error ? payrollFailure(error.code, error.message) : Response.json(data, { headers: payrollPrivateHeaders });
  } catch {
    return payrollFailure();
  }
}
