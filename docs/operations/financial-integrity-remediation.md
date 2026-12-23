# Independent financial integrity review remediation

Baseline investigated: `8deaecca4da807c8f1367713e4146901bc709cf8`. The owner reported successful iPhone acceptance for the older private preview; this is not acceptance of the financial integrity changes. No policies, permissions for real users, hosted migrations or production changes are part of this branch.

## Controls and release considerations

| Review areas | Controls in this change | Verification or follow-up |
| --- | --- | --- |
| H1, H6, H7 | An independent poster is required for journals; posted account classifications and significant account identity fields are protected; official ledger-backed statements require the configured ledger currency. | Incorrect older official packages remain historical evidence but are not served as official outputs. Do not relabel or rewrite historic amounts. |
| H5 | New operations resolve approved versions on one timeline. Replacing a policy never silently re-enables its predecessor after expiry; a pinned historical record retains its policy ID. | The settings history separates approved dates from operational coverage. A gap needs explicit approval of a new version. |
| H2, H4, M2–M4 | Tuition requests are idempotent and precision-checked; the receipt and audit use the persisted amount. Reports use correction-aware balances and separate currencies. Fee schedules resolve by enrollment date. Printing uses its own permission and is audited; oversized prints must be narrowed, not silently clipped. | Legacy increases with ambiguous source linkage need reconciliation; do not guess or silently relink them. |
| H3, M1 | Recurring Grants use approved non-overlapping entitlement dates. A separate recovery workflow preserves original payments, caps recoveries and links balanced same-currency accounting drafts. | No recurring terms are seeded. FX recoveries, arbitrary journal reversal and changes to already posted recovery are not silently inferred or enabled. |
| H8–H10, M5, L1–L2 | Payroll resolves time-dependent employment status, checks financial readiness before approval, supports controlled return, and checks Attendance handoff evidence. Exports identify run status and period; Attendance explanations preserve stable codes; HR creation and editing share email validation. | Prior settled Payroll is not rewritten after attendance corrections; linked financial correction is required. Review exceptional legacy history separately. |
| H11, M6 | Independent procurement closure reconciles quantities and actual spending before releasing the remaining commitment once. Partial asset transfers keep omitted custody data and require explicit clearing. | Authorize closure roles through the normal controls. Do not use cancellation to erase received quantities. |
| M7, M8 | Academic choices must come from approved effective institutional configuration. Settings user review and the main HR Employee Register use authorized search and pagination. | Company-wide values remain unset; historical records are preserved. Existing HR submodule selectors keep their prior bounded lookup and should be extended separately. |

## Verification gates

Keep the existing private preview and its database contract unchanged until a separate coordinated validation. Tuition payment idempotency requires the database and app versions to advance together. Before any future hosted application, reconcile the exact development migration ledger, review historical exceptions read-only, then rehearse a matched deployment. No production release is implied.

Use disposable SQL and application regression tests to exercise independent actors and denial paths, exact decimal amounts, corrections and scenario-specific reporting. Before production consideration, independently review the exact final commit, verify native concurrent processing, compare all required reports with source records, and separately authorize operational policies, backup and recovery, physical biometric devices, and real-user acceptance.
