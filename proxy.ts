
import { createServerClient } from "@supabase/ssr";
import { NextResponse, type NextRequest } from "next/server";
import { getPublicSupabaseConfig } from "@/src/lib/supabase-config";
import { isAuthServiceUnavailable } from "@/src/lib/auth-service-availability";

export async function proxy(request: NextRequest) {
  const pathname = request.nextUrl.pathname;
  // Liveness reveals no dependency or deployment details and must work before
  // authentication has been established.
  if (pathname === "/api/health/live") {
    return NextResponse.json({ status: "ok" }, { headers: { "Cache-Control": "no-store" } });
  }

  let response = NextResponse.next({ request });
  const { url, publishableKey } = getPublicSupabaseConfig();

  const supabase = createServerClient(
    url,
    publishableKey,
    {
      cookies: {
        getAll() {
          return request.cookies.getAll();
        },
        setAll(cookiesToSet) {
          cookiesToSet.forEach(({ name, value }) => {
            request.cookies.set(name, value);
          });

          response = NextResponse.next({ request });

          cookiesToSet.forEach(({ name, value, options }) => {
            response.cookies.set(name, value, options);
          });
        },
      },
    }
  );

  // Supabase may update or remove session cookies during claims verification.
  // Keep those updates on redirects and error responses, too.
  function withAuthCookies(result: NextResponse) {
    response.cookies.getAll().forEach(cookie => result.cookies.set(cookie));
    return result;
  }

  function authUnavailableResponse() {
    return withAuthCookies(NextResponse.json(
      { error: "Authentication service temporarily unavailable. Try again." },
      { status: 503, headers: { "Cache-Control": "no-store" } }
    ));
  }

  // /api/me and other JSON endpoints can distinguish a temporary outage from
  // missing session claims. Never allow the request through without verification.
  let claims;
  try {
    const { data, error } = await supabase.auth.getClaims();
    if (pathname.startsWith("/api/") && isAuthServiceUnavailable(error)) return authUnavailableResponse();
    claims = error ? null : data?.claims;
  } catch {
    if (pathname.startsWith("/api/")) return authUnavailableResponse();
    claims = null;
  }

  const isLoginPage = pathname === "/login";

  // A non-null response is not sufficient evidence of an authenticated user;
  // require the subject claim returned by verified JWT claims.
  const hasAuthenticatedSubject =
    typeof claims?.sub === "string" && claims.sub.trim().length > 0;

  if (!hasAuthenticatedSubject && !isLoginPage) {
    if (pathname.startsWith("/api/")) {
      return withAuthCookies(NextResponse.json(
        { error: "Authentication required." },
        { status: 401, headers: { "Cache-Control": "no-store" } }
      ));
    }
    const loginUrl = new URL("/login", request.url);
    return withAuthCookies(NextResponse.redirect(loginUrl));
  }

  if (pathname.startsWith("/api/")) {
    response.headers.set("Cache-Control", "private, no-store, max-age=0");
    response.headers.set("X-Content-Type-Options", "nosniff");
  }
  return response;
}

export const config = {
  matcher: [
    "/((?!_next/static|_next/image|favicon.ico|.*\\.(?:svg|png|jpg|jpeg|gif|webp)$).*)",
  ],
};
