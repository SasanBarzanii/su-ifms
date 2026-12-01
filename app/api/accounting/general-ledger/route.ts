
import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";

export async function GET() {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to view the General Ledger." },
        { status: 403 }
      );
    }

    return NextResponse.json({
      success: true,
      message: "General Ledger access granted.",
      entries: [],
    });
  } catch (error) {
    console.error("General Ledger API error:", error);

    return NextResponse.json(
      { error: "Unable to access the General Ledger." },
      { status: 500 }
    );
  }
}
