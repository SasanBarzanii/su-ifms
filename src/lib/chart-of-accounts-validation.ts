export type LifecycleAccount = {
  id: string;
  account_type: string;
  normal_balance: string;
  parent_id: string | null;
  is_postable: boolean;
  is_active: boolean;
};

export function validateAccountChildTransitions(
  currentAccount: LifecycleAccount,
  nextAccount: LifecycleAccount,
  children: Array<Pick<LifecycleAccount, "id" | "account_type">>
): string | null {
  if (
    currentAccount.is_active &&
    !nextAccount.is_active &&
    children.length > 0
  ) {
    return "An account with child accounts cannot be deactivated.";
  }

  if (
    !currentAccount.is_postable &&
    nextAccount.is_postable &&
    children.length > 0
  ) {
    return "An account with child accounts cannot be made postable.";
  }

  if (
    currentAccount.account_type !== nextAccount.account_type &&
    children.some((child) => child.account_type !== nextAccount.account_type)
  ) {
    return "The account type cannot be changed while child accounts use a different type.";
  }

  return null;
}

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

  const canonicalAccountId = accountId?.toLowerCase() ?? null;
  const canonicalParentId = parentId.toLowerCase();
  const accountsById = new Map(
    accounts.map((account) => [
      account.id.toLowerCase(),
      {
        ...account,
        parent_id: account.parent_id?.toLowerCase() ?? null,
      },
    ])
  );

  if (canonicalAccountId && canonicalParentId === canonicalAccountId) {
    return "An account cannot be its own parent.";
  }

  const parent = accountsById.get(canonicalParentId);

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

    if (canonicalAccountId && currentId === canonicalAccountId) {
      return "The selected parent would create a circular account hierarchy.";
    }

    const current = accountsById.get(currentId);
    if (!current) break;
    currentId = current.parent_id;
  }

  return null;
}
