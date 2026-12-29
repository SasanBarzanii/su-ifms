import { AuthApiError, AuthInvalidCredentialsError, AuthRetryableFetchError, AuthUnknownError, createClient } from "@supabase/supabase-js";
import { describe, expect, it, vi } from "vitest";
import { classifyLoginFailure, verifyLoginSession, loginFailureCopy } from "./login-feedback";

describe("Sign-in error feedback", () => {
  it.each([
    new AuthRetryableFetchError("Synthetic upstream failure", 503),
    new AuthRetryableFetchError("Synthetic network failure", 0),
    new AuthUnknownError("Synthetic malformed upstream response", null),
    new AuthApiError("Synthetic service failure", 500, "unexpected_failure"),
    new AuthApiError("Synthetic timeout", 408, "request_timeout"),
    new AuthApiError("Synthetic throttle", 429, "over_request_rate_limit"),
    new AuthApiError("Synthetic verification outage", 504, "invalid_credentials"),
    new AuthApiError("Synthetic hook timeout", 400, "hook_timeout"),
    new TypeError("Synthetic failed fetch"),
  ])("reports connection or service disruption rather than bad credentials (%s)", error => {
    expect(classifyLoginFailure(error)).toBe("connection");
  });

  it.each([
    new AuthApiError("Synthetic bad password", 400, "invalid_credentials"),
    new AuthApiError("Synthetic absent account", 404, "user_not_found"),
    new AuthApiError("Synthetic disabled account", 403, "user_banned"),
    new AuthApiError("Synthetic email pending", 400, "email_not_confirmed"),
    new AuthApiError("Synthetic unauthorized email", 403, "email_address_not_authorized"),
    new AuthInvalidCredentialsError("Synthetic invalid credentials"),
  ])("uses the same credential feedback for account-specific denials (%s)", error => {
    expect(classifyLoginFailure(error)).toBe("invalid");
  });

  it.each([
    new AuthApiError("Synthetic details that must not be displayed", 401, undefined),
    new AuthApiError("Synthetic configuration mismatch", 400, "provider_disabled"),
    new Error("Synthetic unexpected error"),
    undefined,
  ])("does not assume unfamiliar failures are bad credentials (%s)", error => {
    expect(classifyLoginFailure(error)).toBe("rejected");
  });

  // Exercise the actual installed Auth SDK's password-sign-in response parser
  // using a synthetic fetch implementation; no live service or records are accessed.
  it.each([
    [503, "unexpected_failure", "connection"],
    [400, "invalid_credentials", "invalid"],
    [403, "user_banned", "invalid"],
    [429, "over_request_rate_limit", "connection"],
    [400, "provider_disabled", "rejected"],
  ] as const)("handles a password sign-in HTTP %i response (%s)", async (status, code, expected) => {
    const fetch = vi.fn(async () => new Response(JSON.stringify({ code, message: "Synthetic provider details" }), {
      status,
      headers: { "content-type": "application/json", "x-supabase-api-version": "2024-01-01" },
    }));
    const client = createClient("https://login-fixture.invalid", "synthetic-public-fixture", {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
      global: { fetch },
    });
    const result = await client.auth.signInWithPassword({ email: "login-fixture@example.invalid", password: "synthetic-test-password" });
    expect(fetch).toHaveBeenCalled();
    expect(result.data.user).toBeNull();
    expect(result.data.session).toBeNull();
    expect(classifyLoginFailure(result.error)).toBe(expected);
  });

  it.each(["EN", "KU", "AR"] as const)("has distinct, localized actionable feedback in %s", language => {
    const copy = loginFailureCopy[language];
    expect(Object.keys(copy).sort()).toEqual(["connection", "invalid", "rejected"]);
    expect(new Set(Object.values(copy)).size).toBe(3);
    expect(Object.values(copy).every(message => message.length > 40)).toBe(true);
    if (language !== "EN") {
      expect(Object.values(copy).every(message => !/[a-zA-Z]/.test(message))).toBe(true);
    }
  });
});


describe("Cookie-backed sign-in confirmation", () => {
  it.each([[200,{userId:"synthetic-user",permissions:[]},null],[200,{userId:"other",permissions:[]},"rejected"],[401,{},"rejected"],[503,{},"connection"],[200,{},"rejected"]] as const)("checks the actual authenticated account (%i)",async(status,payload,expected)=>{
    vi.stubGlobal("fetch",vi.fn(async()=>new Response(JSON.stringify(payload),{status})));
    try {expect(await verifyLoginSession("synthetic-user")).toBe(expected);}
    finally {vi.unstubAllGlobals();}
  });
});

it("rechecks a changing cookie without ever accepting the wrong account",async()=>{
 const fetcher=vi.fn().mockResolvedValueOnce(Response.json({userId:"old-account",permissions:[]})).mockResolvedValueOnce(Response.json({userId:"new-account",permissions:[]}));
 vi.stubGlobal("fetch",fetcher);
 try{expect(await verifyLoginSession("new-account")).toBeNull();expect(fetcher).toHaveBeenCalledTimes(2);}
 finally{vi.unstubAllGlobals();}
});
