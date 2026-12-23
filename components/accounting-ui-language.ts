"use client";

import { useBrandLanguage } from "@/components/brand-experience";
import { accountingUiCopy } from "@/src/lib/accounting-ui-copy";
import { workspaceLanguage } from "@/src/lib/workspace-navigation";

export function accountingText(message: string, language: "EN" | "KU" | "AR") {
  const entry = Object.hasOwn(accountingUiCopy, message) ? accountingUiCopy[message] : undefined;
  if (language === "EN") return message;
  return entry?.[language === "KU" ? 0 : 1] ?? message;
}

export function useAccountingUi() {
  const language = useBrandLanguage();
  return { language, ...workspaceLanguage(language), t: (message: string) => accountingText(message, language) };
}

export function accountingAccountName<T extends { account_name: string; account_name_ku?: string | null; account_name_ar?: string | null }>(account: T, language: string) {
  const localized = language === "KU" ? account.account_name_ku : language === "AR" ? account.account_name_ar : undefined;
  return localized?.trim() || account.account_name;
}

const accountTypes: Record<string, string> = { asset: "Asset", liability: "Liability", equity: "Equity", revenue: "Revenue", expense: "Expense" };
const journalStatuses: Record<string, string> = { draft: "Draft", submitted: "Submitted", posted: "Posted", reversed: "Reversed", rejected: "Rejected" };
const normalBalances: Record<string, string> = { debit: "Debit", credit: "Credit" };
export function accountingType(type: string) { return Object.hasOwn(accountTypes, type) ? accountTypes[type] : "Unknown type"; }
export function accountingStatus(status: string) { return Object.hasOwn(journalStatuses, status) ? journalStatuses[status] : "Unknown status"; }
export function accountingBalance(balance: string | null | undefined) { return balance && Object.hasOwn(normalBalances, balance) ? normalBalances[balance] : "Unknown balance"; }
