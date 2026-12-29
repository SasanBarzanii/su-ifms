"use client";

import { useAccountingUi } from "@/components/accounting-ui-language";
import OperationalRegistryPager from "@/components/operational-registry-pager";
import type {RegistryMeta} from "@/src/lib/operational-registry";
import { useCallback,useEffect,useRef, useState, type FormEvent } from "react";
import { filterExchangeRateRegisterRows } from "@/src/lib/procurement-register";

type Currency = { currency_code: string; currency_name: string };
type ExchangeRate = import("@/src/lib/procurement-register").ExchangeRateRegisterRow;

type ExchangeRatesRegisterProps = {
  currencies: Currency[];
  rates: ExchangeRate[];
  loading: boolean;
  error: string;
  readError?: string;
  onRetry?: () => void;
  canManage: boolean;
  onCreate: (event: FormEvent<HTMLFormElement>) => void | Promise<boolean>;
  creating?:boolean; createNotice?:string; writeUncertain?:boolean; onRefreshAfterWrite?:()=>void;
  pagination?:RegistryMeta; onPage?:(page:number)=>void; onFilter?:(q:string,currency:string,from:string,to:string)=>void;
};

export function ExchangeRatesRegister({
  currencies,
  rates,
  loading,
  error,
  readError = "",
  onRetry,
  canManage,
  onCreate,pagination,onPage,onFilter,creating=false,createNotice="",writeUncertain=false,onRefreshAfterWrite,
}: ExchangeRatesRegisterProps) {
  const { t,language } = useAccountingUi();
  const [search, setSearch] = useState("");
  const [currencyFilter, setCurrencyFilter] = useState("all");
  const [effectiveFrom, setEffectiveFrom] = useState("");
  const [effectiveTo, setEffectiveTo] = useState("");
  const [fromCurrency,setFromCurrency]=useState("");
  const [targetCurrency,setTargetCurrency]=useState("");
  // Invalidate the parent's read immediately, not after the search debounce.
  const visibleRates = loading || readError ? [] : onFilter ? rates : filterExchangeRateRegisterRows(rates, {
    search, currency: currencyFilter, effectiveFrom, effectiveTo,
  });
  const retryLabel = { EN: "Retry", KU: "هەوڵدانەوە", AR: "إعادة المحاولة" }[language];

  return (
    <section className="mt-4 space-y-4">
      <h3 className="font-semibold text-[#10294b]">{t("Recorded exchange rates")}</h3>
      <p className="text-sm text-slate-600">
        {t("Source records only. This register does not select a rate for transactions.")}
      </p>
      {error && (
        <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800">
          {t(error)}
        </p>
      )}
      {createNotice&&<p role="status" className="rounded-lg bg-emerald-50 p-3 text-sm text-emerald-800">{t(createNotice)}</p>}
      {writeUncertain&&<button type="button" className="rounded border px-3 py-2 text-sm" onClick={onRefreshAfterWrite} disabled={loading||creating}>{t("Refresh exchange-rate register")}</button>}
      {canManage && (
        <form onSubmit={event=>{event.preventDefault();if(creating||writeUncertain)return;void Promise.resolve(onCreate(event)).then(saved=>{if(saved===true){setFromCurrency("");setTargetCurrency("");}});}} className="grid gap-3 rounded-lg border border-slate-200 bg-white p-4 md:grid-cols-2 xl:grid-cols-5">
          <label className="text-sm">{t("From currency")}
            <select name="currency_code" disabled={creating||writeUncertain} required value={fromCurrency} onChange={e=>{setFromCurrency(e.target.value);if(e.target.value===targetCurrency)setTargetCurrency("");}} className="mt-1 w-full rounded-md border p-2">
              <option value="">{t("Choose a currency")}</option>
              {currencies.map((currency) => (
                <option key={currency.currency_code} value={currency.currency_code}>
                  {currency.currency_code} · {currency.currency_name}
                </option>
              ))}
            </select>
          </label>
          <label className="text-sm">{t("To currency")}
            <select name="target_currency_code" disabled={creating||writeUncertain} required value={targetCurrency} onChange={e=>setTargetCurrency(e.target.value)} className="mt-1 w-full rounded-md border p-2">
              <option value="">{t("Choose a currency")}</option>
              {currencies.filter(currency=>currency.currency_code!==fromCurrency).map(currency=>
                <option key={currency.currency_code} value={currency.currency_code}>{currency.currency_code} · {currency.currency_name}</option>)}
            </select>
          </label>
          <label className="text-sm">{t("Conversion rate")}
            <input name="conversion_rate" disabled={creating||writeUncertain} required inputMode="decimal" pattern="(?:0|[1-9][0-9]{0,11})(?:\.[0-9]{1,12})?" className="mt-1 w-full rounded-md border p-2" />
          </label>
          <label className="text-sm">{t("Rate type")}
            <input name="rate_type" disabled={creating||writeUncertain} required className="mt-1 w-full rounded-md border p-2" />
          </label>
          <label className="text-sm">{t("Source")}
            <input name="source" disabled={creating||writeUncertain} required className="mt-1 w-full rounded-md border p-2" />
          </label>
          <label className="text-sm">{t("Effective date")}
            <input name="effective_date" disabled={creating||writeUncertain} type="date" required className="mt-1 w-full rounded-md border p-2" />
          </label>
          <button disabled={creating||writeUncertain||currencies.length<2||!fromCurrency||!targetCurrency} className="rounded-md bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50 xl:col-span-5">
            {t("Record exchange-rate source")}
          </button>
        </form>
      )}
      <div className="grid gap-2 sm:grid-cols-2 xl:grid-cols-4">
        <label className="text-xs text-slate-600">{t("Search exchange-rate records")}
          <input aria-label={t("Search exchange-rate records")} value={search} onChange={(event) => { const value = event.target.value; setSearch(value); onFilter?.(value, currencyFilter, effectiveFrom, effectiveTo); }} className="mt-1 w-full rounded-md border p-2 text-sm" />
        </label>
        <label className="text-xs text-slate-600">{t("Currency")}
          <select aria-label={t("Filter exchange-rate records by currency")} value={currencyFilter} onChange={(event) => { const value = event.target.value; setCurrencyFilter(value); onFilter?.(search, value, effectiveFrom, effectiveTo); }} className="mt-1 w-full rounded-md border p-2 text-sm">
            <option value="all">{t("All recorded currencies")}</option>{currencies.map((currency) => <option key={currency.currency_code} value={currency.currency_code}>{currency.currency_code}</option>)}
          </select>
        </label>
        <label className="text-xs text-slate-600">{t("Effective date from")}<input aria-label={t("Effective date from")} type="date" value={effectiveFrom} onChange={(event) => { const value = event.target.value; setEffectiveFrom(value); onFilter?.(search, currencyFilter, value, effectiveTo); }} className="mt-1 w-full rounded-md border p-2 text-sm" /></label>
        <label className="text-xs text-slate-600">{t("Effective date to")}<input aria-label={t("Effective date to")} type="date" value={effectiveTo} onChange={(event) => { const value = event.target.value; setEffectiveTo(value); onFilter?.(search, currencyFilter, effectiveFrom, value); }} className="mt-1 w-full rounded-md border p-2 text-sm" /></label>
      </div>
      {!loading && !readError && <p className="text-xs text-slate-500">{t("Rows on this page:")} {visibleRates.length}{t(". Rates remain source records and are not automatically selected.")}</p>}
      {loading ? (
        <p className="text-sm text-slate-500">{t("Loading exchange-rate records…")}</p>
      ) : readError ? (
        <div>
          <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-3 text-sm text-red-800">{t(readError)}</p>
          {onRetry && <button type="button" onClick={onRetry} className="mt-2 rounded border px-3 py-2 text-sm">{retryLabel}</button>}
        </div>
      ) : rates.length === 0 ? (
        <p className="text-sm text-slate-500">{t("No exchange-rate records found.")}</p>
      ) : visibleRates.length === 0 ? (
        <p className="text-sm text-slate-500">{t("No exchange-rate records match these filters.")}</p>
      ) : (
        <div className="overflow-x-auto rounded-lg border border-slate-200 bg-white">
          <table className="w-full text-left text-sm">
            <thead>
              <tr className="border-b text-slate-500">
                <th className="p-3">{t("From currency")}</th>
                <th className="p-3">{t("To currency")}</th>
                <th className="p-3">{t("Conversion rate")}</th>
                <th className="p-3">{t("Rate record ID")}</th>
                <th className="p-3">{t("Rate type")}</th>
                <th className="p-3">{t("Source")}</th>
                <th className="p-3">{t("Effective date")}</th>
                <th className="p-3">{t("Recorded by")}</th>
                <th className="p-3">{t("Recorded at")}</th>
              </tr>
            </thead>
            <tbody>
              {visibleRates.map((rate) => (
                <tr key={rate.id} className="border-b last:border-0">
                  <td className="p-3">{rate.currency_code}</td>
                  <td className="p-3"><bdi>{rate.target_currency_code??"IQD"}</bdi></td>
                  <td className="p-3 font-mono"><bdi>{rate.conversion_rate??rate.rate_to_iqd}</bdi></td>
                  <td className="p-3 select-all font-mono text-xs"><bdi>{rate.id}</bdi></td>
                  <td className="p-3">{rate.rate_type}</td>
                  <td className="p-3">{rate.source}</td>
                  <td className="p-3">{rate.effective_date}</td>
                  <td className="p-3 font-mono text-xs">{rate.created_by}</td>
                  <td className="p-3">{rate.created_at}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {onPage&&!loading&&!readError&&<OperationalRegistryPager meta={pagination} onPage={onPage} loading={loading} language={language}/>}
    </section>
  );
}

export default function ExchangeRatesPanel({
  canManage,
}: {
  canManage: boolean;
}) {
  type Query = { q: string; currency: string; from: string; to: string; page: string };
  const initialQuery: Query = { q: "", currency: "all", from: "", to: "", page: "1" };
  const [currencies, setCurrencies] = useState<Currency[]>([]);
  const [pagination, setPagination] = useState<RegistryMeta>();
  const [query, setQuery] = useState({ filters: initialQuery, revision: 0 });
  const queryRef = useRef(query);
  const [rates, setRates] = useState<ExchangeRate[]>([]);
  const [loading, setLoading] = useState(true);
  const [readError, setReadError] = useState("");
  const [error, setError] = useState("");
  const [creating,setCreating]=useState(false),[createNotice,setCreateNotice]=useState(""),[writeUncertain,setWriteUncertain]=useState(false);
  const writeLock=useRef(false),uncertainRefresh=useRef<number|null>(null);

  // Fence pending responses synchronously at the moment the user changes context.
  const beginRead = useCallback((filters: Query) => {
    const next = { filters, revision: queryRef.current.revision + 1 };
    queryRef.current = next;
    setRates([]);
    setPagination(undefined);
    setReadError("");
    setLoading(true);
    setQuery(next);
  }, []);

  const filter = useCallback((q: string, currency: string, from: string, to: string) => {
    const current = queryRef.current.filters;
    if (current.q !== q || current.currency !== currency || current.from !== from || current.to !== to) {
      beginRead({ q, currency, from, to, page: "1" });
    }
  }, [beginRead]);

  useEffect(() => {
    let cancelled = false;
    const isCurrent = () => !cancelled && queryRef.current.revision === query.revision;
    const timeoutId = window.setTimeout(async () => {
      if (!isCurrent()) return;
      try {
        const response = await fetch("/api/exchange-rates?" + new URLSearchParams(query.filters), { cache: "no-store" });
        const data = await response.json();
        if (!isCurrent()) return;
        if (!response.ok) {
          // Do not display raw browser/network errors or untranslated server diagnostics.
          setReadError(data.error === "Invalid registry filters." ? data.error : "Unable to load exchange-rate records.");
          return;
        }
        if (!Array.isArray(data.currencies) || !Array.isArray(data.exchange_rates) ||
            data.pagination?.page !== Number(query.filters.page)) {
          setReadError("Unable to load exchange-rate records.");
          return;
        }
        setCurrencies(data.currencies);
        setRates(data.exchange_rates);
        setPagination(data.pagination);
        if(uncertainRefresh.current===query.revision){uncertainRefresh.current=null;setWriteUncertain(false);}
      } catch {
        if (isCurrent()) setReadError("Unable to load exchange-rate records.");
      } finally {
        if (isCurrent()) setLoading(false);
      }
    }, 250);
    return () => { cancelled = true; window.clearTimeout(timeoutId); };
  }, [query]);

  async function createRate(event: FormEvent<HTMLFormElement>):Promise<boolean> {
    event.preventDefault();
    if(writeLock.current||writeUncertain)return false;
    writeLock.current=true;
    const form = event.currentTarget;
    const payload = Object.fromEntries(new FormData(form).entries());
    setCreating(true);setError("");setCreateNotice("");
    try {
      const response = await fetch("/api/exchange-rates", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      const data = await response.json();
      if (!response.ok){setError(typeof data.error==="string"?data.error:"Unable to record the exchange rate.");return false;}
      form.reset();setCreateNotice("Exchange-rate source recorded.");beginRead(queryRef.current.filters);return true;
    } catch {
      setWriteUncertain(true);setError("Unable to confirm whether the exchange rate was saved. Refresh the register and check the evidence before retrying.");return false;
    } finally {writeLock.current=false;setCreating(false);}
  }

  return (
    <ExchangeRatesRegister
      currencies={currencies}
      rates={rates}
      pagination={pagination}
      onFilter={filter}
      onPage={n => {
        if (!loading && !readError && pagination && query.revision === queryRef.current.revision &&
            (n === pagination.page - 1 && n >= 1 || n === pagination.page + 1 && pagination.has_more)) {
          beginRead({ ...queryRef.current.filters, page: String(n) });
        }
      }}
      loading={loading}
      error={error}
      readError={readError}
      onRetry={() => beginRead(queryRef.current.filters)}
      canManage={canManage}
      onCreate={createRate}
      creating={creating} createNotice={createNotice} writeUncertain={writeUncertain}
      onRefreshAfterWrite={()=>{uncertainRefresh.current=queryRef.current.revision+1;beginRead(queryRef.current.filters);}}
    />
  );
}
