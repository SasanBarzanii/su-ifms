# R1 final implementation report

**Starting branch / HEAD:** `dev/phase-6-inspection` / `360642c20714332a710cebe7dad3f9d96754e7ef`\
**Initial worktree:** already contained tracked edits and untracked R1/R2 code, SQL migrations, tests, reports, archives and `supabase/.temp/`; preserved without staging or cleanup.\
**Roadmap authority:** `su-ifms-r0-roadmap-authority-and-requirements-baseline.md`; detailed design: `su-ifms-r1-accounting-controls-and-authorization-closure-master-plan.md`.

## Requirement disposition

| Requirement | Repository result | Evidence / remaining boundary |
|---|---|---|
| Authentication and server authorization (AUTH-01/02) | Session-based proxy/API checks and shared permission evaluation are present; relevant route/proxy tests run | Covered local tests pass; exhaustive route/session matrix and institutional role assignment remain open |
| COA controls (ACC-01/02/03) | Permission-checked list/create/edit/delete paths, input validation, active/postable checks and FK history protection | Repository tests and SQL regression; deactivation/retirement semantics require policy approval |
| Journal creation, balance and lifecycle (JE-01/02/03) | Validating RPC, persisted balance checks, role-separated submission/posting, protected metadata, period validation and audit triggers | Unit/API and disposable PostgreSQL regressions; delegation and full workflow policy remain external |
| Correction (JE-04) | Full reversal copies persisted lines with exact debit/credit inversion; records reason, request fingerprint and original relation; original remains posted; unique one-reversal constraint; creator cannot post their own correction | Four migrations and reversal API/UI/SQL tests. Cross-session behavior in concurrency harness. Full vs partial correction policy remains unapproved |
| Period transitions | Non-overlap exclusion constraint; row-serialized close/lock/reopen RPC, reason requirement, actor/time metadata and pending journal guard | SQL tests and concurrent post/close case. Fiscal calendar and reopen role policy remain external |
| General Ledger (GL-01) | Posted-only bounded aggregation and pagination, exact numeric totals | Existing SQL reconciliation and route/unit tests; no trial balance or R3 reporting claim |
| Audit/privileges | Actor/time and old/new data in covered triggers, immutable audit rows, narrow DB grants and RLS/function privilege regressions | Audit sentinel preserved through migration; retention, privacy, event scope and actual institutional access remain policy/provider dependent |

## Files and changes reviewed

The R1 implementation was already present as uncommitted work at mission start. It spans the following repository areas and is preserved as such:

- `supabase/migrations/20261211100000_r1_accounting_authorization_closure.sql`: accounting write ACLs, narrow RPC, audit/integrity controls and idempotency foundation.
- `supabase/migrations/20261212100000_r1_bounded_general_ledger.sql`: bounded ledger query surface.
- `supabase/migrations/20261213100000_phase_6_correction_and_period_controls.sql`: correction and period lifecycle foundation.
- `supabase/migrations/20261213110000_r1_reversal_idempotency_concurrency.sql`: forward-only row-lock/re-read fix for concurrent same-key retries.
- Accounting route, page, component and tests under `app/api/accounting`, `app/api/chart-of-accounts`, `app/chart-of-accounts`, `app/journal-entries`, and `components/`.
- `src/lib/general-ledger.ts`, `proxy.ts`, Supabase client/server/config modules and their tests.
- SQL coverage in `supabase/tests/r1_accounting_behavior.sql`, `r1_accounting_privileges.sql`, and the updated `audit_logs_privilege_hardening.sql`.
- Mission addition: `scripts/r1-concurrency-check.mjs`; harness changes in `scripts/disposable-database-check.mjs`.

No migration was newly authored during this mission. Static review confirmed the final reversal function remains `SECURITY DEFINER`, `SET search_path TO ''`, owned by `postgres`, revoked from `PUBLIC`, `anon`, and `service_role`, and executable by `authenticated`. Its migration is ordered after the initial implementation and changes no role assignment. No migration assigns `accounting.reverse` or `accounting.reopen_period` to institutional roles. Synthetic test role mappings are test fixtures only.

## Policy and authority boundary

Engineering safeguards preserve one full corrective journal per original, mandatory reason, date inside an open correction period, original immutability, exact line inversion, separate correction creator/approver, and auditability. They implement the owner-directed provisional baseline. Finance must decide whether full reversal is appropriate, whether partial adjustments are needed, fiscal calendar and reopening authority, delegation and role assignments, and related official reporting treatment. No role was assigned by guess and no institutional approval is asserted.

External guidance supports the engineering choice to separate journal creation from approval/posting: GAO's 2025 Green Book says management should consider separating incompatible duties and, when that is impractical, design alternative controls. It is U.S. federal internal-control guidance, not evidence that it governs Soran University and not a substitute for University delegation decisions. See [GAO, 2025 Green Book, §§10.21–10.22](https://www.gao.gov/assets/890/882014.pdf#page=80) and [GAO-25-107721](https://www.gao.gov/products/gao-25-107721).

Authorization checks follow OWASP's deny-by-default and per-request access-control guidance. The proxy's `getClaims()` validates JWT signature/expiry; Supabase documents that an unexpired JWT can remain valid after server-side session revocation. This repository therefore does not establish immediate global logout/revocation behavior. If immediate revocation is an approved requirement, it needs a deliberate `getUser()`/session strategy and hosted integration evidence; no such policy was inferred. See [OWASP Authorization Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Authorization_Cheat_Sheet.html), [Supabase `getClaims`](https://supabase.com/docs/reference/javascript/auth-getclaims), and [Supabase SSR session guide](https://supabase.com/docs/guides/auth/server-side/advanced-guide).

## Authorization test matrix

Roles below are synthetic regression fixtures only. The matrix distinguishes expected enforcement from what was exercised; it does not certify any real account or institutional assignment.

| Actor / permission set | COA / GL read | Create / edit financial data | Journal submit | Journal post | Reverse posted journal | Close / lock / reopen period | Database and session coverage |
|---|---|---|---|---|---|---|---|
| No authenticated user / `anon` | Protected app/API denial; no anon RPC access | Denied | Denied | Denied | Denied | Denied | Proxy/API tests cover unauthenticated routing; SQL privilege tests assert anon cannot execute protected journal/period RPCs. Expired-token and refresh-expiry browser E2E is not run. |
| Authenticated read-only synthetic role (`accounting.view`) | Allowed for authorized read APIs/GL | Denied; direct journal/COA metadata writes are denied | Denied | Denied | Denied with no reversal row (added SQL negative case) | Denied; reopen denial preserves state (added SQL negative case) | SQL uses real PostgreSQL `authenticated` role with synthetic JWT subject and checks no side effect. |
| Synthetic maker (`accounting.create`, plus explicitly mapped test permissions) | Allowed | Journal draft creation allowed; COA paths are route-tested | Allowed for own draft | Cannot post own correction | Allowed only for the synthetic reversal test fixture; same-key retry tested | Close/lock/reopen are exercised using this fixture for workflow testing | The fixture intentionally has multiple permissions for scenario coverage; it is not a recommended institutional role bundle. |
| Synthetic approver (`accounting.approve`) | Read allowed where `view` is assigned | No journal creation through the tested RPC | Cannot submit as maker | May post another user's submitted journal | No reversal authority assigned in fixture | No close/reopen authority assigned | SQL verifies distinct approver attribution and maker-checker denial on the correction. |
| Real Super Admin / actual production role | Unknown from repository | Unknown | Unknown | Unknown | No actual assignment verified | No actual assignment verified | Supabase CLI project listing was unauthenticated in Environment A; no hosted roles were inspected or changed. |

The matrix now has explicit direct-database denials for unauthorised reversal and reopen and function-owner/search-path/execute-ACL checks for the reversal and period-transition RPCs. Remaining session-state gaps (expired/invalid hosted sessions) and real-role assignments are external/integration evidence, not represented as passed.

## Validation

Exact results, concurrency evidence, test counts, migration ledger, privilege denials, cleanup and limitations are in [R1 final validation](R1_FINAL_VALIDATION_REPORT.md). R3 trial balance/reporting, institutional UAT and hosted database validation remain out of the R1 repository implementation boundary.
