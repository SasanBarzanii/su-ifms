export const sourceKinds = [
  "tuition_receipt", "tuition_refund", "tuition_reversal", "grant_disbursement",
  "expense_recognition", "expense_payment", "asset_acquisition", "asset_depreciation", "asset_disposal",
  "tuition_assessment", "tuition_adjustment_increase", "tuition_adjustment_reduction", "tuition_adjustment_expiry",
] as const;

export type SourceKind = (typeof sourceKinds)[number];

export function isSourceKind(value: unknown): value is SourceKind {
  return typeof value === "string" && sourceKinds.some((kind) => kind === value);
}

export function canViewSourceKind(kind: SourceKind, permissions: string[]) {
  if (kind.startsWith("tuition_")) {
    return permissions.includes("tuition.view") && permissions.includes("student_finance.view")
      && (kind === "tuition_receipt" || kind === "tuition_assessment" || permissions.includes(
        kind === "tuition_refund" || kind === "tuition_reversal" ? "tuition.approve_payment_corrections" : "tuition.approve_adjustments",
      ));
  }
  if (kind === "grant_disbursement") {
    return permissions.includes("student_grants.view") && permissions.includes("student_finance.view");
  }
  return permissions.includes(kind.startsWith("expense_") ? "expenses.view" : "assets.view");
}

export type SourceJournalRow = {
  event_id: string;
  event_date: string;
  reference: string;
  source_amount: string;
  source_currency: string;
  journal_amount: string | null;
  journal_currency: string | null;
  journal_id: string | null;
  journal_number: string | null;
  journal_date: string | null;
  reversal_id: string | null;
  reversal_status: "draft" | "submitted" | "posted" | null;
  mapping_version: number | null;
  status: "unlinked" | "draft" | "submitted" | "posted" | "reversed" | "mismatch" | "evidence_review";
};
