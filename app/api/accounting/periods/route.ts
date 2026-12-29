import { NextResponse } from "next/server";
import { createClient } from "@/src/lib/supabase-server";
import { requirePermission } from "@/src/lib/authorization";
import { registryPage, registryMeta, registrySearch } from "@/src/lib/operational-registry";
import { isIsoDate } from "@/src/lib/journal-entry-validation";

const PERIOD_TYPES = ["monthly", "quarterly", "annual"] as const;
const PERIOD_CREATE_FIELDS = new Set([
  "period_name",
  "financial_year",
  "period_type",
  "start_date",
  "end_date",
]);

type PeriodType = (typeof PERIOD_TYPES)[number];

type PeriodCreateData = {
  period_name: string;
  financial_year: number;
  period_type: PeriodType;
  start_date: string;
  end_date: string;
};

type PeriodCreateValidation =
  | { data: PeriodCreateData; error?: undefined }
  | { data?: undefined; error: string };

function isPeriodType(value: unknown): value is PeriodType {
  return PERIOD_TYPES.some((periodType) => periodType === value);
}

function validatePeriodCreateBody(body: unknown): PeriodCreateValidation {
  if (!body || typeof body !== "object" || Array.isArray(body)) {
    return { error: "Invalid accounting period request body." };
  }

  const input = body as Record<string, unknown>;

  if (Object.keys(input).some((key) => !PERIOD_CREATE_FIELDS.has(key))) {
    return { error: "Unsupported accounting period field." };
  }

  const periodName =
    typeof input.period_name === "string" ? input.period_name.trim() : "";

  if (!periodName || periodName.length > 100) {
    return { error: "A period name of 1 to 100 characters is required." };
  }

  if (
    typeof input.financial_year !== "number" ||
    !Number.isInteger(input.financial_year) ||
    input.financial_year < 1 ||
    input.financial_year > 9999
  ) {
    return { error: "A valid financial year is required." };
  }

  if (
    !isPeriodType(input.period_type)
  ) {
    return { error: "Select a valid accounting period type." };
  }

  if (typeof input.start_date !== "string" || !isIsoDate(input.start_date)) {
    return { error: "A valid period start date is required." };
  }

  if (typeof input.end_date !== "string" || !isIsoDate(input.end_date)) {
    return { error: "A valid period end date is required." };
  }

  if (input.end_date < input.start_date) {
    return { error: "The end date must not precede the start date." };
  }

  return {
    data: {
      period_name: periodName,
      financial_year: input.financial_year,
      period_type: input.period_type,
      start_date: input.start_date,
      end_date: input.end_date,
    },
  };
}

export async function GET(request: Request) {
  try {
    const allowed = await requirePermission("accounting", "view");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to view accounting periods." },
        { status: 403 }
      );
    }

    const paging = registryPage(request);
    const financialYear = paging?.params.get("financial_year")?.trim();
    const status = paging?.params.get("status");
    if (!paging || (financialYear && !/^[\p{L}\p{N}\p{M}][\p{L}\p{N}\p{M} _/-]{0,19}$/u.test(financialYear)) ||
        (status && !["open", "closed", "locked"].includes(status))) {
      return NextResponse.json({ error: "Invalid accounting period filter or page." }, { status: 400 });
    }
    const search = registrySearch(paging.params);
    const supabase = await createClient();
    let query = supabase
      .from("accounting_periods")
      .select("id, period_name, financial_year, start_date, end_date, status", { count: "exact" })
      .order("start_date", { ascending: false })
      .order("id", { ascending: true })
      .range(paging.offset, paging.end);
    if (financialYear) query = query.eq("financial_year", financialYear);
    if (status) query = query.eq("status", status);
    if (search) query = query.ilike("period_name", `%${search}%`);
    const { data, error, count } = await query;

    if (error || count == null) {
      console.error("Accounting periods database error:");

      return NextResponse.json(
        { error: "Unable to retrieve accounting periods." },
        { status: 500 }
      );
    }

    return NextResponse.json({
      success: true,
      periods: data ?? [],
      pagination: registryMeta(paging.page, count, data?.length ?? 0),
    }, { headers: { "Cache-Control": "private, no-store" } });
  } catch {
    console.error("Accounting periods API error:");

    return NextResponse.json(
      { error: "Unable to access accounting periods." },
      { status: 500 }
    );
  }
}

export async function POST(request: Request) {
  try {
    const allowed = await requirePermission("accounting", "create");

    if (!allowed) {
      return NextResponse.json(
        { error: "You do not have permission to create accounting periods." },
        { status: 403 }
      );
    }

    let body: unknown;

    try {
      body = await request.json();
    } catch {
      return NextResponse.json(
        { error: "Invalid accounting period request body." },
        { status: 400 }
      );
    }

    const validation = validatePeriodCreateBody(body);

    if (!validation.data) {
      return NextResponse.json(
        { error: validation.error },
        { status: 400 }
      );
    }

    const supabase = await createClient();
    const { error } = await supabase
      .from("accounting_periods")
      .insert(validation.data);

    if (error) {
      console.error("Accounting period creation database error:");

      if (error.code === "23505") {
        return NextResponse.json(
          {
            error:
              "A period with this name and financial year already exists.",
          },
          { status: 409 }
        );
      }

      if (error.code === "23P01") {
        return NextResponse.json(
          { error: "Accounting periods cannot overlap." },
          { status: 409 }
        );
      }

      if (error.code?.startsWith("23")) {
        return NextResponse.json(
          {
            error:
              "Unable to create accounting period. Check the supplied details.",
          },
          { status: 400 }
        );
      }

      return NextResponse.json(
        { error: "Unable to create accounting period." },
        { status: 500 }
      );
    }

    return NextResponse.json(
      {
        success: true,
        message: "Accounting period created as open.",
      },
      { status: 201 }
    );
  } catch {
    console.error("Accounting period creation API error:");

    return NextResponse.json(
      { error: "Unable to create accounting period." },
      { status: 500 }
    );
  }
}
