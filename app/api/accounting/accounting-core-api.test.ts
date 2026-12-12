import { beforeEach, describe, expect, it, vi } from "vitest";
import { NextRequest } from "next/server";

const { createClientMock, requirePermissionMock } = vi.hoisted(() => ({
  createClientMock: vi.fn(),
  requirePermissionMock: vi.fn(),
}));

vi.mock("@/src/lib/supabase-server", () => ({
  createClient: createClientMock,
}));

vi.mock("@/src/lib/authorization", () => ({
  requirePermission: requirePermissionMock,
}));

import { PATCH as patchAccount } from "@/app/api/chart-of-accounts/route";
import { POST as createJournalEntry } from "@/app/api/accounting/journal-entries/route";

const ACCOUNT_A = "11111111-1111-4111-8111-111111111111";
const ACCOUNT_B = "22222222-2222-4222-8222-222222222222";

beforeEach(() => {
  vi.clearAllMocks();
  requirePermissionMock.mockResolvedValue(true);
});

describe("Chart of Accounts parent lifecycle API", () => {
  async function patchAccountWithChildren(
    changes: Record<string, unknown>,
    children: Array<{ id: string; account_type: string }>
  ) {
    const existingQuery = {
      select: vi.fn(),
      eq: vi.fn(),
      maybeSingle: vi.fn(),
    };
    existingQuery.select.mockReturnValue(existingQuery);
    existingQuery.eq.mockReturnValue(existingQuery);
    existingQuery.maybeSingle.mockResolvedValue({
      data: {
        id: ACCOUNT_A,
        account_type: "asset",
        normal_balance: "debit",
        parent_id: null,
        is_postable: false,
        is_active: true,
      },
      error: null,
    });

    const accountsQuery = {
      select: vi.fn().mockResolvedValue({
        data: [
          {
            id: ACCOUNT_A,
            account_type: "asset",
            normal_balance: "debit",
            parent_id: null,
            is_postable: false,
            is_active: true,
          },
        ],
        error: null,
      }),
    };
    const childrenQuery = {
      select: vi.fn(),
      eq: vi.fn(),
    };
    childrenQuery.select.mockReturnValue(childrenQuery);
    childrenQuery.eq.mockResolvedValue({ data: children, error: null });
    const update = vi.fn();

    const supabase = {
      from: vi
        .fn()
        .mockReturnValueOnce(existingQuery)
        .mockReturnValueOnce(accountsQuery)
        .mockReturnValueOnce(childrenQuery),
      update,
    };

    createClientMock.mockResolvedValue(supabase);

    const request = new NextRequest("http://localhost/api/chart-of-accounts", {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ id: ACCOUNT_A, ...changes }),
    });

    const response = await patchAccount(request);

    return { response, update };
  }

  it.each([
    {
      label: "deactivation",
      changes: { is_active: false },
      expected: "An account with child accounts cannot be deactivated.",
    },
    {
      label: "making the parent postable",
      changes: { is_postable: true },
      expected: "An account with child accounts cannot be made postable.",
    },
    {
      label: "changing the parent account type",
      changes: { account_type: "liability", normal_balance: "credit" },
      expected:
        "The account type cannot be changed while child accounts use a different type.",
    },
  ])("rejects $label when children would become invalid", async ({
    changes,
    expected,
  }) => {
    const { response, update } = await patchAccountWithChildren(changes, [
      { id: ACCOUNT_B, account_type: "asset" },
    ]);

    expect(response.status).toBe(409);
    await expect(response.json()).resolves.toEqual({
      error: expected,
    });
    expect(update).not.toHaveBeenCalled();
  });
});

describe("journal-entry creation API errors", () => {
  it("passes cent-preserving maximum amounts to the existing RPC payload", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: { journal_entry_id: "11111111-1111-4111-8111-111111111111", replayed: false },
      error: null,
    });
    const accountQuery = {
      select: vi.fn(),
      in: vi.fn(),
    };
    accountQuery.select.mockReturnValue(accountQuery);
    accountQuery.in.mockResolvedValue({
      data: [
        { id: ACCOUNT_A, is_active: true, is_postable: true },
        { id: ACCOUNT_B, is_active: true, is_postable: true },
      ],
      error: null,
    });

    createClientMock.mockResolvedValue({
      from: vi.fn().mockReturnValue(accountQuery),
      rpc,
    });

    const request = new Request(
      "http://localhost/api/accounting/journal-entries",
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Idempotency-Key": "aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa",
        },
        body: JSON.stringify({
          entry_date: "2026-03-15",
          description: "Maximum amount entry",
          accounting_period_id: null,
          reference_number: null,
          lines: [
            {
              account_id: ACCOUNT_A,
              debit: 70368744177663.99,
              credit: 0,
            },
            {
              account_id: ACCOUNT_B,
              debit: 0,
              credit: 70368744177663.99,
            },
          ],
        }),
      }
    );

    const response = await createJournalEntry(request);

    expect(response.status).toBe(201);
    const rpcLines = rpc.mock.calls[0][1].p_lines;
    const serializedRpcLines = JSON.stringify(rpcLines);
    expect(serializedRpcLines).toContain('"debit":70368744177663.99');
    expect(serializedRpcLines).toContain('"credit":70368744177663.99');
  });

  it("does not return raw RPC error details to the client", async () => {
    const rpc = vi.fn().mockResolvedValue({
      data: null,
      error: { message: "private database constraint and SQL detail" },
    });
    const accountQuery = {
      select: vi.fn(),
      in: vi.fn(),
    };
    accountQuery.select.mockReturnValue(accountQuery);
    accountQuery.in.mockResolvedValue({
      data: [
        { id: ACCOUNT_A, is_active: true, is_postable: true },
        { id: ACCOUNT_B, is_active: true, is_postable: true },
      ],
      error: null,
    });

    createClientMock.mockResolvedValue({
      from: vi.fn().mockReturnValue(accountQuery),
      rpc,
    });

    const request = new Request(
      "http://localhost/api/accounting/journal-entries",
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Idempotency-Key": "bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb",
        },
        body: JSON.stringify({
          entry_date: "2026-03-15",
          description: "Test entry",
          accounting_period_id: null,
          reference_number: null,
          lines: [
            { account_id: ACCOUNT_A, debit: 10, credit: 0 },
            { account_id: ACCOUNT_B, debit: 0, credit: 10 },
          ],
        }),
      }
    );

    const response = await createJournalEntry(request);
    const payload = await response.json();

    expect(response.status).toBe(400);
    expect(payload.error).toBe(
      "Unable to create journal entry. Check the entry details and accounting period."
    );
    expect(payload.error).not.toContain("private database");
  });
});
