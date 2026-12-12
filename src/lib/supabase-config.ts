export type PublicSupabaseConfig = {
  url: string;
  publishableKey: string;
};

function isLoopback(hostname: string): boolean {
  return hostname === "localhost" || hostname === "127.0.0.1" || hostname === "::1";
}

function isPrivilegedJwt(key: string): boolean {
  const parts = key.split(".");
  if (parts.length !== 3) return false;
  try {
    const encoded = parts[1].replace(/-/g, "+").replace(/_/g, "/");
    const payload = JSON.parse(atob(encoded)) as {
      role?: unknown;
    };
    return payload.role === "service_role";
  } catch {
    return false;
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
  if (isPrivilegedJwt(keyValue)) {
    throw new Error("A privileged key cannot be used as public Supabase configuration.");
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
