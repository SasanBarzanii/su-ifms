import { NextResponse } from "next/server";
import { requirePermission } from "@/src/lib/authorization";
import { createClient } from "@/src/lib/supabase-server";
import { validateExchangeRateInsert } from "@/src/lib/exchange-rate-validation";

async function canViewRates() {
  return (
    (await requirePermission("exchange_rates", "view")) ||
    (await requirePermission("exchange_rates", "manage"))
  );
}

export async function GET() {
  try {
    if (!(await canViewRates())) {
      return NextResponse.json(
        { error: "You do not have permission to view exchange rates." },
        { status: 403 }
      );
    }

    const supabase = await createClient();
    const [currencyResult, rateResult] = await Promise.all([
      supabase
        .from("currencies")
        .select("currency_code, currency_name")
        .order("currency_code", { ascending: true }),
      supabase
        .from("exchange_rates")
        .select("id, currency_code, target_currency_code, rate_to_iqd::text, conversion_rate::text, rate_type, source, effective_date, created_by, created_at")
        .order("effective_date", { ascending: false })
        .order("created_at", { ascending: false })
        .limit(500),
    ]);

    if (currencyResult.error || rateResult.error) {
      console.error("Exchange-rate registry query failed.");
      return NextResponse.json(
        { error: "Unable to retrieve exchange-rate records." },
        { status: 500 }
      );
    }

    return NextResponse.json({
      success: true,
      currencies: currencyResult.data ?? [],
      exchange_rates: rateResult.data ?? [],
    });
  } catch {
    return NextResponse.json(
      { error: "Unable to load exchange-rate records." },
      { status: 500 }
    );
  }
}

export async function POST(request: Request) {
  try {
    if (!(await requirePermission("exchange_rates", "manage"))) {
      return NextResponse.json(
        { error: "You do not have permission to maintain exchange rates." },
        { status: 403 }
      );
    }

    let body: unknown;
    try {
      body = await request.json();
    } catch {
      return NextResponse.json(
        { error: "Invalid exchange-rate request body." },
        { status: 400 }
      );
    }

    const validation = validateExchangeRateInsert(body);
    if (!validation.data) {
      return NextResponse.json(
        { error: validation.error ?? "Invalid exchange-rate record." },
        { status: 400 }
      );
    }

    const supabase = await createClient();
    const { data, error } = await supabase
      .from("exchange_rates")
      .insert(validation.data)
      .select("id, currency_code, target_currency_code, rate_to_iqd::text, conversion_rate::text, rate_type, source, effective_date, created_at")
      .single();

    if (error) {
      if (error.code === "23503") {
        return NextResponse.json(
          { error: "The selected currency is unavailable." },
          { status: 400 }
        );
      }
      console.error("Exchange-rate record creation failed.");
      return NextResponse.json(
        { error: "Unable to record the exchange rate." },
        { status: 400 }
      );
    }

    return NextResponse.json({ success: true, exchange_rate: data }, { status: 201 });
  } catch {
    return NextResponse.json(
      { error: "Unable to record the exchange rate." },
      { status: 500 }
    );
  }
}
