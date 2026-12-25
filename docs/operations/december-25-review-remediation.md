# 25 December independent review remediation

Source baseline: `529788d0875d0df48a86926d3a242e9527d9697d`.
The owner authorized remediation of each confirmed finding in the 25 December independent review. These changes are a feature-branch candidate, not a production deployment. They introduce no official university rules, amounts, accounts or policies.

| Finding | Implemented controls |
| --- | --- |
| H1 public-key guard | Allow only supported publishable or legacy anonymous JWT formats, reject known privileged and unknown formats at shared validation and before production compilation. Synthetic type generation is isolated from real deployment values. Scan modern secret patterns without printing matches. |
| M1 dated budget options | A permission-checked, effective-date policy resolver provides currency and allocation-scope options; historical transactions use their approved historical policy; missing or conflicting choices fail closed. |
| M2 stale fiscal year | Fiscal-year label exposes the loaded register; mutations, decisions and paging cannot use an inadvertently stale year. |
| M3 tuition retry | Pending evidence and key survive reload within the browser session, with actor-scoped server reconciliation and explicit confirmation of an existing receipt before creating a separate payment. Missing or unconfirmed results retain the original request ID. Individual receipt document requests are recorded in audit without exposing financial snapshots. |
| M4 Payroll export | Organization- and period-scoped snapshot RPC checks view/export privileges, selects only the requested preserved run/payslip, creates an immutable metadata-only export record and fails closed if audit fails. Payroll history is paginated and shows export events. |
| M5 record history | Keyset pagination for journal and accounting-period audit, stable exact cursor, immutable old/new line-to-parent correlation even when a draft line is removed, metadata-only output, dual permissions. |
| M6 structured attendance | Localized seven-day, typed time and session editors preserve split/overnight policy gating, individual schedules, evidence, approval and effective dates. Manual and correction forms do not require editing JSON. |
| M7 department selection | Shared-schedule target uses searchable, paginated, effective-dated selection, with selected department context retained. |
| L1 localization | Specific translated attendance input/JSON import validation messages. |

Additional implementation: paginated handoff per-batch period/item details, reduced Payroll export data retrieval, guided localized input for all five configurable statement packages preserving exact string values, imports and certification, and clearer General Ledger movement versus verified opening balances. Factual tuition/grant payment UTC boundaries and expense date defaults are explicitly identified; student admission, programme/award and expense date inputs have local calendar defaults where they are operator-selected. No change to historical evidence, UTC audit timestamps or date-based financial semantics. University approval of a formal business-day calendar and actual opening balances is still separate. Large-scale native production performance, live hardware, device-specific acceptance and restore rehearsal are release gates, not confirmed source defects.

The isolated database and application tests exercise the added fixes; native CI and the separate preview/schema compatibility gates must pass before declaring a merged or deployed release. The previous private demonstration must remain available until its coordinated development-only upgrade is verified. No automatic production migration, deployment, or real-data import is authorized.

## Isolated candidate verification, 25 December 2026

* Application: 793 tests passed across 114 files; lint, type checking, safe synthetic production build and current-source secret scan passed. An intentionally invalid synthetic privileged public-key configuration was rejected before compilation, as expected.
* Database: PostgreSQL 17.5 (PGlite), all 145 ordered migrations applied and 69/69 SQL suites passed, including new historic-currency and record audit tests and expanded tuition/payroll tests. Supabase-compatible synthetic auth schema and requisite pre-migration audit sentinel; psql meta-command removed only in the harness. No real data.
* Catalog: 121/121 public tables RLS enabled, zero anonymous-executable public security-definer functions.
* Native Docker CI and actual independent-user browser workflows are separate gates. The local PostgreSQL harness does not establish native concurrency or hosted preview behavior.
