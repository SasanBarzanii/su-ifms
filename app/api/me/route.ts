
import { NextResponse } from "next/server";
import { getUserAuthorization } from "@/src/lib/authorization";

export async function GET() {
  try {
    const authorization = await getUserAuthorization();

    if (!authorization) {
      return NextResponse.json(
        { error: "Unauthorized" },
        { status: 401 }
      );
    }

    return NextResponse.json(authorization);
  } catch (error) {
    console.error("User authorization API error:", error);

    return NextResponse.json(
      { error: "Unable to load user authorization." },
      { status: 500 }
    );
  }
}
