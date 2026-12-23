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
  canManage: boolean;
  onCreate: (event: FormEvent<HTMLFormElement>) => void;
  pagination?:RegistryMeta; onPage?:(page:number)=>void; onFilter?:(q:string,currency:string,from:string,to:string)=>void;
};

export function ExchangeRatesRegister({
  currencies,
  rates,
  loading,
  error,
  canManage,
  onCreate,pagination,onPage,onFilter,
}: ExchangeRatesRegisterProps) {
  const { t,language } = useAccountingUi();
  const [search, setSearch] = useState("");
  const [currencyFilter, setCurrencyFilter] = useState("all");
  const [effectiveFrom, setEffectiveFrom] = useState("");
  const [effectiveTo, setEffectiveTo] = useState("");
  const [fromCurrency,setFromCurrency]=useState("");
  const [targetCurrency,setTargetCurrency]=useState("");
  useEffect(()=>{if(onFilter){const timer=setTimeout(()=>onFilter(search,currencyFilter,effectiveFrom,effectiveTo),250);return()=>clearTimeout(timer)}},[search,currencyFilter,effectiveFrom,effectiveTo,onFilter]);
  const visibleRates = onFilter?rates:filterExchangeRateRegisterRows(rates, {
    search, currency: currencyFilter, effectiveFrom, effectiveTo,
  });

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
      {canManage && (
        <form onSubmit={onCreate} className="grid gap-3 rounded-lg border border-slate-200 bg-white p-4 md:grid-cols-2 xl:grid-cols-5">
          <label className="text-sm">{t("From currency")}
            <select name="currency_code" required value={fromCurrency} onChange={e=>{setFromCurrency(e.target.value);if(e.target.value===targetCurrency)setTargetCurrency("");}} className="mt-1 w-full rounded-md border p-2">
              <option value="">{t("Choose a currency")}</option>
              {currencies.map((currency) => (
                <option key={currency.currency_code} value={currency.currency_code}>
                  {currency.currency_code} · {currency.currency_name}
                </option>
              ))}
            </select>
          </label>
          <label className="text-sm">{t("To currency")}
            <select name="target_currency_code" required value={targetCurrency} onChange={e=>setTargetCurrency(e.target.value)} className="mt-1 w-full rounded-md border p-2">
              <option value="">{t("Choose a currency")}</option>
              {currencies.filter(currency=>currency.currency_code!==fromCurrency).map(currency=>
                <option key={currency.currency_code} value={currency.currency_code}>{currency.currency_code} · {currency.currency_name}</option>)}
            </select>
          </label>
          <label className="text-sm">{t("Conversion rate")}
            <input name="conversion_rate" required inputMode="decimal" pattern="(?:0|[1-9][0-9]{0,11})(?:\.[0-9]{1,12})?" className="mt-1 w-full rounded-md border p-2" />
          </label>
          <label className="text-sm">{t("Rate type")}
            <input name="rate_type" required className="mt-1 w-full rounded-md border p-2" />
          </label>
          <label className="text-sm">{t("Source")}
            <input name="source" required className="mt-1 w-full rounded-md border p-2" />
          </label>
          <label className="text-sm">{t("Effective date")}
            <input name="effective_date" type="date" required className="mt-1 w-full rounded-md border p-2" />
          </label>
          <button disabled={currencies.length<2||!fromCurrency||!targetCurrency} className="rounded-md bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50 xl:col-span-5">
            {t("Record exchange-rate source")}
          </button>
        </form>
      )}
      <div className="grid gap-2 sm:grid-cols-2 xl:grid-cols-4">
        <label className="text-xs text-slate-600">{t("Search exchange-rate records")}
          <input aria-label={t("Search exchange-rate records")} value={search} onChange={(event) => setSearch(event.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm" />
        </label>
        <label className="text-xs text-slate-600">{t("Currency")}
          <select aria-label={t("Filter exchange-rate records by currency")} value={currencyFilter} onChange={(event) => setCurrencyFilter(event.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm">
            <option value="all">{t("All recorded currencies")}</option>{currencies.map((currency) => <option key={currency.currency_code} value={currency.currency_code}>{currency.currency_code}</option>)}
          </select>
        </label>
        <label className="text-xs text-slate-600">{t("Effective date from")}<input aria-label={t("Effective date from")} type="date" value={effectiveFrom} onChange={(event) => setEffectiveFrom(event.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm" /></label>
        <label className="text-xs text-slate-600">{t("Effective date to")}<input aria-label={t("Effective date to")} type="date" value={effectiveTo} onChange={(event) => setEffectiveTo(event.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm" /></label>
      </div>
      <p className="text-xs text-slate-500">{t("Rows on this page:")} {visibleRates.length}{t(". Rates remain source records and are not automatically selected.")}</p>
      {loading ? (
        <p className="text-sm text-slate-500">{t("Loading exchange-rate records…")}</p>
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
      {onPage&&<OperationalRegistryPager meta={pagination} onPage={onPage} loading={loading} language={language}/>}
    </section>
  );
}

export default function ExchangeRatesPanel({
  canManage,
}: {
  canManage: boolean;
}) {
  const { t } = useAccountingUi();
  const [currencies, setCurrencies] = useState<Currency[]>([]);
  const [pagination,setPagination]=useState<RegistryMeta>();
  const [query,setQuery]=useState({q:"",currency:"all",from:"",to:"",page:"1"});
  const filter=useCallback((q:string,currency:string,from:string,to:string)=>setQuery(x=>x.q===q&&x.currency===currency&&x.from===from&&x.to===to?x:{q,currency,from,to,page:"1"}),[]);
  const [rates, setRates] = useState<ExchangeRate[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

  const requestId=useRef(0);
  const loadRates=useCallback(async()=> {
    const id=++requestId.current;
    setLoading(true);
    setError("");
    try {
      const response = await fetch("/api/exchange-rates?"+new URLSearchParams(query), { cache: "no-store" });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to load exchange-rate records.");
      if(id!==requestId.current)return;setCurrencies(data.currencies ?? []);
      setRates(data.exchange_rates ?? []);setPagination(data.pagination);
    } catch (loadError) {
      if(id===requestId.current)setError(loadError instanceof Error ? loadError.message : "Unable to load exchange-rate records.");
    } finally {
      if(id===requestId.current)setLoading(false);
    }
  },[query]);

  useEffect(() => {
    const timeoutId = window.setTimeout(() => void loadRates(), 0);
    return () => window.clearTimeout(timeoutId);
  }, [loadRates]);

  async function createRate(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setError("");
    const form = event.currentTarget;
    const payload = Object.fromEntries(new FormData(form).entries());
    try {
      const response = await fetch("/api/exchange-rates", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to record the exchange rate.");
      form.reset();
      await loadRates();
    } catch (createError) {
      setError(createError instanceof Error ? createError.message : "Unable to record the exchange rate.");
    }
  }

  return (
    <ExchangeRatesRegister
      currencies={currencies}
      rates={rates} pagination={pagination} onFilter={filter} onPage={n=>setQuery(x=>({...x,page:String(n)}))}
      loading={loading}
      error={t(error)}
      canManage={canManage}
      onCreate={(event) => void createRate(event)}
    />
  );
}
