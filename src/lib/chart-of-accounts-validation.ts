export type LifecycleAccount = {
  id: string;
  account_type: string;
  normal_balance: string;
  parent_id: string | null;
  is_postable: boolean;
  is_active: boolean;
};

export function validateAccountNormalBalance(
  accountType: string,
  normalBalance: string
): string | null {
  const expected =
    accountType === "asset" || accountType === "expense"
      ? "debit"
      : "credit";

  if (normalBalance !== expected) {
    return `${accountType} accounts must use a ${expected} normal balance.`;
  }

  return null;
}

export function validateAccountParent(
  accountId: string | null,
  accountType: string,
  parentId: string | null,
  accounts: LifecycleAccount[]
): string | null {
  if (!parentId) return null;

  if (accountId && parentId === accountId) {
    return "An account cannot be its own parent.";
  }

  const accountsById = new Map(
    accounts.map((account) => [account.id, account])
  );
  const parent = accountsById.get(parentId);

  if (!parent) {
    return "The selected parent account does not exist.";
  }

  if (!parent.is_active) {
    return "The selected parent account must be active.";
  }

  if (parent.is_postable) {
    return "The selected parent account must be non-postable.";
  }

  if (parent.account_type !== accountType) {
    return "The parent account must have the same account type.";
  }

  let currentId: string | null = parent.parent_id;
  const visited = new Set<string>();

  while (currentId) {
    if (visited.has(currentId)) {
      return "The selected parent would create a circular account hierarchy.";
    }

    visited.add(currentId);

    if (accountId && currentId === accountId) {
      return "The selected parent would create a circular account hierarchy.";
    }

    const current = accountsById.get(currentId);
    if (!current) break;
    currentId = current.parent_id;
  }

  return null;
}
