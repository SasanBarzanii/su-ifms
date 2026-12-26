// SDK transport and upstream errors are not evidence that a session lost access.
export function isAuthServiceUnavailable(error: unknown): boolean {
  if (!error || typeof error !== "object") return false;
  const name = "name" in error ? error.name : undefined;
  const status = "status" in error ? error.status : undefined;
  return name === "AuthRetryableFetchError" || name === "AuthUnknownError" ||
    name === "TypeError" ||
    (typeof status === "number" && (status === 0 || status === 408 || status === 429 || status >= 500));
}
