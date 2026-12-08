"use client";

import { useEffect, useState, type FormEvent } from "react";

type Supplier = {
  id: string;
  supplier_code: string;
  supplier_name: string;
  is_active: boolean;
};

type PurchaseOrder = {
  id: string;
  po_number: string;
  supplier_id: string;
  order_date: string;
  currency_code: "IQD" | "USD";
  status: string;
  description: string | null;
};

type ProcurementRegisterProps = {
  suppliers: Supplier[];
  purchaseOrders: PurchaseOrder[];
  loading: boolean;
  error: string;
  canCreate: boolean;
  onCreateSupplier: (event: FormEvent<HTMLFormElement>) => void;
  onCreatePurchaseOrder: (event: FormEvent<HTMLFormElement>) => void;
};

export function ProcurementRegister({
  suppliers,
  purchaseOrders,
  loading,
  error,
  canCreate,
  onCreateSupplier,
  onCreatePurchaseOrder,
}: ProcurementRegisterProps) {
  const supplierNames = new Map(suppliers.map((supplier) => [
    supplier.id,
    `${supplier.supplier_code} · ${supplier.supplier_name}`,
  ]));
  return (
    <div className="space-y-6">
      {error && <p role="alert" className="rounded-lg border border-red-200 bg-red-50 p-4 text-sm text-red-800">{error}</p>}
      {canCreate && (
        <div className="grid gap-5 xl:grid-cols-2">
          <form onSubmit={onCreateSupplier} className="space-y-4 rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
            <h3 className="font-bold text-[#10294b]">Add supplier</h3>
            <label className="block text-sm">Supplier code<input name="supplier_code" required maxLength={50} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Supplier name<input name="supplier_name" required maxLength={200} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Contact person<input name="contact_person" maxLength={150} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Email<input name="email" type="email" maxLength={255} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Phone<input name="phone" maxLength={50} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Address<textarea name="address" className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Tax ID<input name="tax_id" maxLength={100} className="mt-1 w-full rounded-md border p-2" /></label>
            <button className="rounded-md bg-[#10294b] px-4 py-2 text-sm font-semibold text-white">Create supplier</button>
          </form>
          <form onSubmit={onCreatePurchaseOrder} className="space-y-4 rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
            <h3 className="font-bold text-[#10294b]">Create draft purchase order</h3>
            <label className="block text-sm">PO number<input name="po_number" required maxLength={50} className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Supplier<select name="supplier_id" required defaultValue="" className="mt-1 w-full rounded-md border p-2"><option value="" disabled>Select a supplier</option>{suppliers.map((supplier) => <option key={supplier.id} value={supplier.id}>{supplier.supplier_code} · {supplier.supplier_name}</option>)}</select></label>
            <label className="block text-sm">Transaction currency<select name="currency_code" defaultValue="IQD" className="mt-1 w-full rounded-md border p-2"><option value="IQD">IQD · Iraqi Dinar</option><option value="USD">USD · US Dollar</option></select></label>
            <label className="block text-sm">Order date<input name="order_date" type="date" required className="mt-1 w-full rounded-md border p-2" /></label>
            <label className="block text-sm">Description<textarea name="description" className="mt-1 w-full rounded-md border p-2" /></label>
            <p className="text-xs text-slate-500">New purchase orders are created as draft.</p>
            <button disabled={suppliers.length === 0} className="rounded-md bg-[#10294b] px-4 py-2 text-sm font-semibold text-white disabled:opacity-50">Create purchase order</button>
          </form>
        </div>
      )}
      <div className="grid gap-5 xl:grid-cols-2">
        <section className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
          <h3 className="mb-4 font-bold text-[#10294b]">Suppliers</h3>
          {loading ? <p className="text-sm text-slate-500">Loading suppliers…</p> : suppliers.length === 0 ? <p className="text-sm text-slate-500">No suppliers found.</p> : (
            <div className="overflow-x-auto"><table className="w-full text-left text-sm"><thead><tr className="border-b text-slate-500"><th className="p-2">Code</th><th className="p-2">Supplier</th><th className="p-2">Status</th></tr></thead><tbody>{suppliers.map((supplier) => <tr key={supplier.id} className="border-b last:border-0"><td className="p-2">{supplier.supplier_code}</td><td className="p-2">{supplier.supplier_name}</td><td className="p-2">{supplier.is_active ? "Active" : "Inactive"}</td></tr>)}</tbody></table></div>
          )}
        </section>
        <section className="rounded-xl border border-slate-200 bg-white p-6 shadow-sm">
          <h3 className="mb-4 font-bold text-[#10294b]">Purchase orders</h3>
          {loading ? <p className="text-sm text-slate-500">Loading purchase orders…</p> : purchaseOrders.length === 0 ? <p className="text-sm text-slate-500">No purchase orders found.</p> : (
            <div className="overflow-x-auto"><table className="w-full text-left text-sm"><thead><tr className="border-b text-slate-500"><th className="p-2">PO number</th><th className="p-2">Supplier</th><th className="p-2">Currency</th><th className="p-2">Date</th><th className="p-2">Status</th></tr></thead><tbody>{purchaseOrders.map((order) => <tr key={order.id} className="border-b last:border-0"><td className="p-2">{order.po_number}</td><td className="p-2">{supplierNames.get(order.supplier_id) ?? "Supplier unavailable"}</td><td className="p-2">{order.currency_code}</td><td className="p-2">{order.order_date}</td><td className="p-2">{order.status}</td></tr>)}</tbody></table></div>
          )}
        </section>
      </div>
    </div>
  );
}

export default function ProcurementPanel({ canCreate }: { canCreate: boolean }) {
  const [suppliers, setSuppliers] = useState<Supplier[]>([]);
  const [purchaseOrders, setPurchaseOrders] = useState<PurchaseOrder[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState("");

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

  async function submit(event: FormEvent<HTMLFormElement>, endpoint: string) {
    event.preventDefault();
    setError("");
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
      await loadRegister();
    } catch (submitError) {
      setError(submitError instanceof Error ? submitError.message : "Unable to create record.");
    }
  }

  return <ProcurementRegister suppliers={suppliers} purchaseOrders={purchaseOrders} loading={loading} error={error} canCreate={canCreate} onCreateSupplier={(event) => void submit(event, "/api/procurement/suppliers")} onCreatePurchaseOrder={(event) => void submit(event, "/api/procurement/purchase-orders")} />;
}
