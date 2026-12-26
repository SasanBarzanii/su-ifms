import type { RegistryMeta } from "@/src/lib/operational-registry";

export type Asset = {
  id: string; asset_tag: string; asset_name: string; category: string;
  description: string | null; serial_number: string | null; acquisition_date: string;
  depreciation_start_date: string; acquisition_cost: string; residual_value: string;
  useful_life_months: number; currency_code: string; location: string | null;
  custodian_name: string | null; supporting_document_reference?:string|null; status: string; disposal_date: string | null;
  disposal_proceeds: string | null; disposal_reason: string | null;
  monthly_depreciation: string; accumulated_depreciation: string; net_book_value: string;
};

export type AssetRegisterQuery = { date: string; search: string; page: number };
export type AssetRegisterState = {
  query: AssetRegisterQuery;
  assets: Asset[];
  pagination?: RegistryMeta;
  loading: boolean;
  error: string;
};

export function initialAssetRegister(query: AssetRegisterQuery, loading: boolean): AssetRegisterState {
  return { query, assets: [], loading, error: "" };
}

// Owns selection and response freshness together, including the gap before an async fetch starts.
// Each request publishes its selection and clears previous results immediately, before awaiting the network.
export function createAssetRegisterLoader(initialQuery: AssetRegisterQuery, publish: (state: AssetRegisterState) => void) {
  let active: AbortController | undefined;
  let current = initialQuery;
  return {
    invalidate() { active?.abort(); active = undefined; },
    async load(query = current) {
      current = query;
      active?.abort();
      const controller = new AbortController();
      active = controller;
      const pending = initialAssetRegister(query, true);
      publish(pending);
      const fresh = () => active === controller && !controller.signal.aborted;
      try {
        const params = new URLSearchParams({ as_of_date: query.date, q: query.search, page: String(query.page) });
        const response = await fetch(`/api/assets?${params}`, { cache: "no-store", signal: controller.signal });
        const data = await response.json();
        if (!response.ok) throw new Error(data.error || "Unable to retrieve fixed assets.");
        if (data.as_of_date !== query.date || !Array.isArray(data.assets) || data.pagination?.page !== query.page || !Number.isSafeInteger(data.pagination.total)) {
          throw new Error("Unable to retrieve fixed assets.");
        }
        if (fresh()) publish({ query, assets: data.assets, pagination: data.pagination, loading: false, error: "" });
      } catch (cause) {
        if (fresh()) publish({ ...pending, loading: false, error: cause instanceof Error ? cause.message : "Unable to retrieve fixed assets." });
      }
    },
  };
}
