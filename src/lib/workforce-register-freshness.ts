/**
 * A register snapshot is actionable only for the exact successful request
 * generation, not merely for matching filter values. The failure generation
 * wins over a previously loaded snapshot. Context objects deliberately use
 * reference equality so A → B → A still requires a fresh read.
 */
export function currentRegisterSnapshot<Context, Snapshot>(
  snapshot: Snapshot | undefined,
  context: Context,
  identify: (snapshot: Snapshot) => Context,
  failedContext?: Context,
): Snapshot | undefined {
  return snapshot !== undefined && identify(snapshot) === context && failedContext !== context
    ? snapshot
    : undefined;
}
