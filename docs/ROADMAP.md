# SU-IFMS — current delivery sequence and production-readiness plan

**Owner-agreed direction, 22 December 2026.** The goal is all required modules and end-to-end readiness, not additional screens alone. Work in the following order unless dependency/safety fixes require a narrowly scoped exception. Revalidate actual state before work; completed verified work is not restarted. [Requirements](REQUIREMENTS.md) and [status](PROJECT_STATUS.md) are the living records.

## Next active work: Tuition & Installments

See the [review checkpoint](PROJECT_STATUS.md) for completed translation repairs, browser checks and development catalog comparison.

1. Inspect live [PR #69](https://github.com/SasanBarzanii/su-ifms/pull/69), current head/CI/diff and dependencies. Reproduce reported Kurdish dictionary defects, fix accurate English/Sorani/Arabic messages and RTL, add regression checks for missing/misplaced translation keys, verify relevant UI.
2. Independently review permission boundaries and direct RPC/API calls, maker/checker and execution/settlement actor separation, immutable correction events, exact precision, policy provenance/effective stage and retry/idempotency. Verify original receipts and installment balances remain unchanged until approved effective stage; distinguish receipt void from actual return/settlement. Do not invent/seed approved policy values or ledger mappings.
3. Validate whole PR (application and clean isolated migration/security tests, plus UI checks). Merge only after relevant defects are resolved and exact head checks/review pass. Existing merge authority applies.
4. Reconcile development migration ledger and schema with source. Compare actual migration intent/SQL/effects, ordering, duplicate names and drift; establish recoverable dev plan before applying appropriate development-only changes. Test end-to-end against verified development or disposable fixtures; no real data or production.
5. Finish Tuition workflows and configuration; design/build configurable accounting-mapping management with unset required values. Enable financial postings only with approved mappings and accounting policy; source-event idempotency and reconciliation required.

## Subsequent active sequence

- **Core Accounting:** Chart of Accounts edit/lifecycle, Journal Entries, accounting periods, general ledger, exact decimals/FX/reversals and authorization; complete core controls and signed evidence. Address safety defects early, not only at end.
- **Student Finance:** complete Tuition dependencies plus Student Grants & Financial Assistance lifecycle, approved eligibility, payment/disbursement and accounting controls.
- **Procurement and Expenses:** finish purchasing, supplier, approvals, receipt/payment/claim/reimbursement lifecycles and enforcement of actual configurable rules. Budget-dependent functionality may need explicit blockers; do not expand paused Budget Management.
- **Human Resources:** verify full employee lifecycle, roles, assignments, leave and workforce records. Complete Attendance & Scheduling against all employee-specific schedule requirements, including groups/defaults/overrides, complex shifts, holidays, corrections, biometric controls, calculation and financial handoff. Verify actual implementation already in repo rather than rebuild it. Then implement separate Payroll consuming approved inputs and applying configured payroll rules, with reconciliation and controlled corrections.
- **Fixed Assets:** full registration, changes, transfers, disposals, depreciation and accounting integration under approved policies.
- **Audit, Settings & Users:** strengthen cross-system privilege, approvals, audit, configuration versioning and administration throughout development, then perform comprehensive coverage and review.
- **Financial Reports:** recover and revalidate all 63 catalogue entries against completed modules and policies; reports must reconcile and respect permissions.
- **Budget Management — PAUSED:** preserve existing foundations but do not begin active development without owner authorization. It remains eventual full-system scope and a release blocker while incomplete; no implicit waiver.

At every module checkpoint, record requirements, implementation, tests, policy/configuration blockers, dev DB compatibility, actual user-facing behavior and cross-module dependencies; mark genuinely verified scope only. See historical [R0 roadmap](agent-reports/su-ifms-r0-roadmap-authority-and-requirements-baseline.md), [R1 validation](agent-reports/R1_FINAL_VALIDATION_REPORT.md), [R2 validation](agent-reports/R2_FINAL_VALIDATION_REPORT.md) and [R10 closure assessment](agent-reports/R10_FINAL_CLOSURE_READINESS_ASSESSMENT.md) for prior technical controls/evidence; historical phase labels are not the active task order.

## System-wide production gate (not authorized now)

| Area | Required demonstration |
|---|---|
| Requirements | Every agreed required module complete and integrated, no critical unimplemented requirements or undisclosed defects. |
| Database | Clean ordered migrations, reconciled release target schema/ledger, preserved history, tested forward repair/rollback/recovery. |
| Security | Actual permissions, RLS, API/RPC grants, auth/session rules, maker-checker, access review and separation tested. |
| Financial integrity | Exact amounts, approved rates/currency, balanced journals and traceable immutable corrections; source records/reports reconcile; no duplicate or premature posting. |
| Institutional configuration | Every required policy configurable, authorized, effective-dated, versioned, auditable and enforced; missing or draft blocks operation. No invented values. |
| Audit | Immutable actor/time/action/reference/policy provenance; privacy, retention and review controls. |
| Localization and UX | Complete English/Sorani Kurdish/Arabic including RTL and consistent responsive usability, navigation, permissions and errors. |
| Reports | Full required catalogue validated against accounting and operational records and permissions. |
| Performance | Realistic data/query/report/workflow tests with approved objectives; monitor and address bottlenecks. |
| Recovery | Tested backup/restoration, failure response, migration repair, documented recovery and approved targets. |
| Deployment | Separate production configuration, secrets, domain, authentication, monitoring/alerting, CI protection/release provenance and operator procedures; verify without deploying or modifying production prematurely. |
| Final verification | Integrated and end-to-end workflow scenarios, negative tests, independent technical review, institutional approval where necessary and explicit owner-authorized named production transition. |

No production-ready declaration until all required modules, policies, security, financial integrity, integration, localization, recovery and release evidence meet agreed gates. Do not confuse local/CI success, a demo or a merge with institutional acceptance. Production requires separate explicit authorization; original/main Codespace remains untouched. See [operations](operations/README.md).
