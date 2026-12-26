import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import { registryMeta, registryPage } from "@/src/lib/operational-registry";

const DATE_PATTERN = /^\d{4}-\d{2}-\d{2}$/;
const MONEY_PATTERN = /^(?:0|[1-9][0-9]{0,17})(?:\.[0-9]{1,2})?$/;

function validDate(value: unknown): value is string {
  if (typeof value !== "string" || !DATE_PATTERN.test(value)) return false;
  const date = new Date(value + "T00:00:00Z");
  return Number.isFinite(date.getTime()) && date.toISOString().slice(0, 10) === value;
}
function validMoney(value: unknown): value is string {
  return typeof value === "string" && MONEY_PATTERN.test(value);
}
function minorUnits(value: string): string {
  const [whole, fraction = ""] = value.split(".");
  return whole + (fraction + "00").slice(0, 2);
}
function compareMoney(left: string, right: string): number {
  const a = minorUnits(left);
  const b = minorUnits(right);
  return a.length === b.length ? a.localeCompare(b) : a.length - b.length;
}
function requiredText(value: unknown, max: number): value is string {
  return typeof value === "string" && value.trim().length > 0 && value.length <= max;
}
function optionalText(value: unknown, max: number): value is string | null | undefined {
  return value === undefined || value === null || typeof value === "string" && value.length <= max;
}

export async function GET(request: Request) {
  try {
    if (!(await requirePermission("assets", "view"))) {
      return NextResponse.json({ error: "You do not have permission to view fixed assets." }, { status: 403 });
    }
    const paging = registryPage(request);
    if (!paging) return NextResponse.json({ error: "Invalid page." }, { status: 400 });
    const date = paging.params.get("as_of_date") ?? new Date().toISOString().slice(0, 10);
    if (!validDate(date)) return NextResponse.json({ error: "A valid as-of date is required." }, { status: 400 });
    // Asset tags are arbitrary references, not sanitized names. Preserve punctuation,
    // including underscores, and treat the entire term literally. PostgreSQL's
    // ***= regex director disables pattern interpretation; imatch is case-insensitive.
    // Quote and escape the value separately for PostgREST's logical-filter grammar.
    const search = (paging.params.get("q") ?? "").trim();
    if (Array.from(search).length > 200 || search.includes("\0")) return NextResponse.json({ error: "Invalid asset search." }, { status: 400 });
    const supabase = await createClient();
    const literal = `"***=${search.replace(/["\\]/g, "\\$&")}"`;
    let query = supabase.rpc("list_fixed_asset_register", { p_as_of_date: date }, { count: "exact" });
    if (search) query = query.or(`asset_tag.imatch.${literal},asset_name.imatch.${literal}`);
    const { data, error, count } = await query.order("asset_tag", { ascending: true }).order("id", { ascending: true }).range(paging.offset, paging.end);
    // A missing total must never be represented as a complete register.
    if (error || count === null) {
      console.error("Fixed asset register query failed.");
      return NextResponse.json({ error: "Unable to retrieve fixed assets." }, { status: 500 });
    }
    const assets = data ?? [];
    return NextResponse.json({ success: true, as_of_date: date, assets, pagination: registryMeta(paging.page, count, assets.length) });
  } catch {
    return NextResponse.json({ error: "Unable to load fixed assets." }, { status: 500 });
  }
}

export async function POST(request: Request) {
  try {
    if (!(await requirePermission("assets", "create"))) {
      return NextResponse.json({ error: "You do not have permission to create fixed assets." }, { status: 403 });
    }
    const body = await request.json();
    const {
      asset_tag, asset_name, category, description, serial_number, acquisition_date,
      depreciation_start_date, acquisition_cost, residual_value, useful_life_months,
      currency_code, location, custodian_name, supporting_document_reference,
    } = body ?? {};

    if (!requiredText(asset_tag, 50) || !requiredText(asset_name, 200) ||
        !requiredText(category, 100) || !optionalText(description, 5000) ||
        !optionalText(serial_number, 100) || !validDate(acquisition_date) ||
        !validDate(depreciation_start_date) || depreciation_start_date < acquisition_date ||
        !validMoney(acquisition_cost) || minorUnits(acquisition_cost) === "000" ||
        !validMoney(residual_value) || compareMoney(residual_value, acquisition_cost) > 0 ||
        !Number.isInteger(useful_life_months) || useful_life_months < 1 || useful_life_months > 1200 ||
        typeof currency_code !== "string" || !/^[A-Z]{3}$/.test(currency_code) ||
        !optionalText(location, 500) || !optionalText(custodian_name, 200) || !optionalText(supporting_document_reference,500)) {
      return NextResponse.json({ error: "Enter valid asset details, dates, currency, cost, residual value, and useful life." }, { status: 400 });
    }

    const supabase = await createClient();
    const { error } = await supabase.from("fixed_assets").insert({
      asset_tag: asset_tag.trim(), asset_name: asset_name.trim(), category: category.trim(),
      description: description?.trim() || null, serial_number: serial_number?.trim() || null,
      acquisition_date, depreciation_start_date, acquisition_cost, residual_value,
      useful_life_months, currency_code, location: location?.trim() || null,
      custodian_name: custodian_name?.trim() || null, supporting_document_reference:supporting_document_reference?.trim()||null,
    });
    if (error) {
      if (error.code === "23505") return NextResponse.json({ error: "An asset with this tag already exists." }, { status: 409 });
      if (error.code === "23503" || error.code === "23514") return NextResponse.json({ error: "The asset details do not satisfy the database rules." }, { status: 400 });
      console.error("Fixed asset creation failed.");
      return NextResponse.json({ error: "Unable to create the fixed asset." }, { status: 500 });
    }
    return NextResponse.json({ success: true }, { status: 201 });
  } catch {
    return NextResponse.json({ error: "Unable to create the fixed asset." }, { status: 500 });
  }
}

export async function PATCH(request: Request) {
  try {
    if (!(await requirePermission("assets", "edit"))) {
      return NextResponse.json({ error: "You do not have permission to edit fixed assets." }, { status: 403 });
    }
    const body = await request.json();
    const { id, asset_name, category, description, serial_number, location, custodian_name } = body ?? {};
    if (typeof id !== "string" || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id) ||
        !requiredText(asset_name, 200) || !requiredText(category, 100) ||
        !optionalText(description, 5000) || !optionalText(serial_number, 100) ||
        !optionalText(location, 500) || !optionalText(custodian_name, 200)) {
      return NextResponse.json({ error: "Enter valid asset details." }, { status: 400 });
    }
    const supabase = await createClient();
    const { data, error } = await supabase.from("fixed_assets").update({
      asset_name: asset_name.trim(), category: category.trim(),
      description: description?.trim() || null, serial_number: serial_number?.trim() || null,
      location: location?.trim() || null, custodian_name: custodian_name?.trim() || null,
    }).eq("id", id.toLowerCase()).eq("status", "active").select("id").maybeSingle();
    if (error) {
      console.error("Fixed asset update failed.");
      return NextResponse.json({ error: "Unable to update the fixed asset." }, { status: 500 });
    }
    if (!data) return NextResponse.json({ error: "The active asset was not found or is not accessible." }, { status: 404 });
    return NextResponse.json({ success: true });
  } catch {
    return NextResponse.json({ error: "Unable to update the fixed asset." }, { status: 500 });
  }
}
