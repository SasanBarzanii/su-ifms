# December 29 independent review remediation

Baseline: merged PR #88 (`74d560c0b3264eff7a3fdb97974504606b1769f9`). The independent review reported four high and seven medium findings, all related to client-side register context, dated options, or acknowledged-write feedback.

| Findings | Candidate behavior |
|---|---|
| Leave request, leave adjustment, performance review, separation decisions | Invalidate loaded register synchronously on filter/page/pending changes. Abort obsolete reads and require the current register revision and pending record before decisions. Refresh the active context after a recorded decision; no older request can restore actionable rows. |
| Professional history | Same register revision boundary; no previous employee's history during a new load. |
| Leave, professional categories, performance and separation options | Separate each form's approved effective-date lookup from history loading, invalidate on changes, clear affected choices, validate selected options and distinguish pending, failed and absent configuration. |
| Employee search | Invalidate on search, page and selection changes; abort old responses and expose only current ready options. Equivalent organization picker and organizational assignment/search register now use the same guard. |
| Requisition acknowledgement | Acknowledged mutation remains successful even if the subsequent read fails. Hide outdated controls, show explicit refresh recovery and retry the read only. Unknown mutation outcomes are distinguished from rejected operations. |

Related employee, contract, organizational-unit and assignment forms also resolve choices for their own effective dates rather than today. Employee status options use the recorded separation date when one exists.

The changes do not alter database authorization, effective institutional values, hosted demo records or production settings. Existing independent-approval checks remain authoritative.

Verification gates: TypeScript, lint, full application tests, secret scan, build, native disposable migrations and SQL suites, and authenticated Chromium acceptance. The new browser fixture exercises filter changes while reads are delayed, options for different dates, failed option lookup, shared picker response ordering, and successful procurement mutation followed by unsuccessful refresh. All write simulations use isolated intercepted responses, never live demo decisions. Evidence must be recorded from the actual exact candidate and not presumed from this document.
