import { beforeEach, describe, expect, it, vi } from "vitest";

const { createClientMock, requirePermissionMock, updateMock, maybeSingleMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
  updateMock: vi.fn(),
  maybeSingleMock: vi.fn(),
}));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: createClientMock }));
vi.mock("@/src/lib/authorization", () => ({ requirePermission: requirePermissionMock }));

import { PUT } from "./route";

const employeeId = "11111111-1111-4111-8111-111111111111";
const validEmployee = {
  id: employeeId,
  full_name: "Updated Employee",
  full_name_ku: "",
  full_name_ar: "",
  work_email: "",
  work_phone: "",
  job_title: "",
  employment_type: "configured-type",
  employment_status: "configured-status",
  appointment_date: "2026-09-01",
};
const request = (body: unknown) => new Request("http://localhost/api/hr/employees", {
  method: "PUT",
  headers: { "Content-Type": "application/json" },
  body: JSON.stringify(body),
});

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
  maybeSingleMock.mockResolvedValue({ data: { id: employeeId }, error: null });
  const builder = {
    eq: vi.fn(), is: vi.fn(), select: vi.fn(), maybeSingle: maybeSingleMock,
  };
  builder.eq.mockReturnValue(builder);
  builder.is.mockReturnValue(builder);
  builder.select.mockReturnValue(builder);
  updateMock.mockReturnValue(builder);
  createClientMock.mockResolvedValue({
    auth: { getUser: vi.fn().mockResolvedValue({ data: { user: { id: "22222222-2222-4222-8222-222222222222" } } }) },
    from: vi.fn().mockReturnValue({ update: updateMock }),
  });
});

describe("HR employee update API", () => {
  it("requires hr.edit", async () => {
    requirePermissionMock.mockResolvedValue(false);
    const response = await PUT(request(validEmployee));
    expect(requirePermissionMock).toHaveBeenCalledWith("hr", "edit");
    expect(response.status).toBe(403);
    expect(updateMock).not.toHaveBeenCalled();
  });

  it("preserves restricted source reference and notes when the edit form omits them", async () => {
    const response = await PUT(request(validEmployee));
    expect(response.status).toBe(200);
    const payload = updateMock.mock.calls[0][0];
    expect(payload).not.toHaveProperty("source_reference");
    expect(payload).not.toHaveProperty("notes");
    expect(payload).toMatchObject({
      full_name: "Updated Employee",
      updated_by: "22222222-2222-4222-8222-222222222222",
    });
  });

  it("allows explicitly supplied restricted fields to be updated by the protected endpoint", async () => {
    const response = await PUT(request({
      ...validEmployee,
      source_reference: "HR-RECORD-REF",
      notes: "Authorized correction",
    }));
    expect(response.status).toBe(200);
    expect(updateMock.mock.calls[0][0]).toMatchObject({
      source_reference: "HR-RECORD-REF",
      notes: "Authorized correction",
    });
  });
});

it("does not allow HR edit alone to change restricted metadata", async () => {
  requirePermissionMock.mockImplementation((_module: string, action: string) => Promise.resolve(action === "edit"));
  const response = await PUT(request({ ...validEmployee, notes: "Restricted note" }));
  expect(requirePermissionMock).toHaveBeenCalledWith("hr", "manage_sensitive");
  expect(response.status).toBe(403);
  expect(updateMock).not.toHaveBeenCalled();
});
