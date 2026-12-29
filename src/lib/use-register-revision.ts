"use client";

import { useCallback, useRef, useState } from "react";

/** Fence a register's results and actions to the exact filter visit, including A → B → A. */
export function useRegisterRevision() {
  const generation = useRef(0);
  const [revision, setRevision] = useState(0);
  const invalidate = useCallback(() => {
    const next = ++generation.current;
    setRevision(next);
  }, []);
  const isCurrent = useCallback((candidate: number) => candidate === generation.current, []);
  return { revision, invalidate, isCurrent };
}
