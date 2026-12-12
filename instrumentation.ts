import type { Instrumentation } from "next";
import { writeOperationalLog } from "@/src/lib/operational-log";

export const onRequestError: Instrumentation.onRequestError = async (
  _error,
  request,
  context
) => {
  writeOperationalLog("error", "request_error", {
    code: "request_failed",
    method: "method" in request ? request.method : undefined,
    route: context.routePath,
  });
};
