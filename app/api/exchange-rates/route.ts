import { registryPage, registrySearch, registryMeta,registryDate } from "@/src/lib/operational-registry";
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

export async function GET(request?: Request) {
  try {
    if (!(await canViewRates())) {
      return NextResponse.json(
        { error: "You do not have permission to view exchange rates." },
        { status: 403 }
      );
    }

    const paging=registryPage(request);
    if(!paging)return NextResponse.json({error:"Invalid page."},{status:400});
    const supabase=await createClient();
    let rates=supabase.from("exchange_rates")
      .select("id, currency_code, target_currency_code, rate_to_iqd::text, conversion_rate::text, rate_type, source, effective_date, created_by, created_at",{count:"exact"})
      .order("effective_date",{ascending:false}).order("created_at",{ascending:false}).order("id",{ascending:true});
    const currency=paging.params.get("currency"),from=paging.params.get("from"),to=paging.params.get("to"),search=registrySearch(paging.params);
    if((currency&&currency!=="all"&&!/^[A-Z]{3}$/.test(currency))||!registryDate(from)||!registryDate(to)||(from&&to&&from>to))return NextResponse.json({error:"Invalid registry filters."},{status:400});
    if(currency&&currency!=="all")rates=rates.or(`currency_code.eq.${currency},target_currency_code.eq.${currency}`);
    if(from)rates=rates.gte("effective_date",from);
    if(to)rates=rates.lte("effective_date",to);
    if(search){let terms=`currency_code.ilike.%${search}%,target_currency_code.ilike.%${search}%,rate_type.ilike.%${search}%,source.ilike.%${search}%`;if(/^\d{1,16}(?:\.\d{1,12})?$/.test(search))terms+=`,conversion_rate.eq.${search},rate_to_iqd.eq.${search}`;if(/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(search))terms+=`,id.eq.${search},created_by.eq.${search}`;rates=rates.or(terms);}
    const [currencyResult,rateResult]=await Promise.all([
      supabase.from("currencies").select("currency_code, currency_name").order("currency_code",{ascending:true}),
      rates.range(paging.offset,paging.end),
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
      pagination:registryMeta(paging.page,rateResult.count,(rateResult.data??[]).length),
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
