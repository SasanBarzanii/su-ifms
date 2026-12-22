export type ReportLocale = "en" | "ckb" | "ar";
export type ReportGroup =
  | "financial_statements"
  | "general_ledger"
  | "revenue"
  | "expenses"
  | "budget"
  | "payroll"
  | "assets"
  | "audit"
  | "management";

export type ReportFeasibility =
  | "IMPLEMENTABLE_WITH_REPORTING_FOUNDATIONS"
  | "PARTIALLY_IMPLEMENTABLE"
  | "BLOCKED_BY_MISSING_SOURCE_MODULE"
  | "BLOCKED_BY_UNDEFINED_ACCOUNTING_POLICY";

export type ReportAvailability = "available" | "partial" | "unavailable";
export type LocalizedText = Readonly<Record<ReportLocale, string>>;
export type ReportFilterKey =
  | "start_date"
  | "end_date"
  | "account_id"
  | "period_id"
  | "status"
  | "financial_year"
  | "supplier_id"
  | "action"
  | "module"
  | "user_id";

export type ReportDefinition = Readonly<{
  number: number;
  id: string;
  group: ReportGroup;
  title: LocalizedText;
  description: LocalizedText;
  feasibility: ReportFeasibility;
  availability: ReportAvailability;
  dependencies: readonly LocalizedText[];
  limitations: LocalizedText;
  requiredPermissions: readonly string[];
  requiredExportPermission: string;
  filters: readonly ReportFilterKey[];
  outputFormats: readonly ("pdf" | "xlsx")[];
  drillDown: boolean;
  querySupported: boolean;
}>;

export type ReportFilters = Partial<Record<ReportFilterKey, string>> & {
  page?: number;
  page_size?: number;
};

export type ReportRow = Readonly<Record<string, string | null>>;

export type ReportResult = Readonly<{
  reportId: string;
  rows: readonly ReportRow[];
  page: number;
  pageSize: number;
  hasMore: boolean;
  totals: Readonly<Record<string, string>>;
  generatedAt: string;
  provenance: Readonly<{
    source: string;
    includedStatuses: string;
    dateBasis: string;
    currency: null;
    completeHistory: false;
  }>;
}>;
