import { beforeEach, describe, expect, it, vi } from "vitest";

const { from, permission } = vi.hoisted(() => ({from: vi.fn(), permission: vi.fn()}));
vi.mock("@/src/lib/supabase-server", () => ({createClient: async () => ({from})}));
vi.mock("@/src/lib/authorization", () => ({requirePermission: permission}));
import { GET } from "./route";

beforeEach(() => { from.mockReset(); permission.mockReset(); permission.mockResolvedValue(true); });

describe("Complete journal options", () => {
  it("does not query without accounting.view", async () => {
    permission.mockResolvedValue(false);
    expect((await GET()).status).toBe(403);
    expect(from).not.toHaveBeenCalled();
  });

  it("returns every authorized account and open period past the server row cap", async () => {
    const accountIds = Array.from({length:1101}, (_,i) => ({id:`account-${i}`}));
    const periodIds = Array.from({length:1001}, (_,i) => ({id:`period-${i}`}));
    from.mockImplementation((table: string) => {
      const rows = table === "chart_of_accounts" ? accountIds : periodIds;
      const query = {select: vi.fn(), eq: vi.fn(), order:vi.fn(),range:vi.fn()};
      query.select.mockReturnValue(query);query.eq.mockReturnValue(query);query.order.mockReturnValue(query);
      query.range.mockImplementation(async (start:number,end:number) => ({data:rows.slice(start,end+1),count:rows.length,error:null}));
      return query;
    });
    const response = await GET();
    expect(response.status).toBe(200);
    const result = await response.json();
    expect(result.accounts).toEqual(accountIds);
    expect(result.periods).toEqual(periodIds);
    expect(from.mock.calls.filter(([table]) => table === "accounting_periods")).toHaveLength(6);
  });

  it("fails closed instead of handing the UI a partial options list", async () => {
    from.mockImplementation(() => {
      const query={select:vi.fn(),eq:vi.fn(),order:vi.fn(),range:vi.fn()};
      query.select.mockReturnValue(query);query.eq.mockReturnValue(query);query.order.mockReturnValue(query);
      query.range.mockResolvedValue({data:[],error:null,count:1001});
      return query;
    });
    expect((await GET()).status).toBe(500);
  });
});
