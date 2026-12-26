# December 26 targeted follow-up to PR #81

The independent read-only Codex verification of exact main `f04d08b97014a5d30f370d631a596b2e532c0fae` passed seven of ten items, including the four original high-priority reproductions. Three findings remained incomplete under additional tests; two new issues were reported. This owner-authorized branch addresses those five items without altering institutional policies.

| Finding | Correction |
|---|---|
| General Ledger stale draft action after refresh failure | Invalidate evidence and prior callbacks at every refresh and draft submission, including same-filter refreshes and failed/ambiguous operations. A successfully created draft followed by failed refresh is acknowledged, but generation requires fresh valid evidence. |
| Tuition Reports stale values or printing after refresh failure | Invalidate totals, rows, submitted scope, paging and export eligibility immediately on each request. Only a successful response for the current scope restores output. |
| Tuition fee amounts silently rounded | Validate exact positive, representable two-decimal monetary input at UI, API and database boundaries; preserve authorized historical values and exact text output. |
| Fixed Asset exact-tag search | Preserve tag punctuation and literal case-insensitive substring semantics; quote the filter value, retain counted pagination and existing permission controls. |
| Three SQL suites omitted in native CI | Inventory every checked-in SQL regression file in `supabase/tests`, run each on the disposable database, and emit explicit executed/expected coverage evidence. Newly added suites are automatically included. |

The formerly omitted suites are `accounting_record_audit_history.sql`, `budget_complete_unit_labels.sql` and `budget_dated_policy_options.sql`. Existing workflow and concurrency checks are retained. Isolated regression data is synthetic; no real institutional configuration or financial records are introduced. A new forward-only fee precision migration is intended only for the verified development project after passing checks. Production authorization and University acceptance remain separate.

Evidence boundaries: UI interaction regressions use actual React DOM and synthetic network responses; database regression suites use disposable databases. The native workflow and development deployment must be verified separately. Do not equate a passing test suite with exhaustive production readiness.

## Local candidate evidence

- Full application suite: 966 tests in 129 files passed.
- Isolated PostgreSQL 17.5/PGlite: 147 migrations, 70/70 SQL suites passed; 121/121 public tables retain RLS.
- Actual React DOM: General Ledger 21 assertions across EN/KU/AR, including successful draft followed by failed refresh and retry.
- Actual Chromium at 390px: 24 Tuition Report checks and 24 Tuition fee input checks across EN/KU/AR, including RTL, failed refresh output gating, exact print scope, rejected excess precision and maximum representable amount.
- Asset search: 21 targeted application tests and isolated PostgreSQL literal pattern verification. Authenticated acceptance now includes real Next/PostgREST/SQL asset search fixture and an invalid tuition fee attempt; the native run remains the final integration gate.

## Independent PR #82 verification follow-up
Codex independently verified all four application corrections and the execution of all 70 existing SQL suites. Its remaining finding was a future inventory gap: nested paths and uppercase `.SQL` files were not discovered. The CI-only follow-up recursively inventories SQL files case-insensitively, preserves relative paths during staging, rejects links and special entries, and checks that the staging inventory exactly matches discovery. A real nested uppercase SQL regression checks the existing public-schema RLS invariant, so native CI directly demonstrates execution of this formerly omitted file type. Application source, migrations, hosted development data and deployed preview are unchanged.
