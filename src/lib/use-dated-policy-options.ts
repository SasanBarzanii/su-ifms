"use client";

import { useEffect, useState } from "react";
import { isIsoDate } from "./journal-entry-validation";

/**
 * Each transaction form needs its own effective-date context. A lookup only
 * becomes eligible to supply options when it matches that form's current date.
 * Aborting old effects also prevents a delayed request for an earlier visit to
 * the same date from superseding the newest lookup.
 */
export function useDatedPolicyOptions<T>(
  endpoint: string,
  date: string,
  enabled: boolean,
  normalize: (input: unknown) => T | null,
) {
  const [response, setResponse] = useState<{ date: string; revision: number; options: T | null } | null>(null);
  const [revision, setRevision] = useState(0);
  const valid = enabled && isIsoDate(date);

  useEffect(() => {
    if (!valid) return;
    const controller = new AbortController();
    void fetch(endpoint + "?" + new URLSearchParams({ date }), {
      cache: "no-store", signal: controller.signal,
    }).then(async res => {
      if (!res.ok) throw Error("policy lookup failed");
      const data = await res.json();
      if (!data || !Object.hasOwn(data, "policyOptions")) throw Error("policy options missing");
      const options = normalize(data.policyOptions);
      if (!options) throw Error("invalid policy options");
      if (!controller.signal.aborted) setResponse({ date, revision, options });
    }).catch(() => {
      if (!controller.signal.aborted) setResponse({ date, revision, options: null });
    });
    return () => controller.abort();
  }, [endpoint, date, valid, normalize, revision]);

  const current = valid && response?.date === date && response.revision === revision ? response : null;
  return {
    options: current?.options ?? null,
    loading: valid && !current,
    unavailable: enabled && (!valid || (current !== null && current.options === null)),
    // Call in the transaction date/form change handler, before requesting the
    // next date. In particular, returning A → B → A cannot reuse cached A.
    invalidate: () => setRevision(previous => previous + 1),
  };
}
