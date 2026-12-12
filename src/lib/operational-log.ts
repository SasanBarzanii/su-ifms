export type OperationalEvent =
  | "request_error"
  | "application_error"
  | "health_probe";

const SAFE_EVENT_CODES = new Set([
  "accounting_request_failed",
  "configuration_invalid",
  "database_operation_failed",
  "request_failed",
]);

export function writeOperationalLog(
  level: "info" | "error",
  event: OperationalEvent,
  fields: { code?: string; method?: string; route?: string; requestId?: string } = {}
) {
  const safe = {
    timestamp: new Date().toISOString(),
    category: "operational",
    event,
    code: fields.code && SAFE_EVENT_CODES.has(fields.code) ? fields.code : undefined,
    method: fields.method?.match(/^(GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS)$/)
      ? fields.method
      : undefined,
    route: fields.route?.startsWith("/") && !fields.route.includes("?")
      ? fields.route.slice(0, 120)
      : undefined,
    requestId: fields.requestId?.match(/^[0-9a-f-]{36}$/i)
      ? fields.requestId
      : undefined,
  };
  const serialized = JSON.stringify(safe);
  if (level === "error") console.error(serialized);
  else console.info(serialized);
}
