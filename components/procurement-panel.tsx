"use client";

import PurchaseOrderWorkflowPanel from "@/components/purchase-order-workflow-panel";
import { useEffect, useState, type FormEvent } from "react";
import {
  filterPurchaseOrderRegisterRows,
  filterSupplierRegisterRows,
} from "@/src/lib/procurement-register";

type Supplier = import("@/src/lib/procurement-register").SupplierRegisterRow;

type PurchaseOrder = import("@/src/lib/procurement-register").PurchaseOrderRegisterRow;
type PolicyOption = { value: string; label?: string; label_en?: string };
type ProcurementPolicy = { procurement_methods?: PolicyOption[]; purchasing_categories?: PolicyOption[]; currencies?: PolicyOption[]; supplier_requirements?: { require_email?: boolean | null; require_phone?: boolean | null; require_address?: boolean | null; require_tax_id?: boolean | null } };

type ProcurementRegisterProps = {
  suppliers: Supplier[];
  purchaseOrders: PurchaseOrder[];
  loading: boolean;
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
  suppliers,
  purchaseOrders,
  loading,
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
  const supplierNames = new Map(suppliers.map((supplier) => [
    supplier.id,
    `${supplier.supplier_code} · ${supplier.supplier_name}`,
  ]));
  const visibleSuppliers = filterSupplierRegisterRows(suppliers, supplierSearch, supplierState as "all" | "active" | "inactive");
  const visibleOrders = filterPurchaseOrderRegisterRows(purchaseOrders, supplierNames, {
    search: orderSearch, status: orderState, dateFrom, dateTo,
  });
  const visibleStatusCounts = visibleOrders.reduce<Record<string, number>>((counts, order) => {
    counts[order.status] = (counts[order.status] ?? 0) + 1;
    return counts;
  }, {});
  return (
    <div className="space-y-6">
      {error && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800">{error}</p>}
      {success && <p role="status" className="rounded-lg border border-emerald-200 bg-emerald-50 p-4 text-sm text-emerald-800">{success}</p>}
      {canCreate && (
        <div className="grid gap-5 xl:grid-cols-2">
          <form onSubmit={onCreateSupplier} className="space-y-4 rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
            <h3 className="font-bold text-[#10294b]">Add supplier</h3>
            <label className="block text-sm">Supplier code<input name="supplier_code" required maxLength={50} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Supplier name<input name="supplier_name" required maxLength={200} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Contact person<input name="contact_person" maxLength={150} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Email<input name="email" type="email" maxLength={255} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Phone<input name="phone" maxLength={50} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Address<textarea name="address" maxLength={2000} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Tax ID<input name="tax_id" maxLength={100} className="mt-1 w-full rounded-md border p-2" /></label>
            <button type="submit" disabled={loading || submitting !== null} className="rounded-md bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{submitting === "supplier" ? "Creating supplier..." : "Create supplier"}</button>
          </form>
          <form onSubmit={onCreatePurchaseOrder} className="space-y-4 rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
            <h3 className="font-bold text-[#10294b]">Create draft purchase order</h3>
            <label className="block text-sm">PO number<input name="po_number" required maxLength={50} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Supplier<select name="supplier_id" required defaultValue="" className="mt-1 w-full rounded-md border p-2"><option value="" disabled>Select a supplier</option>{suppliers.map((supplier) => <option key={supplier.id} value={supplier.id}>{supplier.supplier_code} · {supplier.supplier_name}</option>)}</select></label>
            <label className="block text-sm">Procurement method<select name="procurement_method" required defaultValue="" className="mt-1 w-full rounded-md border p-2"><option value="">Select a configured method</option>{(policyOptions.procurement_methods ?? []).map((option) => <option key={option.value} value={option.value}>{option.label ?? option.label_en ?? option.value}</option>)}</select></label>
            <label className="block text-sm">Purchasing category<select name="purchasing_category" required defaultValue="" className="mt-1 w-full rounded-md border p-2"><option value="">Select a configured category</option>{(policyOptions.purchasing_categories ?? []).map((option) => <option key={option.value} value={option.value}>{option.label ?? option.label_en ?? option.value}</option>)}</select></label>
            <label className="block text-sm">Transaction currency<select name="currency_code" required defaultValue="" className="mt-1 w-full rounded-md border p-2"><option value="">Select a configured currency</option>{(policyOptions.currencies ?? []).map((option) => <option key={option.value} value={option.value}>{option.label ?? option.label_en ?? option.value}</option>)}</select></label>
            <label className="block text-sm">Order date<input name="order_date" type="date" required value={policyDate} onChange={(event) => onPolicyDateChange(event.target.value)} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Description<textarea name="description" maxLength={2000} className="mt-1 w-full rounded-md border p-2" /></label>
            <p className="text-xs text-slate-500">New purchase orders are created as draft. Options come from approved policy effective on the order date.</p>
            {policyLoading && <p className="text-xs text-slate-500">Loading approved policy options…</p>}
            {!policyLoading && (!(policyOptions.procurement_methods?.length) || !(policyOptions.purchasing_categories?.length) || !(policyOptions.currencies?.length)) && <p role="alert" className="text-xs text-amber-700">Procurement methods, purchasing categories and currencies must be configured and approved for this date before a purchase order can be created.</p>}
            <button type="submit" disabled={loading || submitting !== null || suppliers.length === 0 || policyLoading || !(policyOptions.procurement_methods?.length) || !(policyOptions.purchasing_categories?.length) || !(policyOptions.currencies?.length)} className="rounded-md bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">{submitting === "purchase-order" ? "Creating purchase order..." : "Create purchase order"}</button>
          </form>
        </div>
      )}
      <div className="grid gap-5 xl:grid-cols-2">
        <section className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
          <h3 className="mb-4 font-bold text-[#10294b]">Suppliers</h3>
          <div className="mb-3 grid gap-2 sm:grid-cols-2">
            <label className="text-xs text-slate-600">Search loaded suppliers
              <input aria-label="Search suppliers" value={supplierSearch} onChange={(event) => setSupplierSearch(event.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm" />
            </label>
            <label className="text-xs text-slate-600">Stored supplier state
              <select aria-label="Filter suppliers by stored state" value={supplierState} onChange={(event) => setSupplierState(event.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm">
                <option value="all">All</option><option value="active">Active</option><option value="inactive">Inactive</option>
              </select>
            </label>
          </div>
          {loading ? <p className="text-sm text-slate-500">Loading suppliers…</p> : suppliers.length === 0 ? <p className="text-sm text-slate-500">No suppliers found.</p> : visibleSuppliers.length === 0 ? <p className="text-sm text-slate-500">No suppliers match these filters.</p> : (
            <div className="overflow-x-auto"><table className="w-full text-left text-sm"><thead><tr className="border-b text-slate-500"><th className="p-2">Code</th><th className="p-2">Supplier</th><th className="p-2">Status</th></tr></thead><tbody>{visibleSuppliers.map((supplier) => <tr key={supplier.id} className="border-b last:border-0"><td className="p-2">{supplier.supplier_code}</td><td className="p-2">{supplier.supplier_name}</td><td className="p-2">{supplier.is_active ? "Active" : "Inactive"}</td></tr>)}</tbody></table></div>
          )}
          <p className="mt-2 text-xs text-slate-400">Search applies to the latest supplier rows returned by the permission-protected register.</p>
        </section>
        <section className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
          <h3 className="mb-4 font-bold text-[#10294b]">Purchase orders</h3>
          <div className="mb-3 grid gap-2 sm:grid-cols-2 xl:grid-cols-4">
            <label className="text-xs text-slate-600">Search loaded POs
              <input aria-label="Search purchase orders" value={orderSearch} onChange={(event) => setOrderSearch(event.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm" />
            </label>
            <label className="text-xs text-slate-600">Stored status
              <select aria-label="Filter purchase orders by status" value={orderState} onChange={(event) => setOrderState(event.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm">
                <option value="all">All</option><option value="draft">Draft</option><option value="submitted">Submitted</option><option value="approved">Approved</option><option value="completed">Completed</option><option value="cancelled">Cancelled</option>
              </select>
            </label>
            <label className="text-xs text-slate-600">Order date from<input aria-label="Order date from" type="date" value={dateFrom} onChange={(event) => setDateFrom(event.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm" /></label>
            <label className="text-xs text-slate-600">Order date to<input aria-label="Order date to" type="date" value={dateTo} onChange={(event) => setDateTo(event.target.value)} className="mt-1 w-full rounded-md border p-2 text-sm" /></label>
          </div>
          <p className="mb-2 text-xs text-slate-500">Filtered rows among the latest records returned (up to 500): {visibleOrders.length}. Status counts in these rows: {Object.entries(visibleStatusCounts).map(([status, count]) => `${status} ${count}`).join(" · ") || "none"}.</p>
          {loading ? <p className="text-sm text-slate-500">Loading purchase orders…</p> : purchaseOrders.length === 0 ? <p className="text-sm text-slate-500">No purchase orders found.</p> : visibleOrders.length === 0 ? <p className="text-sm text-slate-500">No purchase orders match these filters.</p> : (
            <div className="overflow-x-auto"><table className="w-full text-left text-sm"><thead><tr className="border-b text-slate-500"><th className="p-2">PO number</th><th className="p-2">Supplier</th><th className="p-2">Currency</th><th className="p-2">Method</th><th className="p-2">Category</th><th className="p-2">Date</th><th className="p-2">Stored status</th></tr></thead><tbody>{visibleOrders.map((order) => <tr key={order.id} className="border-b last:border-0"><td className="p-2">{order.po_number}</td><td className="p-2">{supplierNames.get(order.supplier_id) ?? "Supplier unavailable"}</td><td className="p-2">{order.currency_code}</td><td className="p-2">{order.procurement_method ?? "—"}</td><td className="p-2">{order.purchasing_category ?? "—"}</td><td className="p-2">{order.order_date}</td><td className="p-2">{order.status === "draft" ? "draft · not approved" : `stored value: ${order.status}`}</td></tr>)}</tbody></table></div>
          )}
          <p className="mt-2 text-xs text-slate-400">Filters only inspect the latest rows returned by the permission-protected register. Stored statuses are displayed as recorded; no transition is offered here.</p>
        </section>
      </div>
    </div>
  );
}

export default function ProcurementPanel({ canCreate, language = "EN", permissions = [] }: { canCreate: boolean; language?: string; permissions?: string[] }) {
  const [suppliers, setSuppliers] = useState<Supplier[]>([]);
  const [purchaseOrders, setPurchaseOrders] = useState<PurchaseOrder[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");
  const [success, setSuccess] = useState("");
  const [submitting, setSubmitting] = useState<"supplier" | "purchase-order" | null>(null);
  const [policyDate, setPolicyDate] = useState(() => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,"0")}-${String(d.getDate()).padStart(2,"0")}`; });
  const [policyOptions, setPolicyOptions] = useState<ProcurementPolicy>({});
  const [policyLoading, setPolicyLoading] = useState(true);

  async function loadRegister() {
    setLoading(true);
    setError("");
    try {
      const [supplierResponse, orderResponse] = await Promise.all([
        fetch("/api/procurement/suppliers", { cache: "no-store" }),
        fetch("/api/procurement/purchase-orders", { cache: "no-store" }),
      ]);
      const [supplierData, orderData] = await Promise.all([supplierResponse.json(), orderResponse.json()]);
      if (!supplierResponse.ok) throw new Error(supplierData.error || "Unable to load suppliers.");
      if (!orderResponse.ok) throw new Error(orderData.error || "Unable to load purchase orders.");
      setSuppliers(supplierData.suppliers ?? []);
      setPurchaseOrders(orderData.purchase_orders ?? []);
    } catch (loadError) {
      setError(loadError instanceof Error ? loadError.message : "Unable to load procurement records.");
    } finally {
      setLoading(false);
    }
  }

  useEffect(() => {
    const timeoutId = window.setTimeout(() => void loadRegister(), 0);
    return () => window.clearTimeout(timeoutId);
  }, []);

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

  return <div className="space-y-6"><ProcurementRegister suppliers={suppliers} purchaseOrders={purchaseOrders} loading={loading} error={error} success={success} submitting={submitting} canCreate={canCreate} policyOptions={policyOptions} policyLoading={policyLoading} policyDate={policyDate} onPolicyDateChange={changePolicyDate} onCreateSupplier={(event) => void submit(event, "/api/procurement/suppliers", "supplier")} onCreatePurchaseOrder={(event) => void submit(event, "/api/procurement/purchase-orders", "purchase-order")} />
    <PurchaseOrderWorkflowPanel orders={purchaseOrders} language={language} permissions={permissions} onChange={loadRegister} />
  </div>;
}
