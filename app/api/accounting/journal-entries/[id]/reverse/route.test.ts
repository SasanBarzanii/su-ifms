import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock, rpcMock } = vi.hoisted(() => ({ createClientMock: vi.fn(), requirePermissionMock: vi.fn(), rpcMock: vi.fn() }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { POST } from "./route";

const journalId = "00000000-0000-4000-8000-000000000001";
const periodId = "00000000-0000-4000-8000-000000000002";
const requestId = "00000000-0000-4000-8000-000000000003";
const context = { params: Promise.resolve({ id: journalId }) };
const body = { entry_date: "2026-12-12", accounting_period_id: periodId, reason: "correct source amount", request_id: requestId };
function req(value: unknown = body) { return new Request(`http://localhost/api/accounting/journal-entries/${journalId}/reverse`, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(value) }); }
beforeEach(() => { vi.clearAllMocks(); requirePermissionMock.mockResolvedValue(true); rpcMock.mockResolvedValue({ data: { journal_entry_id: journalId, replayed: false }, error: null }); createClientMock.mockResolvedValue({ rpc: rpcMock }); });

describe("full journal correction API", () => {
  it("checks permission and delegates validated inputs to the atomic RPC", async () => {
    const response = await POST(req(), context);
    expect(response.status).toBe(201);
    expect(requirePermissionMock).toHaveBeenCalledWith("accounting", "reverse");
    expect(rpcMock).toHaveBeenCalledWith("create_journal_reversal", { p_original_id: journalId, p_entry_date: body.entry_date, p_accounting_period_id: periodId, p_reason: body.reason, p_request_id: requestId });
  });
  it("rejects extra client-controlled fields", async () => { expect((await POST(req({ ...body, created_by: journalId }), context)).status).toBe(400); expect(createClientMock).not.toHaveBeenCalled(); });
  it("denies before database access without permission", async () => { requirePermissionMock.mockResolvedValue(false); expect((await POST(req(), context)).status).toBe(403); expect(createClientMock).not.toHaveBeenCalled(); });
  it("maps policy/state conflicts to sanitized conflict responses", async () => { rpcMock.mockResolvedValue({ data: null, error: { message: "This original journal already has a full reversal." } }); const response = await POST(req(), context); expect(response.status).toBe(409); expect((await response.text()).includes("already has a full reversal")).toBe(false); });
});
