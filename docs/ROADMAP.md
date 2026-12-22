> Owner update for Development Batch 1: Budget Management development and integration are authorized. Soran University is development/test only, contains no real operational data, and compatible development changes are authorized. Mandatory development backup and recovery rehearsal is waived. Production remains separate and requires explicit authorization. Payroll implementation is batch 2 and comprehensive UAT preparation is batch 3. This update supersedes conflicting earlier text below.

# SU-IFMS — current delivery sequence and production-readiness plan

**Owner-agreed direction, 22 December 2026.** The goal is all required modules and end-to-end readiness, not additional screens alone. Work in the following order unless dependency/safety fixes require a narrowly scoped exception. Revalidate actual state before work; completed verified work is not restarted. [Requirements](REQUIREMENTS.md) and [status](PROJECT_STATUS.md) are the living records.

## Next active work: Tuition development database reconciliation

PR #69 is merged and verified. The hosted ledger and Tuition catalog comparison is recorded in the [development reconciliation](operations/tuition-development-reconciliation.md). The next step is to verify a development backup and rehearse recovery and the two settlement migrations on a separate authorized target. The rest of the hosted ledger still contains unresolved drift.

After reconciliation, finish Tuition configuration and design configurable accounting mapping management with required values unset. Enable financial postings only with approved mappings and accounting policy, plus idempotency and reconciliation.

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
