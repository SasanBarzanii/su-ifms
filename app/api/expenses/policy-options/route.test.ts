import { beforeEach, describe, expect, it, vi } from "vitest";
import { GET } from "./route";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";

vi.mock("@/src/lib/authorization", () => ({ requirePermission: vi.fn() }));
vi.mock("@/src/lib/supabase-server", () => ({ createClient: vi.fn() }));

const fetchRpc = vi.fn();
const request = () => new Request("http://localhost/api/expenses/policy-options?date=2026-12-23");

beforeEach(() => {
  vi.clearAllMocks();
  vi.mocked(requirePermission).mockResolvedValue(true);
  vi.mocked(createClient).mockResolvedValue({ rpc: fetchRpc } as unknown as Awaited<ReturnType<typeof createClient>>);
});

describe("Expense policy lookup contract", () => {
  it("sends empty option arrays when no approved policy is effective", async () => {
    fetchRpc.mockResolvedValue({ data: {}, error: null });
    const response = await GET(request());
    expect(response.status).toBe(200);
    expect(response.headers.get("Cache-Control")).toBe("no-store");
    expect(await response.json()).toEqual({ success: true, policyOptions: {
      categories: [], currencies: [], payment_methods: [],
    } });
  });

  it("preserves approved option values, translations and evidence controls", async () => {
    const approval = {
      categories: [{ value: "travel", label_ku: "گەشت", label_ar: "سفر" }],
      currencies: [{ value: "IQD" }], payment_methods: [{ value: "cash" }],
      require_supporting_document: true,
    };
    fetchRpc.mockResolvedValue({ data: approval, error: null });
    const response = await GET(request());
    expect(await response.json()).toEqual({ success: true, policyOptions: approval });
  });

  it("fails closed for malformed effective policy and does not expose the stored content", async () => {
    fetchRpc.mockResolvedValue({ data: { categories: { travel: "secret" } }, error: null });
    const response = await GET(request());
    expect(response.status).toBe(500);
    expect(await response.json()).toEqual({ error: "Unable to retrieve Expenses policy options." });
  });

  it("denies callers lacking Expense view permission without querying the data", async () => {
    vi.mocked(requirePermission).mockResolvedValue(false);
    const response = await GET(request());
    expect(response.status).toBe(403);
    expect(fetchRpc).not.toHaveBeenCalled();
  });
});
