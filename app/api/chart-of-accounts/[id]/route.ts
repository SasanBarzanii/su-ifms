
import { NextRequest, NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";

type RouteContext = {
  params: Promise<{ id: string }>;
};

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export async function GET(
  request: NextRequest,
  context: RouteContext
) {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to view accounts." },
        { status: 403 }
      );
    }

    const { id } = await context.params;

    if (!UUID_REGEX.test(id)) {
      return NextResponse.json(
        { error: "Invalid account ID." },
        { status: 400 }
      );
    }

    const childPage = Number(request.nextUrl.searchParams.get("child_page") ?? "1");
    const childPageSize = 50;
    if (!Number.isSafeInteger(childPage) || childPage < 1 || childPage > 10_000) {
      return NextResponse.json({ error: "Invalid account pagination." }, { status: 400 });
    }
    const childOffset = (childPage - 1) * childPageSize;
    const supabase = await createClient();

    const { data: account, error: accountError } = await supabase
      .from("chart_of_accounts")
      .select(`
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
        created_by,
        created_at,
        updated_at
      `)
      .eq("id", id)
      .maybeSingle();

    if (accountError) {
      console.error("Account details query error:");

      return NextResponse.json(
        { error: "Unable to retrieve account details." },
        { status: 500 }
      );
    }

    if (!account) {
      return NextResponse.json(
        { error: "Account not found." },
        { status: 404 }
      );
    }

    let parent = null;

    if (account.parent_id) {
      const { data: parentData, error: parentError } = await supabase
        .from("chart_of_accounts")
        .select("id, account_code, account_name, account_type")
        .eq("id", account.parent_id)
        .maybeSingle();

      if (parentError) {
        console.error("Parent account query error:");

        return NextResponse.json(
          { error: "Unable to retrieve parent account." },
          { status: 500 }
        );
      }

      parent = parentData;
    }

    const { data: children, error: childrenError, count: childCount } = await supabase
      .from("chart_of_accounts")
      .select(`
        id,
        account_code,
        account_name,
        account_name_ku,
        account_name_ar,
        account_type,
        normal_balance,
        is_postable,
        is_active
      `, { count: "exact" })
      .eq("parent_id", id)
      .order("account_code", { ascending: true })
      .order("id", { ascending: true })
      .range(childOffset, childOffset + childPageSize - 1);

    if (childrenError) {
      console.error("Child accounts query error:");

      return NextResponse.json(
        { error: "Unable to retrieve child accounts." },
        { status: 500 }
      );
    }

    let auditHistory = null;

    const canViewAudit = await requirePermission("audit", "view");

    if (canViewAudit) {
      const { data: auditData, error: auditError } = await supabase
        .rpc("audit_record_snapshots", { p_kind: "account", p_record_id: id });

      if (auditError?.code === "42501") return NextResponse.json({ error: "You do not have permission to view account audit history." }, { status: 403 });
      if (auditError) {
        console.error("Account audit history query error:");

        return NextResponse.json(
          { error: "Unable to retrieve account audit history." },
          { status: 500 }
        );
      }

      auditHistory = auditData ?? [];
    }

    return NextResponse.json({
      success: true,
      account,
      parent,
      children: children ?? [],
      child_count: childCount ?? 0,
      child_page: childPage,
      child_page_size: childPageSize,
      child_has_more: childOffset + (children?.length ?? 0) < (childCount ?? 0),
      audit_history: auditHistory,
      audit_history_available: canViewAudit,
    });
  } catch {
    console.error("Account details API error:");

    return NextResponse.json(
      { error: "Unable to load account details." },
      { status: 500 }
    );
  }
}

export async function DELETE(
  _request: NextRequest,
  context: RouteContext
) {
  try {
    const allowed = await requirePermission("accounting", "delete");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to delete accounts." },
        { status: 403 }
      );
    }

    const { id } = await context.params;

    if (!UUID_REGEX.test(id)) {
      return NextResponse.json(
        { error: "Invalid account ID." },
        { status: 400 }
      );
    }

    const supabase = await createClient();

    const { data: account, error: accountError } = await supabase
      .from("chart_of_accounts")
      .select("id, account_code, account_name")
      .eq("id", id)
      .maybeSingle();

    if (accountError) {
      console.error("Account lookup before deletion failed:");

      return NextResponse.json(
        { error: "Unable to verify the account before deletion." },
        { status: 500 }
      );
    }

    if (!account) {
      return NextResponse.json(
        { error: "Account not found." },
        { status: 404 }
      );
    }

    const { count: childCount, error: childError } = await supabase
      .from("chart_of_accounts")
      .select("id", { count: "exact", head: true })
      .eq("parent_id", id);

    if (childError) {
      console.error("Child account check failed:");

      return NextResponse.json(
        { error: "Unable to check child accounts." },
        { status: 500 }
      );
    }

    if ((childCount ?? 0) > 0) {
      return NextResponse.json(
        {
          error:
            "This account cannot be deleted because it has child accounts.",
        },
        { status: 409 }
      );
    }

    const { count: journalLineCount, error: journalError } = await supabase
      .from("journal_entry_lines")
      .select("id", { count: "exact", head: true })
      .eq("account_id", id);

    if (journalError) {
      console.error("Journal entry usage check failed:");

      return NextResponse.json(
        { error: "Unable to check journal entry usage." },
        { status: 500 }
      );
    }

    if ((journalLineCount ?? 0) > 0) {
      return NextResponse.json(
        {
          error:
            "This account cannot be deleted because it is used in journal entries.",
        },
        { status: 409 }
      );
    }

    const { error: deleteError } = await supabase
      .from("chart_of_accounts")
      .delete()
      .eq("id", id);

    if (deleteError) {
      console.error("Account deletion failed:");

      return NextResponse.json(
        {
          error:
            "Account deletion failed. It may be protected by existing financial records.",
        },
        { status: 409 }
      );
    }

    return NextResponse.json({
      success: true,
      message: `Account ${account.account_code} - ${account.account_name} was deleted successfully.`,
    });
  } catch {
    console.error("Account deletion API error:");

    return NextResponse.json(
      { error: "Unable to delete the account." },
      { status: 500 }
    );
  }
}
