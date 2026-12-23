import { registryPage, registrySearch, registryMeta,registryDate } from "@/src/lib/operational-registry";
import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { validatePurchaseOrderInsert } from "@/src/lib/procurement-validation";

export async function GET(request?: Request) {
  try {
    if (!(await requirePermission("procurement", "view"))) {
      return NextResponse.json({ error: "You do not have permission to view purchase orders." }, { status: 403 });
    }
    const paging = registryPage(request);
    if (!paging) return NextResponse.json({error:"Invalid page."},{status:400});
    const search = registrySearch(paging.params);
    const supabase = await createClient();
    let query = supabase
      .from("purchase_orders")
      .select("id, po_number, supplier_id, order_date, currency_code, procurement_method, purchasing_category, status, description, created_at, updated_at, suppliers(supplier_code,supplier_name)", {count:"exact"})
      .order("order_date", { ascending: false })
      .order("po_number", { ascending: true })
       .order("id", { ascending: true });
    const status=paging.params.get("status"),from=paging.params.get("from"),to=paging.params.get("to"),supplier=paging.params.get("supplier_id"),currency=paging.params.get("currency");
    if((status&&status!=="all"&&!["draft","submitted","approved","completed","cancelled","eligible"].includes(status))||(supplier&&!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(supplier))||(currency&&!/^[A-Z]{3}$/.test(currency))||!registryDate(from)||!registryDate(to)||(from&&to&&from>to))return NextResponse.json({error:"Invalid registry filters."},{status:400});
    if(status==="eligible")query=query.in("status",["approved","completed"]);else if(status&&status!=="all") query=query.eq("status",status);
    if(currency)query=query.eq("currency_code",currency);
    if(supplier) query=query.eq("supplier_id",supplier);
    if(from) query=query.gte("order_date",from);
    if(to) query=query.lte("order_date",to);
    if(search) query=query.or(`po_number.ilike.%${search}%,description.ilike.%${search}%,currency_code.ilike.%${search}%`);
    const {data,error,count}=await query.range(paging.offset,paging.end);
    if (error) {
      console.error("Purchase order list query failed.");
      return NextResponse.json({ error: "Unable to retrieve purchase orders." }, { status: 500 });
    }
    return NextResponse.json({ success: true, purchase_orders: data ?? [], pagination:registryMeta(paging.page,count,(data??[]).length) });
  } catch {
    return NextResponse.json({ error: "Unable to load purchase orders." }, { status: 500 });
  }
}

export async function POST(request: Request) {
  try {
    if (!(await requirePermission("procurement", "create"))) {
      return NextResponse.json({ error: "You do not have permission to create purchase orders." }, { status: 403 });
    }
    let body: unknown;
    try {
      body = await request.json();
    } catch {
      return NextResponse.json({ error: "Invalid request body." }, { status: 400 });
    }
    const validation = validatePurchaseOrderInsert(body);
    if (!validation.data) {
      return NextResponse.json({ error: validation.error ?? "Invalid purchase order information." }, { status: 400 });
    }
    const supabase = await createClient();
    // Omit status so the Phase 5A database default creates the PO as draft.
    const { data, error } = await supabase
      .from("purchase_orders")
      .insert(validation.data)
      .select("id, po_number, supplier_id, order_date, currency_code, procurement_method, purchasing_category, status, description, created_at, updated_at")
      .single();
    if (error) {
      if (error.code === "42501") {
        return NextResponse.json({ error: "The selected procurement method, category or currency is not allowed by the approved policy effective on the order date." }, { status: 400 });
      }
      if (error.code === "23505") {
        return NextResponse.json({ error: "A purchase order with this number already exists." }, { status: 409 });
      }
      if (error.code === "23503") {
        return NextResponse.json({ error: "The selected supplier or currency is unavailable." }, { status: 400 });
      }
      console.error("Purchase order creation failed.");
      return NextResponse.json({ error: "Unable to create the purchase order." }, { status: 400 });
    }
    return NextResponse.json({ success: true, purchase_order: data }, { status: 201 });
  } catch {
    return NextResponse.json({ error: "Unable to create the purchase order." }, { status: 500 });
  }
}
