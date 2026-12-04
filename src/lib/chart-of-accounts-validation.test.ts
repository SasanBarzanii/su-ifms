import { describe, expect, it } from "vitest";
import {
  validateAccountChildTransitions,
  validateAccountNormalBalance,
  validateAccountParent,
  type LifecycleAccount,
} from "./chart-of-accounts-validation";

const PARENT = "11111111-1111-4111-8111-111111111111";
const CHILD = "22222222-2222-4222-8222-222222222222";
const GRANDCHILD = "33333333-3333-4333-8333-333333333333";
const HEX_PARENT = "abcdefab-cdef-4abc-8def-abcdefabcdef";
const HEX_CHILD = "abcdefcd-abcd-4abc-8def-abcdefabcdef";
const HEX_GRANDCHILD = "abcdefde-abcd-4abc-8def-abcdefabcdef";

describe("validateAccountChildTransitions", () => {
  const activeParent = account({ id: PARENT });

  it("prevents deactivating an account with children", () => {
    expect(
      validateAccountChildTransitions(
        activeParent,
        { ...activeParent, is_active: false },
        [{ id: CHILD, account_type: "asset" }]
      )
    ).toBe(
      "An account with child accounts cannot be deactivated."
    );
  });

  it("prevents making a parent postable while it has children", () => {
    expect(
      validateAccountChildTransitions(
        activeParent,
        { ...activeParent, is_postable: true },
        [{ id: CHILD, account_type: "asset" }]
      )
    ).toBe("An account with child accounts cannot be made postable.");
  });

  it("prevents changing a parent type that would mismatch its children", () => {
    expect(
      validateAccountChildTransitions(
        activeParent,
        { ...activeParent, account_type: "liability" },
        [{ id: CHILD, account_type: "asset" }]
      )
    ).toBe(
      "The account type cannot be changed while child accounts use a different type."
    );
  });

  it("allows transitions that preserve existing child relationships", () => {
    expect(
      validateAccountChildTransitions(
        activeParent,
        { ...activeParent, is_active: false },
        []
      )
    ).toBeNull();
    expect(
      validateAccountChildTransitions(
        activeParent,
        { ...activeParent, account_type: "liability" },
        [{ id: CHILD, account_type: "liability" }]
      )
    ).toBeNull();
    expect(
      validateAccountChildTransitions(activeParent, activeParent, [
        { id: CHILD, account_type: "asset" },
      ])
    ).toBeNull();
  });
});

function account(overrides: Partial<LifecycleAccount>): LifecycleAccount {
  return {
    id: PARENT,
    account_type: "asset",
    normal_balance: "debit",
    parent_id: null,
    is_postable: false,
    is_active: true,
    ...overrides,
  };
}

describe("validateAccountNormalBalance", () => {
  it("accepts the verified debit and credit mappings", () => {
    expect(validateAccountNormalBalance("asset", "debit")).toBeNull();
    expect(validateAccountNormalBalance("expense", "debit")).toBeNull();
    expect(validateAccountNormalBalance("liability", "credit")).toBeNull();
    expect(validateAccountNormalBalance("equity", "credit")).toBeNull();
    expect(validateAccountNormalBalance("revenue", "credit")).toBeNull();
  });

  it("rejects a normal balance inconsistent with account type", () => {
    expect(
      validateAccountNormalBalance("asset", "credit")
    ).toBe("asset accounts must use a debit normal balance.");
  });
});

describe("validateAccountParent", () => {
  it("accepts an active non-postable parent of the same type", () => {
    expect(
      validateAccountParent(
        CHILD,
        "asset",
        PARENT,
        [account({ id: PARENT })]
      )
    ).toBeNull();
  });

  it("rejects self-parenting", () => {
    expect(
      validateAccountParent(
        CHILD,
        "asset",
        CHILD,
        [account({ id: CHILD })]
      )
    ).toBe("An account cannot be its own parent.");
  });

  it("finds uppercase parent UUIDs using lowercase database IDs", () => {
    expect(
      validateAccountParent(
        HEX_CHILD.toUpperCase(),
        "asset",
        HEX_PARENT.toUpperCase(),
        [account({ id: HEX_PARENT })]
      )
    ).toBeNull();
  });

  it("normalizes mixed-case database account IDs before Map lookup", () => {
    expect(
      validateAccountParent(
        HEX_CHILD,
        "asset",
        HEX_PARENT,
        [account({ id: HEX_PARENT.toUpperCase() })]
      )
    ).toBeNull();
  });

  it("uses canonical UUIDs for self-parent and hierarchy comparisons", () => {
    expect(
      validateAccountParent(
        HEX_CHILD.toUpperCase(),
        "asset",
        HEX_CHILD,
        [account({ id: HEX_CHILD })]
      )
    ).toBe("An account cannot be its own parent.");

    expect(
      validateAccountParent(
        HEX_CHILD.toUpperCase(),
        "asset",
        HEX_PARENT.toUpperCase(),
        [
          account({ id: HEX_PARENT, parent_id: HEX_GRANDCHILD.toUpperCase() }),
          account({ id: HEX_GRANDCHILD, parent_id: HEX_CHILD }),
        ]
      )
    ).toBe("The selected parent would create a circular account hierarchy.");
  });

  it("checks inactive status after resolving an uppercase parent UUID", () => {
    expect(
      validateAccountParent(
        HEX_CHILD,
        "asset",
        HEX_PARENT.toUpperCase(),
        [account({ id: HEX_PARENT, is_active: false })]
      )
    ).toBe("The selected parent account must be active.");
  });

  it("accepts a postable child under a valid non-postable parent", () => {
    expect(
      validateAccountParent(
        CHILD,
        "asset",
        PARENT,
        [account({ id: PARENT, is_postable: false })]
      )
    ).toBeNull();
  });

  it("rejects inactive, postable, missing, or mismatched parents", () => {
    expect(
      validateAccountParent(
        CHILD,
        "asset",
        PARENT,
        [account({ id: PARENT, is_active: false })]
      )
    ).toBe("The selected parent account must be active.");

    expect(
      validateAccountParent(
        CHILD,
        "asset",
        PARENT,
        [account({ id: PARENT, is_postable: true })]
      )
    ).toBe("The selected parent account must be non-postable.");

    expect(validateAccountParent(CHILD, "asset", PARENT, [])).toBe(
      "The selected parent account does not exist."
    );

    expect(
      validateAccountParent(
        CHILD,
        "asset",
        PARENT,
        [account({ id: PARENT, account_type: "liability" })]
      )
    ).toBe("The parent account must have the same account type.");
  });

  it("rejects circular account hierarchies", () => {
    expect(
      validateAccountParent(
        PARENT,
        "asset",
        GRANDCHILD,
        [
          account({ id: PARENT, parent_id: CHILD }),
          account({ id: CHILD, parent_id: GRANDCHILD }),
          account({ id: GRANDCHILD, parent_id: PARENT }),
        ]
      )
    ).toBe("The selected parent would create a circular account hierarchy.");
  });

  it("rejects an existing ancestor cycle even when editing another account", () => {
    expect(
      validateAccountParent(
        CHILD,
        "asset",
        PARENT,
        [
          account({ id: PARENT, parent_id: GRANDCHILD }),
          account({ id: GRANDCHILD, parent_id: PARENT }),
        ]
      )
    ).toBe("The selected parent would create a circular account hierarchy.");
  });
});
