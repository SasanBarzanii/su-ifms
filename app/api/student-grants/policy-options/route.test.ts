import { beforeEach, describe, expect, it, vi } from "vitest";
const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));
import { GET } from "./route";

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Student Grants policy options API", () => {
  it("requires both Student Grants and Student Finance view permissions", async () => {
    requirePermissionMock.mockResolvedValueOnce(true).mockResolvedValueOnce(false);
    const response = await GET(new Request("http://localhost/api/student-grants/policy-options?date=2026-09-01"));
    expect(response.status).toBe(403);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("rejects invalid effective dates before database access", async () => {
    const response = await GET(new Request("http://localhost/api/student-grants/policy-options?date=2026-02-30"));
    expect(response.status).toBe(400);
    expect(createClientMock).not.toHaveBeenCalled();
  });

  it("loads the policy version for the requested effective date", async () => {
    const rpc = vi.fn().mockResolvedValue({ data: { grant_types: [{ value: "institution_defined" }] }, error: null });
    createClientMock.mockResolvedValue({ rpc });
    const response = await GET(new Request("http://localhost/api/student-grants/policy-options?date=2026-09-01"));
    expect(response.status).toBe(200);
    expect(rpc).toHaveBeenCalledWith("student_grant_policy_options", { p_on_date: "2026-09-01" });
    expect(await response.json()).toMatchObject({ policyOptions: { grant_types: [{ value: "institution_defined" }] } });
  });
});
