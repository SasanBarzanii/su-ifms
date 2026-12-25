export type PublicSupabaseConfig = {
  url: string;
  publishableKey: string;
};

function isLoopback(hostname: string): boolean {
  return hostname === "localhost" || hostname === "127.0.0.1" || hostname === "::1";
}

function legacyJwtRole(key: string): string | null {
  const parts = key.split(".");
  if (parts.length !== 3 || parts.some(part => !/^[A-Za-z0-9_-]+$/.test(part))) return null;
  try {
    const encoded = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const payload = JSON.parse(atob(encoded)) as {
      role?: unknown;
    };
    return typeof payload.role === "string" ? payload.role : null;
  } catch {
    return null;
  }
}

export function validatePublicSupabaseConfig(
  urlValue: string | undefined,
  keyValue: string | undefined,
  options: { allowInsecureLoopback?: boolean } = {}
): PublicSupabaseConfig {
  if (!urlValue || !keyValue) {
    throw new Error("Supabase public configuration is incomplete.");
  }

  let parsed: URL;
  try {
    parsed = new URL(urlValue);
  } catch {
    throw new Error("Supabase public configuration is invalid.");
  }

  const loopback = isLoopback(parsed.hostname);
  if (parsed.protocol !== "https:" && !(loopback && options.allowInsecureLoopback)) {
    throw new Error("Supabase public configuration must use HTTPS outside local development.");
  }
  if (parsed.username || parsed.password || parsed.search || parsed.hash) {
    throw new Error("Supabase public configuration contains unsupported URL components.");
  }
  // Public environment values are inlined into the browser bundle. Format checks
  // are a local safety guard, not validation of the credential against Supabase.
  const role = legacyJwtRole(keyValue);
  if (keyValue.startsWith("sb_secret_") || (role !== null && role !== "anon")) {
    throw new Error("A privileged key cannot be used as public Supabase configuration.");
  }
  if (!/^sb_publishable_[A-Za-z0-9_-]+$/.test(keyValue) && role !== "anon") {
    throw new Error("Supabase public configuration requires a publishable or legacy anonymous key.");
  }

  return { url: parsed.toString().replace(/\/$/, ""), publishableKey: keyValue };
}

export function getPublicSupabaseConfig(): PublicSupabaseConfig {
  return validatePublicSupabaseConfig(
    process.env.NEXT_PUBLIC_SUPABASE_URL,
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY,
    { allowInsecureLoopback: process.env.NODE_ENV !== "production" }
  );
}
