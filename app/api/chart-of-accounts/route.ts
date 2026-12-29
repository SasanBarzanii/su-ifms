
import { NextRequest, NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import {
  validateAccountChildTransitions,
  validateAccountNormalBalance,
  validateAccountParent,
  type LifecycleAccount,
} from "@/src/lib/chart-of-accounts-validation";

const ACCOUNT_TYPES = [
  "asset",
  "liability",
  "equity",
  "revenue",
  "expense",
] as const;

const NORMAL_BALANCES = ["debit", "credit"] as const;
const DEFAULT_PAGE_SIZE = 50;
const MAX_PAGE_SIZE = 100;
const MAX_PAGE_NUMBER = 10_000;

type AccountType = (typeof ACCOUNT_TYPES)[number];
type NormalBalance = (typeof NORMAL_BALANCES)[number];

type AccountInput = {
  account_code?: unknown;
  account_name?: unknown;
  account_name_ku?: unknown;
  account_name_ar?: unknown;
  account_type?: unknown;
  normal_balance?: unknown;
  parent_id?: unknown;
  description?: unknown;
  is_postable?: unknown;
  is_active?: unknown;
};

function validateAccountInput(
  body: AccountInput,
  partial = false
): { data?: Record<string, unknown>; error?: string } {
  const allowedFields = [
    "account_code",
    "account_name",
    "account_name_ku",
    "account_name_ar",
    "account_type",
    "normal_balance",
    "parent_id",
    "description",
    "is_postable",
    "is_active",
  ];

  for (const key of Object.keys(body)) {
    if (!allowedFields.includes(key)) {
      return { error: `Unsupported account field: ${key}` };
    }
  }

  const data: Record<string, unknown> = {};

  if (!partial || "account_code" in body) {
    if (
      typeof body.account_code !== "string" ||
      !body.account_code.trim() ||
      body.account_code.trim().length > 50
    ) {
      return { error: "A valid account code is required (maximum 50 characters)." };
    }
    data.account_code = body.account_code.trim();
  }

  if (!partial || "account_name" in body) {
    if (
      typeof body.account_name !== "string" ||
      !body.account_name.trim() ||
      body.account_name.trim().length > 200
    ) {
      return { error: "A valid account name is required (maximum 200 characters)." };
    }
    data.account_name = body.account_name.trim();
  }

  for (const field of ["account_name_ku", "account_name_ar"] as const) {
    if (field in body) {
      const value = body[field];

      if (
        value !== null &&
        (typeof value !== "string" || value.length > 200)
      ) {
        return { error: `${field} must be text or null, with a maximum of 200 characters.` };
      }

      data[field] = typeof value === "string" ? value.trim() || null : null;
    }
  }

  if (!partial || "account_type" in body) {
    if (
      typeof body.account_type !== "string" ||
      !ACCOUNT_TYPES.includes(body.account_type as AccountType)
    ) {
      return { error: "Select a valid account type." };
    }
    data.account_type = body.account_type;
  }

  if (!partial || "normal_balance" in body) {
    if (
      typeof body.normal_balance !== "string" ||
      !NORMAL_BALANCES.includes(body.normal_balance as NormalBalance)
    ) {
      return { error: "Select a valid normal balance." };
    }
    data.normal_balance = body.normal_balance;
  }

  if ("parent_id" in body || !partial) {
    const value = body.parent_id ?? null;

    if (
      value !== null &&
      (typeof value !== "string" ||
        !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value))
    ) {
      return { error: "The selected parent account is invalid." };
    }

    data.parent_id = value === null ? null : value.toLowerCase();
  }

  if ("description" in body || !partial) {
    const value = body.description ?? null;

    if (
      value !== null &&
      (typeof value !== "string" || value.length > 2000)
    ) {
      return { error: "Description must be text or null, with a maximum of 2000 characters." };
    }

    data.description = typeof value === "string" ? value.trim() || null : null;
  }

  for (const field of ["is_postable", "is_active"] as const) {
    if (field in body) {
      if (typeof body[field] !== "boolean") {
        return { error: `${field} must be true or false.` };
      }
      data[field] = body[field];
    }
  }

  if (!partial) {
    data.is_postable =
      typeof body.is_postable === "boolean" ? body.is_postable : true;

    data.is_active =
      typeof body.is_active === "boolean" ? body.is_active : true;
  }

  return { data };
}

async function readBody(request: NextRequest): Promise<AccountInput | null> {
  try {
    const body: unknown = await request.json();

    if (!body || typeof body !== "object" || Array.isArray(body)) {
      return null;
    }

    return body as AccountInput;
  } catch {
    return null;
  }
}

// Only the proposed parent path is needed to preflight hierarchy validity.
async function loadParentPath(
  supabase: Awaited<ReturnType<typeof createClient>>,
  parentId: string | null,
): Promise<LifecycleAccount[]> {
  const path: LifecycleAccount[] = [];
  const visited = new Set<string>();
  let currentId = parentId?.toLowerCase() ?? null;

  while (currentId && !visited.has(currentId)) {
    if (path.length >= 1_000) throw new Error("Account hierarchy depth exceeds preflight limit.");
    visited.add(currentId);
    const { data, error } = await supabase
      .from("chart_of_accounts")
      .select("id, account_type, normal_balance, parent_id, is_postable, is_active")
      .eq("id", currentId)
      .maybeSingle();

    if (error) throw new Error("Unable to validate the account hierarchy.");
    if (!data) {
      if (path.length > 0) throw new Error("Unable to validate the account hierarchy.");
      break;
    }
    path.push(data as LifecycleAccount);
    currentId = data.parent_id?.toLowerCase() ?? null;
  }

  return path;
}

// GET: List and filter accounts.
export async function GET(request: NextRequest) {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to view accounts." },
        { status: 403 }
      );
    }

    const params = request.nextUrl.searchParams;

    const search = (params.get("q") ?? "")
      .trim()
      .replace(/[\\,%()_]/g, " ")
      .slice(0, 100);

    const type = params.get("type");
    const status = params.get("status");
    const scope = params.get("scope");
    const excludedParentId = params.get("exclude_id");

    if (scope !== null && scope !== "summary" && scope !== "parents") {
      return NextResponse.json({ error: "Invalid account query scope." }, { status: 400 });
    }
    if (excludedParentId !== null && (scope !== "parents" || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(excludedParentId))) {
      return NextResponse.json({ error: "Invalid account ID." }, { status: 400 });
    }
    if (type && !ACCOUNT_TYPES.includes(type as AccountType)) {
      return NextResponse.json({ error: "Invalid account type filter." }, { status: 400 });
    }
    if (status && status !== "active" && status !== "inactive") {
      return NextResponse.json({ error: "Invalid account status filter." }, { status: 400 });
    }

    const pageValue = params.get("page");
    const pageSizeValue = params.get("page_size");
    const page = pageValue === null ? 1 : Number(pageValue);
    const pageSize = pageSizeValue === null ? DEFAULT_PAGE_SIZE : Number(pageSizeValue);
    if (
      !Number.isSafeInteger(page) || page < 1 || page > MAX_PAGE_NUMBER ||
      !Number.isSafeInteger(pageSize) || pageSize < 1 || pageSize > MAX_PAGE_SIZE
    ) {
      return NextResponse.json({ error: "Invalid account pagination." }, { status: 400 });
    }

    const supabase = await createClient();

    const columns = `
        id,
        account_code,
        account_name,
        account_name_ku,
        account_name_ar,
        account_type,
        normal_balance,
        parent_id,
        description,
        is_postable,
        is_active,
        created_at,
        updated_at
      `;

    if (scope === "summary") {
      const [active, inactive, postable] = await Promise.all([
        supabase.from("chart_of_accounts").select("id", { count: "exact", head: true }).eq("is_active", true),
        supabase.from("chart_of_accounts").select("id", { count: "exact", head: true }).eq("is_active", false),
        supabase.from("chart_of_accounts").select("id", { count: "exact", head: true }).eq("is_active", true).eq("is_postable", true),
      ]);
      if (active.error || inactive.error || postable.error) {
        console.error("Chart of Accounts summary query failed:");
        return NextResponse.json({ error: "Unable to retrieve account totals." }, { status: 500 });
      }
      return NextResponse.json({
        success: true,
        summary: {
          active: active.count ?? 0,
          inactive: inactive.count ?? 0,
          postable: postable.count ?? 0,
        },
      });
    }

    let query = supabase
      .from("chart_of_accounts")
      .select(columns, { count: "exact" });

    if (scope === "parents") {
      query = query.eq("is_active", true).eq("is_postable", false);
      if (excludedParentId !== null) query = query.neq("id", excludedParentId.toLowerCase());
    }

    if (search) {
      query = query.or(
        `account_code.ilike.%${search}%,account_name.ilike.%${search}%` +
        (scope === "parents" ? `,account_name_ku.ilike.%${search}%,account_name_ar.ilike.%${search}%` : "")
      );
    }

    if (type && ACCOUNT_TYPES.includes(type as AccountType)) {
      query = query.eq("account_type", type);
    }

    if (status === "active") {
      query = query.eq("is_active", true);
    } else if (status === "inactive") {
      query = query.eq("is_active", false);
    }

    const offset = (page - 1) * pageSize;
    const { data, error, count } = await query
      .order("account_code", { ascending: true })
      .order("id", { ascending: true })
      .range(offset, offset + pageSize - 1);

    if (error) {
      console.error("Chart of Accounts GET error:");

      return NextResponse.json(
        { error: "Unable to retrieve accounts." },
        { status: 500 }
      );
    }

    // Self-referencing PostgREST embeddings may resolve to an inverse relationship.
    // Fetch only the distinct parent IDs on this bounded page, with the same
    // authenticated client and its existing account read policy.
    let accounts = data ?? [];
    if (scope !== "parents") {
      const parentIds = [...new Set(accounts.flatMap(account => account.parent_id ? [account.parent_id as string] : []))];
      if (parentIds.length > 0) {
        const { data: parents, error: parentError } = await supabase.from("chart_of_accounts")
          .select("id,account_code,account_name,account_name_ku,account_name_ar,account_type,is_postable,is_active")
          .in("id", parentIds);
        if (parentError) {
          console.error("Chart of Accounts parent label query failed:");
          return NextResponse.json({ error: "Unable to retrieve accounts." }, { status: 500 });
        }
        const parentsById = new Map((parents ?? []).map(parent => [parent.id, parent]));
        accounts = accounts.map(account => ({ ...account, parent: parentsById.get(account.parent_id) ?? null }));
      } else {
        accounts = accounts.map(account => ({ ...account, parent: null }));
      }
    }

    const totalCount = count ?? 0;
    return NextResponse.json({
      success: true,
      count: totalCount,
      page,
      pageSize,
      hasMore: offset + (data?.length ?? 0) < totalCount,
      accounts,
    });
  } catch {
    console.error("Chart of Accounts GET API error:");

    return NextResponse.json(
      { error: "Unable to load accounts." },
      { status: 500 }
    );
  }
}

// POST: Create an account.
export async function POST(request: NextRequest) {
  try {
    const allowed = await requirePermission("accounting", "create");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to create accounts." },
        { status: 403 }
      );
    }

    const body = await readBody(request);

    if (!body) {
      return NextResponse.json(
        { error: "Invalid request body." },
        { status: 400 }
      );
    }

    const validation = validateAccountInput(body);

    if (validation.error || !validation.data) {
      return NextResponse.json(
        { error: validation.error ?? "Invalid account information." },
        { status: 400 }
      );
    }

    const supabase = await createClient();
    const accountType = validation.data.account_type as string;
    const normalBalance = validation.data.normal_balance as string;
    const normalBalanceError = validateAccountNormalBalance(
      accountType,
      normalBalance
    );

    if (normalBalanceError) {
      return NextResponse.json(
        { error: normalBalanceError },
        { status: 400 }
      );
    }

    const parentId =
      typeof validation.data.parent_id === "string"
        ? validation.data.parent_id
        : null;
    if (parentId) {
      let accounts: LifecycleAccount[];
      try {
        accounts = await loadParentPath(supabase, parentId);
      } catch {
        return NextResponse.json(
          { error: "Unable to validate the account hierarchy." },
          { status: 500 }
        );
      }

      const lifecycleError = validateAccountParent(
        null,
        accountType,
        parentId,
        accounts
      );

      if (lifecycleError) {
        return NextResponse.json(
          { error: lifecycleError },
          { status: 400 }
        );
      }
    }

    const { data, error } = await supabase
      .from("chart_of_accounts")
      .insert(validation.data)
      .select()
      .single();

    if (error) {
      console.error("Chart of Accounts POST error:");

      return NextResponse.json(
        {
          error: error.code === "23505"
            ? "This account code already exists."
            : "Unable to create the account. Check the account details and hierarchy rules.",
        },
        { status: error.code === "23505" ? 409 : 400 }
      );
    }

    return NextResponse.json(
      { success: true, account: data },
      { status: 201 }
    );
  } catch {
    console.error("Chart of Accounts POST API error:");

    return NextResponse.json(
      { error: "Unable to create the account." },
      { status: 500 }
    );
  }
}

// PATCH: Edit an account or change its active status.
export async function PATCH(request: NextRequest) {
  try {
    const allowed = await requirePermission("accounting", "edit");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to edit accounts." },
        { status: 403 }
      );
    }

    const body = await readBody(request);

    if (
      !body ||
      typeof (body as Record<string, unknown>).id !== "string"
    ) {
      return NextResponse.json(
        { error: "A valid account ID is required." },
        { status: 400 }
      );
    }

    const id = (body as Record<string, unknown>).id as string;

    if (
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)
    ) {
      return NextResponse.json(
        { error: "Invalid account ID." },
        { status: 400 }
      );
    }

    const accountFields = { ...(body as Record<string, unknown>) };
    delete accountFields.id;

    if (Object.keys(accountFields).length === 0) {
      return NextResponse.json(
        { error: "No account changes were provided." },
        { status: 400 }
      );
    }

    const validation = validateAccountInput(accountFields, true);

    if (validation.error || !validation.data) {
      return NextResponse.json(
        { error: validation.error ?? "Invalid account information." },
        { status: 400 }
      );
    }

    const supabase = await createClient();
    const { data: existingAccount, error: existingError } = await supabase
      .from("chart_of_accounts")
      .select(
        "id, account_type, normal_balance, parent_id, is_postable, is_active"
      )
      .eq("id", id)
      .maybeSingle();

    if (existingError) {
      console.error("Existing account lookup failed:");
      return NextResponse.json(
        { error: "Unable to validate the account before updating." },
        { status: 500 }
      );
    }

    if (!existingAccount) {
      return NextResponse.json(
        { error: "Account not found." },
        { status: 404 }
      );
    }

    const mergedAccount: LifecycleAccount = {
      id,
      account_type:
        typeof validation.data.account_type === "string"
          ? validation.data.account_type
          : existingAccount.account_type,
      normal_balance:
        typeof validation.data.normal_balance === "string"
          ? validation.data.normal_balance
          : existingAccount.normal_balance,
      parent_id:
        "parent_id" in validation.data
          ? (validation.data.parent_id as string | null)
          : existingAccount.parent_id,
      is_postable:
        typeof validation.data.is_postable === "boolean"
          ? validation.data.is_postable
          : existingAccount.is_postable,
      is_active:
        typeof validation.data.is_active === "boolean"
          ? validation.data.is_active
          : existingAccount.is_active,
    };

    if (
      "account_type" in validation.data ||
      "normal_balance" in validation.data
    ) {
      const normalBalanceError = validateAccountNormalBalance(
        mergedAccount.account_type,
        mergedAccount.normal_balance
      );

      if (normalBalanceError) {
        return NextResponse.json(
          { error: normalBalanceError },
          { status: 400 }
        );
      }
    }

    let accounts: LifecycleAccount[];
    try {
      accounts = await loadParentPath(supabase, mergedAccount.parent_id);
    } catch {
      return NextResponse.json(
        { error: "Unable to validate the account hierarchy." },
        { status: 500 }
      );
    }

    const lifecycleError = validateAccountParent(
      id,
      mergedAccount.account_type,
      mergedAccount.parent_id,
      accounts
    );

    if (lifecycleError) {
      return NextResponse.json(
        { error: lifecycleError },
        { status: 400 }
      );
    }

    const parentLifecycleChanged =
      (existingAccount.is_active && !mergedAccount.is_active) ||
      (!existingAccount.is_postable && mergedAccount.is_postable) ||
      existingAccount.account_type !== mergedAccount.account_type;

    let children: Array<{ id: string; account_type: string }> = [];

    if (parentLifecycleChanged) {
      const { data: childAccounts, error: childError } = await supabase
        .from("chart_of_accounts")
        .select("id, account_type")
        .eq("parent_id", id);

      if (childError) {
        console.error(
          "Child account check before lifecycle update failed:");
        return NextResponse.json(
          { error: "Unable to check child accounts before updating." },
          { status: 500 }
        );
      }

      children = childAccounts ?? [];
    }

    const childTransitionError = validateAccountChildTransitions(
      existingAccount,
      mergedAccount,
      children
    );

    if (childTransitionError) {
      return NextResponse.json(
        { error: childTransitionError },
        { status: 409 }
      );
    }

    const { data, error } = await supabase
      .from("chart_of_accounts")
      .update(validation.data)
      .eq("id", id)
      .select()
      .maybeSingle();

    if (error) {
      if (error.code === "23514" && error.message === "posted_account_classification_locked") {
        return NextResponse.json(
          { error: "An account used in posted journals cannot change code, type, normal balance, parent or posting eligibility." },
          { status: 409 }
        );
      }

      console.error("Chart of Accounts PATCH error:");

      return NextResponse.json(
        {
          error: "Unable to update the account. Check the account details and hierarchy rules.",
        },
        { status: 400 }
      );
    }

    if (!data) {
      return NextResponse.json(
        { error: "Account not found or you do not have permission to update it." },
        { status: 404 }
      );
    }

    return NextResponse.json({
      success: true,
      account: data,
    });
  } catch {
    console.error("Chart of Accounts PATCH API error:");

    return NextResponse.json(
      { error: "Unable to update the account." },
      { status: 500 }
    );
  }
}
