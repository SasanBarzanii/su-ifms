# December 28 independent review remediation

The owner authorized correction and retesting of the seven confirmed findings in the December 28 Codex read-only review, against exact integrated base `c6d799e504d926196a6618a5d151f05afda6f74b` (PR #84). Codex reported one high, five medium and one low finding. Its 971 application tests, 71 native SQL suites and authenticated acceptance were green, but its synthetic browser scenarios found the following issues; its exhaustive manual review was expressly incomplete.

| Finding | Correction |
|---|---|
| B01 — delayed Budget response could select the wrong financial year | Exact request-generation and loaded-snapshot guards; abort superseded reads, validate returned year/account scope, ignore delayed responses and captured stale edit callbacks even after a same-filter reload. |
| B02 — failed Budget search kept old records editable | Invalidate rows, selections, pagination and edit eligibility synchronously at read initiation; failed read does not restore old records. Require a fresh successful read. |
| B03 — interrupted Budget save lacked feedback | Serialize writes; show localized, actionable unconfirmed-outcome feedback and require a fresh register before attempting another change. Preserve acknowledgement of a successful controlled workflow write separately from refresh failure. |
| B04 — Budget amount accessibility label untranslated | Use translated field label with exact account identifier in EN/KU/AR. |
| S01 — failed Student Finance search retained old record actions | Fence register, audit and mutation refresh contexts; clear edit, archive and enrollment selections and old counts; reject stale captured actions even before rerender, and recover through explicit retry. |
| F01 — failed Exchange Rates search retained unrelated rows | Clear rows and counts immediately, fence query and paging generations, distinguish failed read from empty results, and retry the current query. |
| L01 — auth service outage shown as bad credentials | Classify stable SDK response/status codes, distinguish temporary connection/service outage from credential denial; localize all messages without exposing raw provider errors or account state. |

Related request-freshness and action guards were reviewed across the modules, not limited to the four originally affected screens. Additional changes address related read/write-context defects in the controlled and read-only budget registers, Chart of Accounts, Accounting Periods, Procurement and purchase-order detail, Expenses, Fixed Assets and lifecycle detail, and Financial Reports (including failure-state export visibility). Budget report Boolean status is rendered as localized Open/Closed rather than an empty cell. Workforce and Student Finance neighboring registers receive analogous exact-generation/failed-read safeguards; original policy, independent-approval, authorization, manual attendance and payment-recovery controls remain intact.

All changes are application/UI and regression-test changes; no database migrations, policy seeds, production changes or demonstration data edits are included. The original campus photograph, branding, and protected presentation deployment are not altered by this pull request.

## Verification boundaries

The new regression scenarios exercise actual component handlers with deterministic synthetic responses, including delayed, failed, malformed or interrupted requests and stale callbacks. The login tests also cover actual installed Supabase SDK parsing of synthetic HTTP responses. These are distinct from a live browser or physical-device result. The local browser executable was unavailable and the isolated browser fixture could not be reached from the cloud browser; no fresh local browser pass is claimed. Native CI remains the integration gate for all repository application, SQL, and authenticated acceptance checks.

Do not label the system bug-free or production-approved. Codex's exhaustive manual branch-by-branch coverage was incomplete, actual institutional policies and live acceptance remain pending, and physical biometric device validation requires University specifications. A separately observed presentation improvement is the inclusion of a readable, authorized unit heading in certain Payroll report exports.

## Local candidate evidence

- Full application regression: **1,044 tests in 136 files passed**, up from 971 in the reviewed baseline.
- TypeScript, ESLint (zero errors/warnings), secret-pattern scan, whitespace check and production build with synthetic public configuration passed.
- Budget: 50 focused tests across nine UI/API suites, including 17 request-context/failure regressions. Student Finance: 14 focused tests including deterministic handler scenarios. Exchange Rates: 17 focused UI/API tests. Login: 31 focused tests including SDK synthetic HTTP response parsing.
- Additional related UI-handler checks and Workforce regression suites passed as included in the full application run.
- Local native database execution was unavailable (Docker and Supabase CLI absent); the unchanged 147 migrations, 71 SQL suites and authenticated application acceptance must run on the exact PR head in GitHub CI, with no operations on the hosted development database.

## Repeatable browser verification

The authenticated acceptance workflow now prepares a pinned Playwright Python runner on GitHub-hosted CI. It uses the runner's installed Chrome when available, otherwise installs the official Playwright Chromium. The existing uniquely isolated Supabase/Next.js acceptance stack starts before the browser, and the browser tests use only its generated synthetic test account. Browser verification is required (not skipped when a runtime is missing).

The browser exercises the actual login and workspace: credential rejection, simulated Auth outage, real successful login, delayed Budget year selection, failed Budget searches, interrupted Budget updates, localized Sorani/Arabic accessibility labels, failed and delayed Student Finance and Exchange Rates searches. The deliberately broken/delayed responses are browser fixtures; ordinary authenticated API and native database checks remain independent. Browser infrastructure does not require a hosted preview, any live database, or a production deployment. This is targeted browser regression coverage rather than exhaustive manual acceptance.
