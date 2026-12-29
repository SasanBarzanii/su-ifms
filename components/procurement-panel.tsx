"use client";

import { opsDirection, opsError, opsLocale, opsPolicyLabel, opsStatus, opsText } from "@/src/lib/operations-copy";

import PurchaseOrderWorkflowPanel from "@/components/purchase-order-workflow-panel";
import OperationalRegistryPager from "@/components/operational-registry-pager";
import OperationalRegistrySelect from "@/components/operational-registry-select";
import {type RegistryMeta} from "@/src/lib/operational-registry";
import { useCallback, useEffect, useRef, useState, type FormEvent } from "react";
import {
  filterPurchaseOrderRegisterRows,
  filterSupplierRegisterRows,
} from "@/src/lib/procurement-register";

type Supplier = import("@/src/lib/procurement-register").SupplierRegisterRow;

type PurchaseOrder = import("@/src/lib/procurement-register").PurchaseOrderRegisterRow;
type PolicyOption = { value: string; label?: string; label_en?: string; label_ku?: string; label_ar?: string };
type ProcurementPolicy = { procurement_methods?: PolicyOption[]; purchasing_categories?: PolicyOption[]; currencies?: PolicyOption[]; supplier_requirements?: { require_email?: boolean | null; require_phone?: boolean | null; require_address?: boolean | null; require_tax_id?: boolean | null } };

type ProcurementRegisterProps = {
  language?: string;
  suppliers: Supplier[];
  supplierOptions?: Supplier[];
  optionRefresh?:number;
  supplierPage?:RegistryMeta;
  orderPage?:RegistryMeta;
  onSupplierPage?:(page:number)=>void;
  onOrderPage?:(page:number)=>void;
  onSupplierFilter?:(q:string,state:string)=>void;
  onOrderFilter?:(q:string,status:string,from:string,to:string,supplier:string)=>void;
  purchaseOrders: PurchaseOrder[];
  loading: boolean;
  registerFailed?:boolean;
  error: string;
  canCreate: boolean;
  submitting: "supplier" | "purchase-order" | null;
  success: string;
  policyOptions: ProcurementPolicy;
  policyLoading: boolean;
  policyDate: string;
  onPolicyDateChange: (value: string) => void;
  onCreateSupplier: (event: FormEvent<HTMLFormElement>) => void;
  onCreatePurchaseOrder: (event: FormEvent<HTMLFormElement>) => void;
};

export function ProcurementRegister({
  language = "EN",
  suppliers, supplierOptions=suppliers, optionRefresh=0, supplierPage,orderPage,onSupplierPage,onOrderPage,onSupplierFilter,onOrderFilter,
  purchaseOrders,
  loading,
  registerFailed=false,
  error,
  canCreate,
  submitting,
  success,
  policyOptions,
  policyLoading,
  policyDate,
  onPolicyDateChange,
  onCreateSupplier,
  onCreatePurchaseOrder,
}: ProcurementRegisterProps) {
  const [supplierSearch, setSupplierSearch] = useState("");
  const [supplierState, setSupplierState] = useState("all");
  const [orderSearch, setOrderSearch] = useState("");
  const [orderState, setOrderState] = useState("all");
  const [dateFrom, setDateFrom] = useState("");
  const [dateTo, setDateTo] = useState("");
  const [supplierFilter,setSupplierFilter]=useState("");
  const [chosenSupplier,setChosenSupplier]=useState("");
  const supplierNames = new Map(supplierOptions.map((supplier) => [
    supplier.id,
    `${supplier.supplier_code} · ${supplier.supplier_name}`,
  ]));
  const visibleSuppliers = onSupplierFilter?suppliers:filterSupplierRegisterRows(suppliers, supplierSearch, supplierState as "all" | "active" | "inactive");
  const visibleOrders = onOrderFilter?purchaseOrders:filterPurchaseOrderRegisterRows(purchaseOrders, supplierNames, {
    search: orderSearch, status: orderState, dateFrom, dateTo,
  });
  const visibleStatusCounts = visibleOrders.reduce<Record<string, number>>((counts, order) => {
    counts[order.status] = (counts[order.status] ?? 0) + 1;
    return counts;
  }, {});
  return (
    <div dir={opsDirection(language)} lang={opsLocale(language)} className="space-y-6">
      {error && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800">{opsError(language, error, "Unable to complete action.")}</p>}
      {success && <p role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-4 text-sm text-emerald-800">{success === "Supplier created successfully." ? opsText(language, "Supplier created successfully.") : opsText(language, "Draft purchase order created successfully.")}</p>}
      {canCreate && (
        <div className="grid gap-5 xl:grid-cols-2">
          <form onSubmit={onCreateSupplier} className="space-y-4 rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
            <h3 className="font-bold text-[#10294b]">{opsText(language, "Add supplier")}</h3>
            <label className="block text-sm">{opsText(language, "Supplier code")}<input name="supplier_code" required maxLength={50} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">{opsText(language, "Supplier name")}<input name="supplier_name" required maxLength={200} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">{opsText(language, "Contact person")}<input name="contact_person" maxLength={150} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">{opsText(language, "Email")}<input name="email" type="email" maxLength={255} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">{opsText(language, "Phone")}<input name="phone" maxLength={50} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">{opsText(language, "Address")}<textarea name="address" maxLength={2000} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">{opsText(language, "Tax ID")}<input name="tax_id" maxLength={100} className="mt-1 w-full rounded-md border p-2" /></label>
            <button type="submit" disabled={loading || submitting !== null} className="rounded-md bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{submitting === "supplier" ? opsText(language, "Creating supplier...") : opsText(language, "Create supplier")}</button>
          </form>
          <form onSubmit={onCreatePurchaseOrder} className="space-y-4 rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
            <h3 className="font-bold text-[#10294b]">{opsText(language, "Create draft purchase order")}</h3>
            <label className="block text-sm">{opsText(language, "PO number")}<input name="po_number" required maxLength={50} className="mt-1 w-full rounded-md border p-2" /></label>
            {onSupplierFilter?<OperationalRegistrySelect endpoint="/api/procurement/suppliers?state=active" field="suppliers" kind="supplier" label={opsText(language,"Supplier")} emptyLabel={opsText(language,"Select a supplier")} value={chosenSupplier} onChange={setChosenSupplier} language={language} name="supplier_id" required refreshKey={optionRefresh}/>: <label className="block text-sm">{opsText(language, "Supplier")}<select name="supplier_id" required defaultValue="" className="mt-1 w-full rounded-md border p-2"><option value="" disabled>{opsText(language, "Select a supplier")}</option>{supplierOptions.map((supplier) => <option key={supplier.id} value={supplier.id}>{supplier.supplier_code} · {supplier.supplier_name}</option>)}</select></label>}
            <label className="block text-sm">{opsText(language, "Procurement method")}<select name="procurement_method" required defaultValue="" className="mt-1 w-full rounded-md border p-2"><option value="">{opsText(language, "Select a configured method")}</option>{(policyOptions.procurement_methods ?? []).map((option) => <option key={option.value} value={option.value}>{opsPolicyLabel(language, option)}</option>)}</select></label>
            <label className="block text-sm">{opsText(language, "Purchasing category")}<select name="purchasing_category" required defaultValue="" className="mt-1 w-full rounded-md border p-2"><option value="">{opsText(language, "Select a configured category")}</option>{(policyOptions.purchasing_categories ?? []).map((option) => <option key={option.value} value={option.value}>{opsPolicyLabel(language, option)}</option>)}</select></label>
            <label className="block text-sm">{opsText(language, "Transaction currency")}<select name="currency_code" required defaultValue="" className="mt-1 w-full rounded-md border p-2"><option value="">{opsText(language, "Select a configured currency")}</option>{(policyOptions.currencies ?? []).map((option) => <option key={option.value} value={option.value}>{opsPolicyLabel(language, option)}</option>)}</select></label>
            <label className="block text-sm">{opsText(language, "Order date")}<input name="order_date" type="date" required value={policyDate} onChange={(event) => onPolicyDateChange(event.target.value)} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">{opsText(language, "Description")}<textarea name="description" maxLength={2000} className="mt-1 w-full rounded-md border p-2" /></label>
            <p className="text-xs text-slate-500">{opsText(language, "New purchase orders are created as draft. Options come from approved policy effective on the order date.")}</p>
            {policyLoading && <p className="text-xs text-slate-500">{opsText(language, "Loading approved policy options…")}</p>}
            {!policyLoading && (!(policyOptions.procurement_methods?.length) || !(policyOptions.purchasing_categories?.length) || !(policyOptions.currencies?.length)) && <p role="alert" className="text-xs text-amber-700">{opsText(language, "Procurement methods, purchasing categories and currencies must be configured and approved for this date before a purchase order can be created.")}</p>}
            <button type="submit" disabled={loading || submitting !== null || (onSupplierFilter?!chosenSupplier:supplierOptions.length===0) || policyLoading || !(policyOptions.procurement_methods?.length) || !(policyOptions.purchasing_categories?.length) || !(policyOptions.currencies?.length)} className="rounded-md bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{submitting === "purchase-order" ? opsText(language, "Creating purchase order...") : opsText(language, "Create purchase order")}</button>
          </form>
        </div>
      )}
      <div className="grid gap-5 xl:grid-cols-2">
        <section className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
          <h3 className="mb-4 font-bold text-[#10294b]">{opsText(language, "Suppliers")}</h3>
          <div className="mb-3 grid gap-2 sm:grid-cols-2">
            <label className="text-xs text-slate-600">{opsText(language, "Search suppliers")}
              <input aria-label={opsText(language, "Search suppliers")} value={supplierSearch} onChange={(event) => {setSupplierSearch(event.target.value);onSupplierFilter?.(event.target.value,supplierState);}} className="mt-1 w-full rounded-md border p-2 text-sm" />
            </label>
            <label className="text-xs text-slate-600">{opsText(language, "Stored supplier state")}
              <select aria-label={opsText(language, "Filter suppliers by stored state")} value={supplierState} onChange={(event) => {setSupplierState(event.target.value);onSupplierFilter?.(supplierSearch,event.target.value);}} className="mt-1 w-full rounded-md border p-2 text-sm">
                <option value="all">{opsText(language, "All")}</option><option value="active">{opsText(language, "Active")}</option><option value="inactive">{opsText(language, "Inactive")}</option>
              </select>
            </label>
          </div>
          {loading ? <p className="text-sm text-slate-500">{opsText(language, "Loading suppliers…")}</p> : registerFailed ? null : suppliers.length === 0 ? <p className="text-sm text-slate-500">{opsText(language, "No suppliers found.")}</p> : visibleSuppliers.length === 0 ? <p className="text-sm text-slate-500">{opsText(language, "No suppliers match these filters.")}</p> : (
            <div className="overflow-x-auto"><table className="w-full text-start text-sm"><thead><tr className="border-b text-slate-500"><th className="p-2">{opsText(language, "Code")}</th><th className="p-2">{opsText(language, "Supplier")}</th><th className="p-2">{opsText(language, "Status")}</th></tr></thead><tbody>{visibleSuppliers.map((supplier) => <tr key={supplier.id} className="border-b last:border-0"><td className="p-2">{supplier.supplier_code}</td><td className="p-2">{supplier.supplier_name}</td><td className="p-2">{supplier.is_active ? opsText(language, "Active") : opsText(language, "Inactive")}</td></tr>)}</tbody></table></div>
          )}
          {onSupplierPage&&<OperationalRegistryPager meta={supplierPage} loading={loading} language={language} onPage={onSupplierPage}/>}
        </section>
        <section className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
          <h3 className="mb-4 font-bold text-[#10294b]">{opsText(language, "Purchase orders")}</h3>
          <div className="mb-3 grid gap-2 sm:grid-cols-2 xl:grid-cols-4">
            <label className="text-xs text-slate-600">{opsText(language, "Search purchase orders")}
              <input aria-label={opsText(language, "Search purchase orders")} value={orderSearch} onChange={(event) => {setOrderSearch(event.target.value);onOrderFilter?.(event.target.value,orderState,dateFrom,dateTo,supplierFilter);}} className="mt-1 w-full rounded-md border p-2 text-sm" />
            </label>
            <label className="text-xs text-slate-600">{opsText(language, "Stored status")}
              <select aria-label={opsText(language, "Filter purchase orders by status")} value={orderState} onChange={(event) => {setOrderState(event.target.value);onOrderFilter?.(orderSearch,event.target.value,dateFrom,dateTo,supplierFilter);}} className="mt-1 w-full rounded-md border p-2 text-sm">
                <option value="all">{opsText(language, "All")}</option><option value="draft">{opsText(language, "Draft")}</option><option value="submitted">{opsText(language, "Submitted")}</option><option value="approved">{opsText(language, "Approved")}</option><option value="completed">{opsText(language, "Completed")}</option><option value="cancelled">{opsText(language, "Cancelled")}</option>
              </select>
            </label>
            {onOrderFilter?<OperationalRegistrySelect endpoint="/api/procurement/suppliers" field="suppliers" kind="supplier" label={opsText(language,"Supplier")} emptyLabel={opsText(language,"All")} value={supplierFilter} onChange={value=>{setSupplierFilter(value);onOrderFilter?.(orderSearch,orderState,dateFrom,dateTo,value);}} language={language} refreshKey={optionRefresh}/>: <label className="text-xs text-slate-600">{opsText(language,"Supplier")}<select value={supplierFilter} onChange={e=>setSupplierFilter(e.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm"><option value="">{opsText(language,"All")}</option>{supplierOptions.map(x=><option key={x.id} value={x.id}>{x.supplier_code} · {x.supplier_name}</option>)}</select></label>}<label className="text-xs text-slate-600">{opsText(language, "Order date from")}<input aria-label={opsText(language, "Order date from")} type="date" value={dateFrom} onChange={(event) => {setDateFrom(event.target.value);onOrderFilter?.(orderSearch,orderState,event.target.value,dateTo,supplierFilter);}} className="mt-1 w-full rounded-md border p-2 text-sm" /></label>
            <label className="text-xs text-slate-600">{opsText(language, "Order date to")}<input aria-label={opsText(language, "Order date to")} type="date" value={dateTo} onChange={(event) => {setDateTo(event.target.value);onOrderFilter?.(orderSearch,orderState,dateFrom,event.target.value,supplierFilter);}} className="mt-1 w-full rounded-md border p-2 text-sm" /></label>
          </div>
          {!loading&&!registerFailed&&<p className="mb-2 text-xs text-slate-500">{opsText(language, "Rows on this page:")} {visibleOrders.length}{opsText(language, ". Status counts in these rows:")} {Object.entries(visibleStatusCounts).map(([status, count]) => `${language === "EN" ? status : opsStatus(language, status)} ${count}`).join(" · ") || opsText(language, "none")}.</p>}
          {loading ? <p className="text-sm text-slate-500">{opsText(language, "Loading purchase orders…")}</p> : registerFailed ? null : purchaseOrders.length === 0 ? <p className="text-sm text-slate-500">{opsText(language, "No purchase orders found.")}</p> : visibleOrders.length === 0 ? <p className="text-sm text-slate-500">{opsText(language, "No purchase orders match these filters.")}</p> : (
            <div className="overflow-x-auto"><table className="w-full text-start text-sm"><thead><tr className="border-b text-slate-500"><th className="p-2">{opsText(language, "PO number")}</th><th className="p-2">{opsText(language, "Supplier")}</th><th className="p-2">{opsText(language, "Currency")}</th><th className="p-2">{opsText(language, "Method")}</th><th className="p-2">{opsText(language, "Category")}</th><th className="p-2">{opsText(language, "Date")}</th><th className="p-2">{opsText(language, "Stored status")}</th></tr></thead><tbody>{visibleOrders.map((order) => <tr key={order.id} className="border-b last:border-0"><td className="p-2">{order.po_number}</td><td className="p-2">{supplierNames.get(order.supplier_id) ?? (order.suppliers ? [Array.isArray(order.suppliers)?order.suppliers[0]?.supplier_code:order.suppliers.supplier_code,Array.isArray(order.suppliers)?order.suppliers[0]?.supplier_name:order.suppliers.supplier_name].filter(Boolean).join(" · ") : opsText(language, "Supplier unavailable"))}</td><td className="p-2">{order.currency_code}</td><td className="p-2"><bdi>{order.procurement_method ?? "—"}</bdi></td><td className="p-2"><bdi>{order.purchasing_category ?? "—"}</bdi></td><td className="p-2">{order.order_date}</td><td className="p-2">{order.status === "draft" ? opsText(language, "draft · not approved") : language === "EN" ? `stored value: ${order.status}` : opsStatus(language, order.status)}</td></tr>)}</tbody></table></div>
          )}
          {onOrderPage&&<OperationalRegistryPager meta={orderPage} loading={loading} language={language} onPage={onOrderPage}/>}
        </section>
      </div>
    </div>
  );
}

export default function ProcurementPanel({ canCreate, language = "EN", permissions = [] }: { canCreate: boolean; language?: string; permissions?: string[] }) {
  const [optionRefresh,setOptionRefresh]=useState(0);
  const [supplierPaging,setSupplierPaging]=useState<RegistryMeta>();
  const [orderPaging,setOrderPaging]=useState<RegistryMeta>();
  const [supplierQuery,setSupplierQuery]=useState({q:"",state:"all",page:"1"});
  const [orderQuery,setOrderQuery]=useState({q:"",status:"all",from:"",to:"",supplier_id:"",page:"1"});
  const [suppliers, setSuppliers] = useState<Supplier[]>([]);
  const [purchaseOrders, setPurchaseOrders] = useState<PurchaseOrder[]>([]);
  const [loading, setLoading] = useState(true);
  const [registerFailed,setRegisterFailed]=useState(false);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");
  const [submitting, setSubmitting] = useState<"supplier" | "purchase-order" | null>(null);
  const [policyDate, setPolicyDate] = useState(() => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,"0")}-${String(d.getDate()).padStart(2,"0")}`; });
  const [policyOptions, setPolicyOptions] = useState<ProcurementPolicy>({});
  const [policyLoading, setPolicyLoading] = useState(true);

  const requestId=useRef(0);
  const supplierQueryRef=useRef(supplierQuery), orderQueryRef=useRef(orderQuery);
  const loadRegister=useCallback(async()=> {
    const id=++requestId.current;
    setLoading(true);setRegisterFailed(false);
    setSuppliers([]);setPurchaseOrders([]);setSupplierPaging(undefined);setOrderPaging(undefined);
    setError("");
    try {
      const supplierParams=new URLSearchParams(supplierQueryRef.current),orderParams=new URLSearchParams(orderQueryRef.current);
      const [supplierResponse,orderResponse] = await Promise.all([
        fetch("/api/procurement/suppliers?"+supplierParams, { cache: "no-store" }),
        fetch("/api/procurement/purchase-orders?"+orderParams, { cache: "no-store" }),
      ]);
      const [supplierData, orderData] = await Promise.all([supplierResponse.json(), orderResponse.json()]);
      if (!supplierResponse.ok) throw new Error(supplierData.error || "Unable to load suppliers.");
      if (!orderResponse.ok) throw new Error(orderData.error || "Unable to load purchase orders.");
      if(!Array.isArray(supplierData.suppliers)||!Array.isArray(orderData.purchase_orders))throw new Error("Unable to load procurement records.");
      if(id!==requestId.current)return false;
      setSuppliers(supplierData.suppliers ?? []);setSupplierPaging(supplierData.pagination);setOrderPaging(orderData.pagination);
      setPurchaseOrders(orderData.purchase_orders ?? []);
      return true;
    } catch (loadError) {
      if(id===requestId.current){setRegisterFailed(true);setSuppliers([]);setPurchaseOrders([]);setSupplierPaging(undefined);setOrderPaging(undefined);setError(loadError instanceof Error ? loadError.message : "Unable to load procurement records.");}
      return false;
    } finally {
      if(id===requestId.current)setLoading(false);
    }
  },[]);

  function updateSupplierQuery(next:typeof supplierQuery){supplierQueryRef.current=next;setSupplierQuery(next);void loadRegister();}
  function updateOrderQuery(next:typeof orderQuery){orderQueryRef.current=next;setOrderQuery(next);void loadRegister();}
  const onSupplierFilter=(q:string,state:string)=>updateSupplierQuery({q,state,page:"1"});
  const onOrderFilter=(q:string,status:string,from:string,to:string,supplier_id:string)=>updateOrderQuery({q,status,from,to,supplier_id,page:"1"});

  const invalidateRegister=useCallback(()=>{requestId.current++;},[]);
  useEffect(() => {
    const timeoutId = window.setTimeout(() => void loadRegister(), 0);
    return () => {window.clearTimeout(timeoutId);invalidateRegister();};
  }, [loadRegister,invalidateRegister]);

  useEffect(() => {
    let cancelled = false;
    async function loadPolicy() {
      setPolicyLoading(true);
      setPolicyOptions({});
      try {
        const response = await fetch(`/api/procurement/policy-options?date=${encodeURIComponent(policyDate)}`, { cache: "no-store" });
        const data = await response.json();
        if (!response.ok) throw new Error(data.error || "Unable to load Procurement policy options.");
        if (!cancelled) setPolicyOptions(data.policyOptions ?? {});
      } catch {
        if (!cancelled) setPolicyOptions({});
      } finally {
        if (!cancelled) setPolicyLoading(false);
      }
    }
    if (/^\d{4}-\d{2}-\d{2}$/.test(policyDate)) void loadPolicy();

    return () => { cancelled = true; };
  }, [policyDate]);

  async function submit(event: FormEvent<HTMLFormElement>, endpoint: string, kind: "supplier" | "purchase-order") {
    event.preventDefault();
    if (submitting !== null) return;
    setError("");
    setSuccess("");
    setSubmitting(kind);
    const form = event.currentTarget;
    const payload = Object.fromEntries(new FormData(form).entries());
    try {
      const response = await fetch(endpoint, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "Unable to create record.");
      form.reset();
      setSuccess(kind === "supplier" ? "Supplier created successfully." : "Draft purchase order created successfully.");
      if(kind==="supplier")setOptionRefresh(n=>n+1);
      await loadRegister();
    } catch (submitError) {
      setError(submitError instanceof Error ? submitError.message : "Unable to create record.");
    } finally {
      setSubmitting(null);
    }
  }

  function changePolicyDate(value: string) {
    setPolicyOptions({});
    setPolicyDate(value);
    if (!value) setPolicyLoading(false);
  }

  return <div dir={opsDirection(language)} lang={opsLocale(language)} className="space-y-6"><ProcurementRegister language={language} suppliers={suppliers} optionRefresh={optionRefresh} supplierPage={supplierPaging} orderPage={orderPaging} onSupplierFilter={onSupplierFilter} onOrderFilter={onOrderFilter} onSupplierPage={n=>updateSupplierQuery({...supplierQueryRef.current,page:String(n)})} onOrderPage={n=>updateOrderQuery({...orderQueryRef.current,page:String(n)})} purchaseOrders={purchaseOrders} loading={loading} registerFailed={registerFailed} error={error} success={success} submitting={submitting} canCreate={canCreate} policyOptions={policyOptions} policyLoading={policyLoading} policyDate={policyDate} onPolicyDateChange={changePolicyDate} onCreateSupplier={(event) => void submit(event, "/api/procurement/suppliers", "supplier")} onCreatePurchaseOrder={(event) => void submit(event, "/api/procurement/purchase-orders", "purchase-order")} />
    <PurchaseOrderWorkflowPanel key={new URLSearchParams(orderQuery).toString()} orders={purchaseOrders} language={language} permissions={permissions} onChange={loadRegister} />
  </div>;
}
