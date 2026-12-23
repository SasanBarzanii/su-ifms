import { registryPage, registrySearch, registryMeta } from "@/src/lib/operational-registry";
import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { validateSupplierInsert } from "@/src/lib/procurement-validation";

export async function GET(request?: Request) {
  try {
    if (!(await requirePermission("procurement", "view"))) {
      return NextResponse.json({ error: "You do not have permission to view suppliers." }, { status: 403 });
    }
    const paging = registryPage(request);
    if (!paging) return NextResponse.json({error:"Invalid page."},{status:400});
    const search = registrySearch(paging.params);
    const supabase = await createClient();
    let query = supabase
      .from("suppliers")
      .select("id, supplier_code, supplier_name, is_active", {count:"exact"})
      .order("supplier_name", { ascending: true })
      .order("supplier_code", { ascending: true })
       .order("id", { ascending: true });
    const state=paging.params.get("state");if(state&&!["all","active","inactive"].includes(state))return NextResponse.json({error:"Invalid registry filters."},{status:400});
    if(state==="active"||state==="inactive") query=query.eq("is_active",state==="active");
    if(search) query=query.or(`supplier_code.ilike.%${search}%,supplier_name.ilike.%${search}%`);
    const {data,error,count}=await query.range(paging.offset,paging.end);
    if (error) {
      console.error("Supplier list query failed.");
      return NextResponse.json({ error: "Unable to retrieve suppliers." }, { status: 500 });
    }
    return NextResponse.json({ success: true, suppliers: data ?? [], pagination:registryMeta(paging.page,count,(data??[]).length) });
  } catch {
    return NextResponse.json({ error: "Unable to load suppliers." }, { status: 500 });
  }
}

export async function POST(request: Request) {
  try {
    if (!(await requirePermission("procurement", "create"))) {
      return NextResponse.json({ error: "You do not have permission to create suppliers." }, { status: 403 });
    }
    let body: unknown;
    try {
      body = await request.json();
    } catch {
      return NextResponse.json({ error: "Invalid request body." }, { status: 400 });
    }
    const validation = validateSupplierInsert(body);
    if (!validation.data) {
      return NextResponse.json({ error: validation.error ?? "Invalid supplier information." }, { status: 400 });
    }
    const supabase = await createClient();
    const { data, error } = await supabase
      .from("suppliers")
      .insert(validation.data)
      .select("id, supplier_code, supplier_name, is_active")
      .single();
    if (error) {
      if (error.code === "42501") {
        return NextResponse.json({ error: "Supplier could not be created. Verify that the effective approved Procurement supplier requirements are fully configured and provide every required supplier detail." }, { status: 400 });
      }
      if (error.code === "23505") {
        return NextResponse.json({ error: "A supplier with this code already exists." }, { status: 409 });
      }
      console.error("Supplier creation failed.");
      return NextResponse.json({ error: "Unable to create the supplier." }, { status: 400 });
    }
    return NextResponse.json({ success: true, supplier: data }, { status: 201 });
  } catch {
    return NextResponse.json({ error: "Unable to create the supplier." }, { status: 500 });
  }
}
