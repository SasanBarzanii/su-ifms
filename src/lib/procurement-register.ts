export type SupplierRegisterRow = {
  id: string;
  supplier_code: string;
  supplier_name: string;
  is_active: boolean;
};

export type PurchaseOrderRegisterRow = {
  id: string;
  po_number: string;
  supplier_id: string;
  suppliers?: {supplier_code:string;supplier_name:string}|{supplier_code:string;supplier_name:string}[]|null;
  order_date: string;
  currency_code: string;
  procurement_method: string | null;
  purchasing_category: string | null;
  status: string;
  description: string | null;
};

export type ExchangeRateRegisterRow = {
  id: string;
  currency_code: string;
  rate_to_iqd: string | null;
  target_currency_code?: string;
  conversion_rate?: string | null;
  rate_type: string;
  source: string;
  effective_date: string;
  created_by: string;
  created_at: string;
};

export function filterSupplierRegisterRows(
  rows: SupplierRegisterRow[],
  search: string,
  state: "all" | "active" | "inactive"
) {
  const query = search.trim().toLowerCase();
  return rows.filter((row) => {
    const matchesSearch = !query || `${row.supplier_code} ${row.supplier_name}`.toLowerCase().includes(query);
    const matchesState = state === "all" || (state === "active") === row.is_active;
    return matchesSearch && matchesState;
  });
}

export function filterPurchaseOrderRegisterRows(
  rows: PurchaseOrderRegisterRow[],
  supplierLabels: Map<string, string>,
  filters: { search: string; status: string; dateFrom: string; dateTo: string }
) {
  const query = filters.search.trim().toLowerCase();
  return rows.filter((row) => {
    const haystack = `${row.po_number} ${row.description ?? ""} ${supplierLabels.get(row.supplier_id) ?? ""} ${row.currency_code}`.toLowerCase();
    return (!query || haystack.includes(query))
      && (filters.status === "all" || row.status === filters.status)
      && (!filters.dateFrom || row.order_date >= filters.dateFrom)
      && (!filters.dateTo || row.order_date <= filters.dateTo);
  });
}

export function filterExchangeRateRegisterRows(
  rows: ExchangeRateRegisterRow[],
  filters: { search: string; currency: string; effectiveFrom: string; effectiveTo: string }
) {
  const query = filters.search.trim().toLowerCase();
  return rows.filter((row) => {
    const haystack = `${row.currency_code} ${row.target_currency_code ?? ""} ${row.conversion_rate ?? row.rate_to_iqd ?? ""} ${row.rate_type} ${row.source} ${row.created_by}`.toLowerCase();
    return (!query || haystack.includes(query))
      && (filters.currency === "all" || row.currency_code === filters.currency || row.target_currency_code === filters.currency)
      && (!filters.effectiveFrom || row.effective_date >= filters.effectiveFrom)
      && (!filters.effectiveTo || row.effective_date <= filters.effectiveTo);
  });
}
