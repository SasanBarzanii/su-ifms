
import { NextResponse } from "next/server";
import { getUserAuthorization } from "@/src/lib/authorization";

const headers = { "Cache-Control": "private, no-store" };

export async function GET() {
  try {
    const authorization = await getUserAuthorization();

    if (!authorization) {
      return NextResponse.json(
        { error: "Unauthorized" },
        { status: 401, headers }
      );
    }

    return NextResponse.json(authorization, { headers });
  } catch {
    console.error("User authorization API error:");

    return NextResponse.json(
      { error: "Unable to load user authorization." },
      { status: 503, headers }
    );
  }
}
