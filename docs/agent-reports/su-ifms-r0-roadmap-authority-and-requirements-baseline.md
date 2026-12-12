# SU-IFMS R0 — Roadmap Authority and Requirements Baseline

**Date:** 2026-12-11\
**Repository:** `/home/codespace/su-ifms`\
**Working branch / HEAD:** `dev/phase-6-inspection` / `360642c20714332a710cebe7dad3f9d96754e7ef`\
**Governance status:** Project owner has approved R0–R10 as the **working project direction** in the current mission. This report does not claim University approval, adoption of institutional policy, implementation authorization, or production release authorization.

## 1. Executive summary

This R0 report establishes the agreed working roadmap structure, current repository baseline, traceability to the original Appendix B and C proposals, workstream gates, and separation of owner, institutional and technical authority.

The working sequence is fixed as requested:

1. R0 establishes roadmap and requirements governance (this planning mission).
2. R1 Accounting Controls and Authorization Closure and R2 Operational Safety Foundations planning proceed in parallel.
3. R1/R2 implementation may proceed in dependency-aware stages; operational safety work must begin early, not wait until the end.
4. R3 Financial Reporting and Reconciliation follows the accounting controls it depends on.
5. Conditional R4–R9 work proceeds only after scope, dependencies and necessary institutional decisions are sufficiently approved.
6. R10 is the final integrated acceptance and production-release gate if production release is pursued.

The owner’s current approval applies to these labels, statuses and intended sequence as a **working project roadmap**. It does not approve financial or procurement rules, roles/delegations, organizational data, budget semantics, hosting, recovery targets, retention, or any other University policy. R4–R9 remain conditional. R10 is required only if production release is pursued, but production must not proceed without its applicable evidence and R2 controls.

Current repository evidence supports real accounting foundations: authenticated sessions, server-side permission checks on many APIs, Chart of Accounts interfaces, journal validation/submit/post, periods, audit structures and a posted-only ledger. It does not prove every permission boundary, complete reversal workflows, a trial balance, production operations, or end-to-end University acceptance. Phase 5’s safe scope is conditionally complete only within its agreed boundary and historical local validation. Its broader deferred capabilities remain outstanding or blocked; none is promoted to completed work by this report.

No tests, migrations, database commands, hosted access or implementation were performed. Statuses below use current source/test inspection and clearly label historical validation claims.

## 2. Inspection baseline: branch, commit and working tree

- Branch: `dev/phase-6-inspection`.
- HEAD: `360642c20714332a710cebe7dad3f9d96754e7ef`, subject `feat(phase-5): complete audited procurement and planned budget surfaces`.
- Local `dev/phase-5-procurement-expenses` and its local tracking ref `origin/dev/phase-5-procurement-expenses` point at the same commit. Left/right count is `0 0`.
- Local `main`/`origin/main` are at `c558328`; no fetch was done and no claim is made about live remote refs.
- Initial `git status --short --branch` showed no tracked modifications and these untracked paths: `docs/agent-reports/local-login-failure-investigation.md`, `local-test-user-setup-guide.md`, `phase-5-final-staged-diff-review.md`, `phase-5-selective-staging-verification.md`, `phase-6-comprehensive-master-plan-and-scope-reconciliation.md`, `phase-6-original-roadmap-and-project-history-reconciliation.md`, `su-ifms-revised-master-roadmap-and-development-strategy.md`, and `supabase/.temp/` (including local CLI artifact `cli-latest`). All were preserved.
- Requested report path did not exist before this mission. It is the only file created.
- No staging, branch movement, commit, push, deployment, remote configuration change, database operation or test run occurred.

## 3. Repository evidence and confidence limits

### 3.1 Sources inspected

Current repository evidence inspected includes:

- `AGENTS.md`, `README.md`, `package.json`, `supabase/config.jsonc`.
- The full current working roadmap `docs/agent-reports/su-ifms-revised-master-roadmap-and-development-strategy.md` and the prior Phase 6 scope/history reports.
- Phase 5 source records: `phase-5-complete-master-plan.md`, `phase-5-final-scope-reconciliation-and-implementation-plan.md`, `phase-5-safe-scope-implementation-report.md`, `phase-5-final-independent-scope-closure-audit.md`, `phase-5-final-isolated-database-validation-report.md`, `phase-5-planned-budget-migration-reconstruction-report.md`, and related recovery, status, decision, security and implementation-planning reports.
- App pages/routes, shared authorization/validation/ledger code, UI components and available tests.
- All nine SQL migration files and five `supabase/tests/*.sql` scripts, plus Git history and local refs.

### 3.2 Evidence quality

- **Current repository fact:** directly verified by reading current tracked source, migration, test or Git state.
- **Historical validation:** result stated in an agent report, not rerun during R0.
- **Owner working-direction decision:** supplied by the owner in this mission; it establishes project direction, not institutional rules.
- **Institutional decision:** none is inferred from code or previous reports unless an explicit approval artifact exists. No such approval was found for the policies listed below.
- **Technical recommendation:** proposed engineering approach; it cannot determine University policy.
- **Unverified:** no current source/authorized environment evidence sufficient to establish the claim.

The original `SU-IFMS_Comprehensive_Project_Report.docx` is not present in the repository. The owner supplied the five-phase advisory roadmap and Appendix B/C requirements in earlier project records; this report relies on those supplied historical excerpts and existing reconciliation. The full original Word document was not independently inspected in this mission. The README is still starter content, not a project charter.

### 3.3 Historical Phase 5 validation limits

The final Phase 5 validation report records nine migration files applied to a newly created isolated local Supabase project using `psql`, five SQL regression scripts ending in rollback, 313 Vitest tests, lint, TypeScript and diff checks. Those are historical report results, not fresh validation in R0. Manual `psql` application did not demonstrate Supabase migration-ledger tracking. No hosted database or production validation was done. The final isolated mission did not rerun type generation or production build; earlier records describe a Turbopack worker-port permission failure and a Webpack fallback that passed with warnings. No institutional UAT, operational acceptance or production readiness is established.

The original Planned Budget migration was not recovered. `phase-5-planned-budget-migration-recovery.md` records that no exact original was found; `phase-5-planned-budget-migration-reconstruction-report.md` documents reconstruction from current API/test/schema contracts. The reconstructed migration reportedly applied and passed its SQL regression in later local validation. It must not be called the original recovered migration, and hosted migration state remains unverified.

## 4. Confirmed working roadmap, statuses and sequencing

These labels and statuses are the owner-approved working structure for project planning in this mission. They do not represent University policy approval.

| Workstream | Working title | Working status | Planning/implementation posture |
|---|---|---|---|
| R0 | Roadmap Authority and Requirements Baseline | Current planning mission | Establish this baseline; owner review/approval is the next gate. No implementation. |
| R1 | Accounting Controls and Authorization Closure | Intended | Detailed planning may proceed after R0 review; coordinate with R2. Implementation only after complete R1 plan approval and required Finance decisions. |
| R2 | Operational Safety Foundations | Intended; planning proceeds alongside R1 | Begin planning in parallel with R1; address environment/migration/recovery/security/monitoring requirements early. Implementation may proceed in independent safe stages after plan approval. |
| R3 | Financial Reporting and Reconciliation | Intended | Plan after R1 control assumptions are stable; implementation depends on approved accounting/report definitions and R1 foundations. |
| R4 | Organizational Master Data and Access Governance | Conditional | No operational data, membership or access behavior until source, stewardship and institutional semantics are approved. |
| R5 | Operational Budget Management | Conditional | No availability/commitment or allocation behavior until budget ownership, formulas/events and accounting treatment are approved. |
| R6 | Procurement Lifecycle | Conditional | No operational PR/approval/sourcing/award/receipt workflows until applicable rules and authority are approved. |
| R7 | Payables, Payment and Cash/Bank Controls | Conditional | No liability/payment/settlement/banking behavior until Finance/Treasury and segregation rules are approved. |
| R8 | Receivables and Collections | Conditional | Include only if project owner confirms product direction and institutional process owners supply requirements. |
| R9 | Fixed Assets | Conditional | Include only after project owner confirms need and accounting policies are approved. |
| R10 | Integrated Acceptance and Production Release Gate | Required final gate if production release is pursued | Must assess every approved in-scope requirement and applicable R2 operation controls; does not imply release or University approval. |

### 4.1 Sequencing assessment

The specified sequence is coherent with repository dependencies:

- R1 must close accounting invariants, permission and account/journal control gaps before ledgers, commitments, liabilities or financial reports depend on those results.
- R2 planning should run alongside R1 so migration governance, environment separation, credential custody, recovery, monitoring and security operations influence designs early. Independent documentation/control design can proceed in parallel; production deployment/release remains blocked until R2 evidence and R10 acceptance.
- R3 depends on reliable posting, period and correction semantics from R1. A posted-only GL exists, but a trial balance and report definitions do not.
- R4 is upstream of unit-owned requests/funds and any organization-scoped authorization; current identity tables are empty and deliberately inaccessible.
- R5 depends on approved budget owners/funding attribution and event semantics; planned amount is not availability or commitment.
- R6 depends on relevant organizational/requesting identities, budget checks where selected, and approved procurement authority. R7 depends on accepted procurement/invoice evidence plus accounting and payment controls.
- R8/R9 share R1/R2 and accounting reporting foundations but should not block unrelated core work if the owner excludes them.
- R10 depends on all workstreams included in a production release and must keep out-of-scope/blocked requirements visible.

No new workstream is added, removed, merged, or renamed in this baseline.

## 5. Authority and decision boundaries

| Authority category | May decide | Must not decide |
|---|---|---|
| **A. Project owner** | Workstream priority; whether a proposed module belongs in intended product direction; whether to explore a conditional stream; approval to prepare the next phase-specific master plan; acceptance of technical planning documents subject to institutional constraints. | Cannot create University policy, legal authority, financial delegations or institutional approval by project preference. |
| **B. Institutional authority** | Accounting and fiscal policies; approval authority/delegations; procurement rules/thresholds/exceptions; organizational structure and authoritative staff/unit assignments; budget ownership/allocation/commitment semantics; payment authorization and segregation; audit/retention; backup/recovery objectives and operating procedures. | Decisions remain unresolved until an authorized source/approver and evidence are recorded. This report names no approving people or offices because evidence is unavailable. |
| **C. Technical** | App architecture, database model/migrations, authorization implementation, API contracts, validation, testing, security engineering and technical acceptance evidence. | Technical design must not silently settle a business or institutional rule. Configurability, defaults and enums can encode policy just as directly as hard-coded values. |

For every institutional decision with no verified owner or approval artifact, status is **UNRESOLVED — institutional confirmation required**. Names, roles, values and deadlines are not invented.

## 6. Appendix B requirements traceability matrix

The IDs and descriptions below originate in the proposed requirements catalogue supplied from the original project report. They are historical proposals, not automatically approved University policy. Status is based on current code/migration/test inspection; old reports are cited only as historical validation evidence.

| ID / requirement | Original source | Related workstream(s) | Current repository evidence | Current status | Remaining work and dependency | Decision/approval | Evidence needed for acceptance |
|---|---|---|---|---|---|---|---|
| AUTH-01 — Require authentication for protected financial areas. | Original Appendix B, AUTH-01; related Appendix C authentication criterion. | R1, R10 | `proxy.ts` checks Supabase claims and redirects unauthenticated non-login routes. Server clients use session cookies. API handlers perform additional checks in many routes. | **Partially implemented; full coverage unverified.** | Inventory protected page/API paths, verify matcher exclusions and auth refresh, and test browser plus direct HTTP denial. API redirect/status behavior must be intentional. | Owner defines protected product areas; authentication policy/identity source requires institutional confirmation as applicable. | Unauthenticated E2E for every protected page/API; expired/invalid session cases; reviewed route coverage matrix. |
| AUTH-02 — Enforce permissions server-side for every privileged financial action. | Appendix B AUTH-02; proposed Section 7 security controls. | R1; R4 if org scope approved; R10 | `src/lib/authorization.ts` resolves user roles/permissions; many APIs call `requirePermission`. `has_permission`, RLS policies and grants exist. ACL patterns vary; legacy grants require effective review. | **Partially implemented; exhaustive enforcement unverified.** | Build route/object/action/DB privilege matrix; inspect effective table/column/function ACL including PUBLIC/inherited/service role; test direct API and direct database paths. | Institutional role/action assignments and delegation require authorized approval. | Actual-role positive/negative tests for every privileged action; RLS/ACL proof; no unauthorized side effect. |
| ACC-01 — Allow authorized users to view and search Chart of Accounts. | Appendix B ACC-01; original functional analysis summary. | R1 | COA list/detail API and UI exist; GET requires `accounting.view`; list filters/searches and sorts account code. | **Implemented at app surface; insufficiently validated end-to-end.** | Validate actual role access, API filters, and direct DB boundary; usability/UAT if required. | Account-view permission assignment owner must be identified; policy values not inferred. | Authenticated authorized/unauthorized UI and API tests, plus actual-role database visibility test. |
| ACC-02 — Restrict account creation/editing to authorized roles. | Appendix B ACC-02; Appendix C server-side authorization criterion. | R1 | COA POST uses `accounting.create`; PATCH uses `accounting.edit`; UI conditions actions; baseline RLS policies exist. | **Implemented in route/UI; direct database validation incomplete.** | Confirm role checks at actual API and Postgres/PostgREST boundary, inherited grants, action-specific restrictions. | Role mapping and account stewardship require authorized owner. | UI and direct API attempts fail without permission; role-based DB tests prove no bypass; successful authorized paths work. |
| ACC-03 — Prevent destructive removal of accounts linked to financial history without approved rules. | Appendix B ACC-03; Appendix C account-history integrity. | R1, R3 | COA DELETE checks child and journal-line usage; FK from journal lines is `ON DELETE RESTRICT`; PATCH supports inactive status. | **Partially implemented; lifecycle policy unresolved.** | Define deactivation/retirement/edit/delete effects for every historical reference; test direct DB and other relationships. | **UNRESOLVED — institutional confirmation required** for deactivation/deletion and historical use semantics. | Approved lifecycle policy; tests prove referenced account cannot be destructively removed and reports/posting behave accordingly. |
| JE-01 — Require valid accounts and contextual information in journal entries. | Appendix B JE-01; original journal functional analysis. | R1 | `journal-entry-validation.ts` checks date, description, lines, UUID/account validity; API loads active/postable accounts and validates period context when provided; FKs protect account references. | **Implemented for current contract; contextual completeness unverified.** | Approve exact minimum context, required reference/source fields and whether period must always be supplied. | **UNRESOLVED — accounting-process confirmation required** for required transaction context. | Approved field contract; validation/API/DB tests cover missing, malformed, inactive/non-postable account and period cases. |
| JE-02 — Ensure debits and credits balance before submission or posting. | Appendix B JE-02; Appendix C journal validation. | R1, R3, R10 | Decimal-safe validator rejects unbalanced/nonpositive entries; posting route rechecks persisted submitted lines and period before posting; database baseline includes balance enforcement functions/triggers. | **Implemented in source; DB/concurrency acceptance incomplete.** | Prove invariant and atomicity under direct writes/concurrent changes; confirm clear user-visible error. | Any rounding/tolerance is **UNRESOLVED — institutional confirmation required**; no tolerance assumed. | Unit/API plus actual-role DB test for unbalanced create/submit/post, concurrency, rollback and clear message. |
| JE-03 — Support controlled journal status transitions. | Appendix B JE-03; proposed original accounting process. | R1 | Current routes support draft creation, submit and post with permission/state checks; periods and audit exist. Status check also contains `reversed`, but a status value alone is not workflow. | **Partially implemented.** | Approve a complete state/actor/edit/return/reject/correction matrix and enforce critical transitions in DB/backend. | Approval hierarchy, review roles and separation are **UNRESOLVED — institutional confirmation required**. | Approved transition matrix; allowed/denied transition matrix tests under actual roles; immutable actor/time audit; race/replay tests. |
| JE-04 — Correct posted journals through controlled reversal or adjustment. | Appendix B JE-04; proposed accounting process. | R1, R3, R10 | No reversal/adjustment API/UI was found; baseline SQL comment explicitly says reversal needs separate authorized workflow. | **Outstanding / missing.** | Design correction linkage, full/partial reversal, period treatment, original-entry immutability and report effects. Depends on R1 JE-03 and R3 semantics. | **UNRESOLVED — institutional accounting confirmation required.** | Approved policy; source and DB enforce correction-only path; journal/GL/TB and audit reconcile after reversal; negative authorization tests. |
| GL-01 — Allow authorized users to inspect ledger activity by account and period. | Appendix B GL-01; Appendix C ledger consistency. | R1, R3 | GL route checks accounting permission and returns posted activity; library supports date range/account context and exact decimal aggregation. | **Implemented bounded ledger; period/report completeness unverified.** | Define fiscal period vs dates, opening balances and correction/reversal treatment; validate database authorization and journal parity. | Report definitions and fiscal-period interpretation require Finance confirmation. | Post-to-ledger integration reconciliation, account/period filter tests, authorized access and corrected/reversed entry cases. |
| AUD-01 — Record actor, timestamp, action and relevant before/after for sensitive changes. | Appendix B AUD-01; proposed security/audit controls. | R1, R2, R4–R10 cross-cutting | Audit table and accounting triggers include actor/time/action and old/new fields for covered events; immutable trigger and client privilege hardening. Rate/procurement insert triggers are minimal; not all operations are audited. | **Partially implemented; coverage/retention unverified.** | Inventory sensitive events; define before/after necessity, null actor handling, reviewer rights, record retention and privacy-safe payloads. | **UNRESOLVED — institutional audit/records confirmation required.** | Approved event/retention matrix; tests prove event cardinality, actor/time, required change data, no sensitive leakage, immutability and reviewer access. |
| REP-01 — Provide trial balance after posting controls are implemented. | Appendix B REP-01; proposed reporting roadmap. | R3, R10 | GL exists, but no dedicated trial balance endpoint/page/report was found; GL totals for selected activity are not a TB. | **Outstanding / missing.** | Define trial balance period, account set, opening/closing balance, zero/inactive account behavior and export. Depends on R1 posting/period controls. | **UNRESOLVED — Finance/report owner confirmation required.** | Approved report definition; all-account debit/credit reconciliation; report reconciles to posted journal lines and GL, including correction cases. |
| OPS-01 — Back up production data and test restoration. | Appendix B OPS-01; proposed operational readiness. | R2, R10 | No production backup policy, recovery runbook or restore exercise found. | **Unverified; no implementation evidence.** | Establish owner/hosting, backup protection and controlled restore exercise. | Backup schedule, retention, RPO/RTO and recovery policy are **UNRESOLVED — institutional/operations confirmation required**. | Approved objectives and witnessed restore evidence measured against those objectives; documented recovery procedure. |
| OPS-02 — Monitor and retain application/security events according to policy. | Appendix B OPS-02; proposed operational readiness/security. | R2, R10 | Console error calls and transactional audit rows exist; no centralized monitoring/alerting or approved event-retention policy found. Audit table is not operational monitoring. | **Unverified / outstanding.** | Define event taxonomy, monitoring, alerting, incident response, access control and retention. | Retention/monitoring ownership and values are **UNRESOLVED — institutional confirmation required**. | Approved policy; alert and incident exercise; evidence of collection/access/retention controls and no secret leakage. |

## 7. Appendix C acceptance-criteria traceability

These are suggested acceptance criteria from the original report, not institutional policy or evidence of sign-off.

| Criterion | Source and workstream | Current evidence/status | Remaining work/dependency | Eventual acceptance evidence |
|---|---|---|---|---|
| Authentication protection — unauthenticated users cannot access protected finance pages or APIs. | Appendix C; AUTH-01; R1/R10 | Proxy and server sessions exist; **partial, not comprehensively tested**. | Define protected route inventory; test direct HTTP and browser paths, invalid/expired sessions. | E2E results for each protected route/API and reviewed access map. |
| Server-side authorization — users lacking account-management permission cannot create/edit/delete through UI or direct API. | Appendix C; AUTH-02/ACC-02; R1 | UI/routes check permission; **full direct API and DB role evidence insufficient**. | Actual-role tests for each operation plus effective ACL/RLS review. | Denied UI/API/database operations cause no data change; authorized use works. |
| Journal balance validation — unbalanced journal rejected before posting with clear message. | Appendix C; JE-02; R1 | Validator and posting checks/test source exist; **implemented in source, DB integration evidence incomplete**. | Prove persisted, direct-role, concurrent and user-visible behavior. | Create/submit/post tests demonstrate rejection and clear message; no partial write/post. |
| Account-history integrity — referenced accounts handled under approved deactivation/deletion policy. | Appendix C; ACC-03; R1 | API check/FK protect hard deletion; **partial, policy unresolved**. | Institutional lifecycle policy and direct DB edge cases. | Approved policy linked to tests for references, deactivation, posting and reporting. |
| Auditability — reviewer can identify who performed sensitive action and when. | Appendix C; AUD-01; R1/R2 and all operational streams | Actor/time recorded in covered rows; **partial, no universal coverage/retention evidence**. | Approve event list, reviewer access, actor assurance, retention and payload. | Reviewer scenario and audit test matrix covering sensitive approved operations. |
| Ledger consistency — posted transaction represented consistently in journal and ledger. | Appendix C; GL-01; R1/R3 | GL filters posted entries and unit/API tests exist; **partial, no full DB post-then-read journey identified**. | Integration test and correction/reversal behavior. | Persisted journal and ledger entries/totals reconcile exactly for approved cases. |
| Tested recovery — documented backup restored in controlled environment. | Appendix C; OPS-01; R2/R10 | No backup/restore artifact; **missing/unverified**. | Approved recovery targets/procedure; controlled restore. | Restore drill report, measured result and owner/independent acceptance. |
| Authorized finance UAT — representatives confirm agreed scenarios. | Appendix C; cross-cutting, especially R10 | No UAT sign-off found; **outstanding**. | Identify authorized participants, approved scenarios and defect handling. | Signed/evidenced UAT per approved scenario/requirement; no developer-test substitution. |

## 8. R1–R10 workstream governance register

“Planning may begin” means preparing the next comprehensive workstream master plan after R0 review; it does not permit implementation. All workstream plans must name approved requirement IDs and blockers.

| Workstream | Purpose and included capabilities | Exclusions | Prerequisites / technical dependencies | Institutional / project-owner decisions | Acceptance evidence | Premature-proceeding risks | Planning / implementation posture |
|---|---|---|---|---|---|---|---|
| **R1 Accounting Controls and Authorization Closure** (Intended) | Close evidence and implementation gaps in auth/permission enforcement, COA lifecycle, journal context/balance/transitions/correction, period controls, audit and DB invariants. | No guessed approval hierarchy, reversal policy, accounting rules or extra domain module. | Existing Supabase session/RBAC/RLS and accounting schemas; full role/object baseline; R0 requirement decisions. | Institution: COA retirement, journal states/reversal, period and delegation rules. Owner: priority and whether technical hardening split into safe slices. | Requirements AUTH-01/02, ACC-01/02/03, JE-01…04 and AUD-01 meet approved criteria; actual-role API/DB tests; independent accounting/security review. | Data corruption, unauthorized posting, historical account breakage, false audit assurance. | Planning may begin after R0 review; coordinate planning with R2. Implementation only after full R1 plan approval and policy-dependent gates. |
| **R2 Operational Safety Foundations** (Intended; planning parallel R1) | Early environment separation, credential custody, migration/release governance, backup/restore, monitoring, incident response, access/security review, retention, reliability/performance planning. | No invented hosting, backup frequency, RPO/RTO, retention or SLA; no production access by default. | Existing migrations/config and known manual `psql` history; identify operations owners and environment boundaries. | Institution/operations: hosting, objectives, retention, incident roles, deployment authority. Owner: priority and accepted control scope. | OPS-01/02 evidence; controlled restore; migration ledger/governance proof; security/monitoring/incident exercises and approved runbooks. | Data loss, uncontrolled schema changes, unnoticed incidents, credential exposure or false “production ready” claim. | Detailed planning may begin in parallel with R1 after R0 review. Independent non-production planning can start early; production release blocked until R2 controls verified and R10 passed. |
| **R3 Financial Reporting and Reconciliation** (Intended) | Trial balance, GL/account activity/period reports, financial statement foundations and exports as approved, reconciliation to posted records. | No converting planned budgets/commitments/liabilities to actuals; no unsupported report totals. | R1 posting/period/correction semantics; current posted-only GL. | Institution: report definitions, period, opening balances and statements. Owner: desired reports and priority. | REP-01 and approved reports reconcile to journal/ledger; exact decimal/output tests; finance review. | Misstatement or report users relying on incomplete GL totals as TB/statements. | Planning after R1 control model is stable; implementation depends on R1 foundations and report-definition approval. |
| **R4 Organizational Master Data and Access Governance** (Conditional) | If selected: authoritative unit catalog, steward/import/maintenance, identity mapping, membership and effective assignment semantics, approved scoped access. | No inferred hierarchy inheritance, approval authority, real data loading or membership-as-permission. | Current B1 empty, immutable ID/version structures; identity and permission architecture. | Institution: org source, staff crosswalk, effective dates, acting/multiple assignments and access rules. Owner: whether organizational data is in desired product. | Authoritative-source reconciliation, historical/current assignment proofs, denied cross-unit access tests, privacy/security review. | Wrong ownership, unauthorized disclosure or approvals; schema design locking in false org structure. | Conditional planning may proceed as decision discovery; implementation blocked until requirements/data authority approved. |
| **R5 Operational Budget Management** (Conditional) | If selected: budget owner/structure, plan/approval, funding allocation, availability, reservations, commitments, release and actual reconciliation. | Planned Budget read-only surface is not full management; no event formula or accounting posting guessed. | R1 controls; R4 if unit-based ownership; existing `budget_lines`; R3 definitions. | Institution: owner/funder, allocations, year rules, approval, availability/reservation/commitment/release/actual semantics. Owner: confirm budget module scope. | Independent budget ledger reconciliation; concurrency and lifecycle tests; no draft side effect; finance approval. | Overcommit, double counting, confusing plan with cash/actuals, cross-unit misattribution. | Conditional. Planning can gather decisions; implementation only after institutional semantic contract and dependencies. |
| **R6 Procurement Lifecycle** (Conditional) | If selected: requisitions/lines, review/approval, sourcing/evaluation/award/contracts, PO lines/lifecycle, receiving/acceptance; preserve suppliers/draft PO base. | No assumed procurement methods, thresholds, delegations, UOM/tax/price rules; no AP/payment within this workstream unless explicitly approved; do not treat receipt as payment. | R1; R4 for owner/access; R5 if budget controls used; existing supplier/PO/RLS/audit. | Institution: applicability, rules/methods/thresholds, evidence/authority, PR/PO cardinality, lines, receipt and segregation. Owner: which lifecycle parts are required. | Approved transition/actor matrices; RLS/API bypass testing; lifecycle/audit/quantity reconciliation; procurement UAT. | Unauthorized award/spend, false budget commitment, contract/receipt ambiguity or legal noncompliance. | Conditional. Planning can be scoped after owner confirms intent; implementation blocked on institutional decisions/dependencies. |
| **R7 Payables, Payment and Cash/Bank Controls** (Conditional) | If selected: supplier invoices/matching/liability, payment authorization/execution/settlement, cash/bank records and reconciliation, accounting integration. | No assumed tax/withholding, bank integration, “paid” status, automatic posting or financial delegation. | R1/R2; R5 funding if applicable; R6 approved PO/receipt; R3 reporting. | Institution: recognition/matching/tax, payment actors/segregation, settlement/bank evidence, bank reconciliation process. Owner: confirm scope and integrations. | Invoice duplicate/matching tests; no unbalanced posting; payment confirmation evidence; bank-to-book reconciliation; treasury/finance UAT. | Irreversible cash movement, duplicate payment, liability misstatement, maker-checker failure. | Conditional. Planning only after owner confirms direction; no implementation before approvals/integration boundary. |
| **R8 Receivables and Collections** (Conditional) | If selected: approved receivable sources, billing/charges, collection/allocation, adjustments/refunds and reporting/accounting. | No assumption student finance, tuition, customer workflows, revenue recognition or collection authority. | R1/R2/R3 and approved source/integration. | Institution: whether needed, source of record, charging/recognition/refund policy and owners. Owner: product inclusion decision. | Approved subledger-to-GL reconciliation, duplicate/allocation/refund tests, privacy review and UAT. | Unapproved charges, misapplied funds, privacy or revenue misstatement. | Conditional exploration only; implementation requires requirements and policy authorization. |
| **R9 Fixed Assets** (Conditional) | If selected: register/classification, acquisition, capitalization, depreciation, transfers, disposals and accounting integration. | No assumed capitalization thresholds, lives, methods, revaluation or impairment. | R1/R2/R3; acquisition data from R6/R7 only if linked. | Institution: asset policy, classes, custodian, useful life/depreciation, capitalization and disposal. Owner: module inclusion. | Asset subledger and physical register reconcile; approved depreciation examples reproduce; disposal/transfer tests; Finance UAT. | Misstated assets/expenses or invented accounting treatment. | Conditional; plan only once owner identifies need; implementation blocked on approved policy. |
| **R10 Integrated Acceptance and Production Release Gate** (Required if production pursued) | Integrate all approved workstreams; end-to-end regression, security, migration-ledger, operational/recovery, UAT, independent closure and go/no-go. | Not a mechanism to waive incomplete scope or claim approval; no production access absent authorization. | Every included workstream complete; R2 operational controls verified; requirement and decision logs current. | Institution: UAT/operational sign-off, release authority, accepted residual risk. Owner: release decision and documented exclusions. | Requirement-by-requirement evidence; integration/reconciliation; successful restore; migration history; security/operations review; UAT; independent audit; explicit release approval. | Premature production exposure, data loss, incorrect ledgers, unowned operational incident. | Gate planning can be designed early; final execution is last. Production release remains blocked until applicable R2 evidence and R10 criteria pass. |

## 9. Institutional decision register

Every item below is **UNRESOLVED — institutional confirmation required** unless a future approved source is linked. Responsible institutional owners are not identified by the repository and are intentionally left unnamed.

| ID/group | Decision required | Consequence if unresolved | Workstreams blocked/affected | Evidence needed |
|---|---|---|---|---|
| INST-ACC-01 Accounting basis and journal policy | Journal context, review/approval stages, posting authority, reversal/adjustment and error correction. | Cannot safely finalize journal lifecycle, reporting adjustments or downstream postings. | R1, R3, R5–R9, R10 | Approved accounting procedures, source authority and effective date. |
| INST-ACC-02 Chart of Accounts lifecycle | Deactivation/retirement/deletion behavior for historical accounts and use/postability rules. | Cannot settle account-history acceptance or future posting treatment. | R1, R3 | Approved lifecycle policy and historical reference categories. |
| INST-PER-01 Delegation and segregation | Which actors may create, submit, review, approve, post, reverse, maintain master data, execute payments and audit. | Permission names cannot establish real authority or maker-checker. | R1, R4–R9 | Approved role/action/delegation matrix and separation rules. |
| INST-PER-02 Fiscal-period policy | Fiscal calendar, close/lock authority, reopen/correction and date behavior. | Period workflow and financial reporting period semantics remain incomplete. | R1, R3, R5–R9 | Approved period policy/calendar. |
| INST-ORG-01 Organizational source | Official structure, IDs/types, data steward and update authority. | No authentic unit catalog or ownership assignment. | R4–R6, reporting | Authoritative register and change governance. |
| INST-ORG-02 Staff assignments | Identity crosswalk, effective dates, multiple/acting assignments, corrections and historical access. | No membership-based ownership or unit visibility. | R4–R6 | HR/Admin authoritative data/process and access policy. |
| INST-BUD-01 Budget ownership/allocation | Owner, funding unit, allocation cardinality and cross-unit treatment. | No operational budget ownership or attribution. | R5–R7 | Approved budget data model and source. |
| INST-BUD-02 Budget events | Availability formula; first reservation; commitment; release/cancellation/partial/year-end; actuals. | Planned value cannot safely drive availability or commitment. | R5–R7, R3 | Approved event definitions and reconciliation rules. |
| INST-PROC-01 Procurement governance | Applicability, procurement method, thresholds, evidence, exceptions, award/contract authority and receiving. | No operational requisition, sourcing, award or PO workflow. | R6/R7 | Controlling Soran University source/decision; no external value assumed. |
| INST-AP-01 Invoice/liability | Duplicate identity, matching, tolerances, taxes, recognition and reversal. | No supplier invoice/liability/accounting flow. | R7 | Finance/Legal approved process and accounting treatment. |
| INST-PAY-01 Payment/bank | Authorization vs execution, signatories, settlement evidence, bank controls/reconciliation, payment reversal. | No payment or cash/bank operation. | R7 | Approved Treasury/Finance controls and integration contract. |
| INST-FX-01 Currency | Source/authority by transaction stage, rate date/snapshot, staleness, correction, rounding and FX gains/losses. | Rate registry cannot be used as an operational selector/converter. | R5–R7, R3 | Approved rate and accounting policy. |
| INST-AUD-01 Audit and records | Sensitive event taxonomy, before/after, reviewer, retention, evidence/document handling and purge. | Audit coverage and retention cannot be claimed complete. | R1/R2/R4–R10 | Approved audit/records policy and access matrix. |
| INST-OPS-01 Recovery objectives | Backup ownership/frequency/retention, encryption, RPO/RTO, restoration acceptance. | OPS-01/AC-RECOVERY not accepted; production gate blocked. | R2/R10 | Approved objectives and operations plan; no values assumed here. |
| INST-OPS-02 Operations/security | Hosting/environment owner, incident response, monitoring/retention, release authority, security review and performance targets. | Production operations cannot be safely accepted. | R2/R10 | Approved operating model and responsible owner. |
| INST-UAT-01 User acceptance | Authorized finance/domain testers, scenarios and sign-off authority. | Developer tests cannot establish institutional acceptance. | R1/R3–R9/R10 | Approved UAT roster/scenarios/sign-off record. |

## 10. Project-owner decision register

These are within project-owner authority, subject to institutional constraints. Current owner decision: use R0–R10 as working project direction, with statuses and sequence shown in §4.

| ID | Owner decision | Current status | Follow-up needed |
|---|---|---|---|
| OWNER-01 Working roadmap structure | Adopt proposed R0–R10 titles/statuses without renaming/merging. | **Confirmed for this working baseline by current mission.** | Keep these identifiers stable in future planning unless owner explicitly changes them. |
| OWNER-02 Priority | Choose among intended R1/R2/R3 work and conditional stream discovery. | **Unresolved.** R1/R2 planning runs in parallel; R2 requirements addressed early. | After R0 review, approve which R1/R2 implementation slice is first; ensure no R2 requirement is deferred beyond production. |
| OWNER-03 Conditional workstreams | Decide whether to explore R4–R9 for product scope. | **Conditional by owner instruction; individual inclusion not approved.** | One decision per stream with rationale, affected institutional owners and scope boundary. |
| OWNER-04 Next phase-plan authorization | Approve preparation of comprehensive phase-specific planning prompt/report. | **Pending owner review of this R0 report.** | Review/correct/approve R0 baseline; then authorize R1 and R2 plan prompts. |
| OWNER-05 Requirement disposition | Confirm which historical Appendix B/C proposals remain desired, revise or defer. | **Not fully resolved.** This report preserves all IDs and current evidence. | For each ID choose approved, retained proposal, deferred, not applicable or superseded; institutional policy still needs proper authority. |
| OWNER-06 Production target | Decide whether and when production release is a project goal. | **Unresolved.** R10 applies if release is pursued. | Confirm intent; this alone does not satisfy institutional/operations approval. |
| OWNER-07 Scope change authority | Confirm process for new requirements and changes. | Recommended process in §13; awaiting owner acceptance. | Approve use of change log and plan re-review requirement. |

## 11. Dependencies and implementation gates

```mermaid
flowchart TD
  R0[R0 baseline and owner review] --> P12[R1 and R2 planning in parallel]
  P12 --> G12[Approve each complete R1/R2 plan]
  G12 --> R1[R1 accounting controls]
  G12 --> R2[R2 operational safety, early stages]
  R1 --> R3[R3 reporting and reconciliation]
  R1 --> R4[R4 org/access, conditional]
  R4 --> R5[R5 budget management, conditional]
  R1 --> R5
  R4 --> R6[R6 procurement lifecycle, conditional]
  R5 --> R6
  R6 --> R7[R7 payables/payment/bank, conditional]
  R1 --> R7
  R1 --> R8[R8 receivables, conditional]
  R1 --> R9[R9 fixed assets, conditional]
  R2 --> R10[R10 integrated acceptance/release gate]
  R3 --> R10
  R5 --> R10
  R6 --> R10
  R7 --> R10
  R8 --> R10
  R9 --> R10
```

### Gates

1. **G0 — R0 review:** owner reviews this baseline and approves corrections/decision process. It is governance, not implementation authorization.
2. **G1 — R1/R2 plan approval:** separate complete plans, reviewed and approved before implementation. R1/R2 planning can proceed in parallel; the user’s exactly-two-prompts rule applies to each actual development phase.
3. **G2 — Institutional semantic gate:** every feature encoding accounting, approval, procurement, organizational, budget, payment, retention or operational policy has traceable approval before implementation/configuration.
4. **G3 — Dependency gate:** no downstream work until upstream data meanings, identities, permissions and accounting event contracts are stable.
5. **G4 — Test/evidence gate:** implementation cannot be marked complete based on source existence alone; tests appropriate to UI/API/database/operations must produce recorded results and pass independent review.
6. **G5 — Production gate:** no release before applicable R2 operational controls, R10 integration/UAT/recovery/security evidence, and separate authorized deployment decision.

## 12. Phase 5 boundary, deferred scope and current safeguards

### Safe scope conditionally complete

The independently audited Phase 5 safe boundary covered:

1. Preservation and local regression of PO draft-only enforcement, empty B1 organizational identity security/integrity and audit-log privilege/immutability protections.
2. One minimal trigger-owned audit event per successful supplier and PO insert.
3. A factual, read-only Planned Budget surface protected by `budget.view`.
4. Factual supplier, PO and exchange-rate register search/filtering, deterministic order, accurate labels and bounded status counts.

Current migrations and route/UI code support these boundaries. The closure audit found no material omission from that agreed safe scope and concluded **conditionally complete within that scope**. This does not close the broad Phase 5 roadmap.

### Deferred and still incomplete

Authoritative unit/staff assignments; requisitions and review/approval; funding-unit attribution; budget availability/reservations/commitments; sourcing/evaluation/award/contracts; PO lines/totals/taxes/discounts/lifecycle; receiving/acceptance; invoices/liability; payment execution/settlement; operational FX and procurement-to-accounting integration; broad workflow reporting remain incomplete or blocked. Each is retained as candidate scope only under R4–R9 and relevant decisions. None is treated as complete or automatically assigned to a workstream merely because it was deferred.

### Limitations not to erase

- Historical local tests do not establish hosted schema/grants/configuration.
- Supabase migration ledger was not demonstrated because migrations were manually applied with `psql` in the reported run.
- Original Planned Budget migration content was not recovered; current migration is reconstructed from contracts.
- Default Turbopack build failed historically on worker-port permission; a prior Webpack fallback passed with warnings; final isolated validation did not rerun build/typegen.
- No institutional UAT, operational acceptance, production deployment or production readiness established.

## 13. Governance rules for all future development

- Each actual development phase requires exactly two comprehensive main Codex prompts: (1) master planning and repository inspection; (2) end-to-end implementation based on the approved plan.
- The planning prompt/report comes first. No implementation begins until the project owner has reviewed and approved the complete plan. Institutional approvals remain separately required for policy matters.
- One implementation prompt must cover the entire approved phase, executed carefully in dependency order. Genuine blockers are reported; scope is not silently reduced.
- No completion claim while approved requirements are incomplete. Every requirement maps to implementation and verification evidence or an explicitly approved exception/deferment.
- Preserve architecture and working functionality; review rather than duplicate existing tables, permissions, ledgers, catalogs and workflows.
- Preserve untracked user work. No staging/deletion/cleanup of user files.
- No commit, push, deployment or remote-state change without explicit owner approval. No hosted Supabase/production access without explicit authorization.
- Never request, expose or reproduce secrets. Do not inspect env files unless expressly authorized and necessary; report any environment limitation without secrets.
- Keep planning and audit reports under `docs/agent-reports/`; keep terminal output concise.

### Scope changes, blockers and defects

- Record each new/changed requirement with source, owner, impact on data/security/dependencies/acceptance and approval. Reopen/revise the phase plan before implementation if scope changes materially.
- Blocked items remain visible with decision owner **unknown unless evidenced**, blocker and dependency; unrelated approved work may proceed only if coupling is safe.
- Do not make incomplete acceptance criteria pass by developer interpretation. Obtain clarification or authorized documented exception.
- Security/data-integrity defects are triaged promptly and may stop dependent work/release; behavior changes still require appropriate planning and policy authority.
- Independent scope-closure audit compares approved matrix against source, migrations, tests and actual results, and preserves limitations.

## 14. Risks and controls

| Risk | Consequence | Control/gate |
|---|---|---|
| Confusing owner’s working direction with University approval | Unauthorized policy encoded as application behavior. | Explicit authority labels; institutional decisions remain unresolved until evidence/authority recorded. |
| Repository phase labels treated as original roadmap phases | Operational readiness appears complete when budget schema exists. | Use R0–R10 consistently; preserve original/repo numbering mismatch. |
| Implementing conditional R4–R9 too early | Incorrect ownership, approvals, budget or financial state. | Institutional semantic gate and dependency map. |
| R2 postponed until final release | Unsafe design, no recoverability, uncontrolled change/incident response. | R2 plans in parallel with R1; early migration/environment/recovery controls; release hold. |
| Trusting application checks without database boundary | Direct client bypass of financial permissions/invariants. | Effective grants/RLS tests under actual roles, not UI evidence alone. |
| Treating planned budget as availability/commitment | False available funds or commitments. | Label and model planned values separately; require approved event semantics. |
| Treating audit table as complete audit/monitoring | Missing sensitive events or retention/security response. | Separate audit event coverage from monitoring, retention and incident response. |
| Build/migration history gaps | Undetected deployment differences or unavailable release path. | R2 migration ledger verification, build resolution and environment-specific evidence. |
| Overstating historical tests | False current or hosted assurance. | Mark historical run versus current rerun; no tests run in R0. |
| Conditional workstreams become implicit commitments | Scope grows without domain owner or approved need. | Owner decisions per stream; no module implementation from navigation/permission labels. |

## 15. Explicit exclusions and non-authorized activities

This R0 baseline does not:

- Approve University accounting, procurement, HR, budget, payment, audit, retention, security or operations policy.
- Declare any conditional R4–R9 workstream included as an unconditional implementation commitment.
- Declare the system production-ready or authorize release.
- Promote deferred Phase 5 work to complete or automatically map it to a future phase.
- Authorize hosted Supabase or production access, credentials, deployment or data modification.
- Authorize implementation of R1, R2 or any other feature; only subsequent planning is permitted after owner review.
- Set thresholds, delegations, retention durations, backup frequency, RPO/RTO, performance targets or system-of-record ownership.

## 16. Recommended next mission

After the owner reviews and approves/corrects this R0 baseline, prepare the **R1 Accounting Controls and Authorization Closure** master planning mission and the **R2 Operational Safety Foundations** master planning mission in parallel. Each plan must inspect current state at that future time, reconcile its requirements, define full scope, decisions, dependencies, implementation order, tests, acceptance and independent review. Do not prepare an implementation prompt until the corresponding plan is reviewed and approved.

R1 planning must not assume reversal, account-retirement, approval or period policies. R2 planning must identify operations owners and required targets without supplying invented values. If a critical operational control is discovered, the owner may prioritize its implementation after plan review; this does not waive the two-prompt process.

## 17. Final governance conclusion

R0 establishes R0–R10 as the project owner’s working roadmap structure and records the required dependency order, statuses and gates. It preserves the original five-phase advisory roadmap divergence and the limited conditional Phase 5 closure. Appendix B and C proposals are traceable to current implementation evidence; gaps, decisions and acceptance evidence remain explicit. R4–R9 are conditional; R10 is required if production release is pursued; no production release is currently authorized or established as ready.

**This report is a planning/governance baseline, not University policy approval, institutional sign-off, implementation authorization, or production authorization.** The next required action is project-owner review and approval or correction of this R0 report.

**Mission boundary:** read-only repository inspection except for creation of this report. No application/configuration/test/migration files, database state, Git history, branch, staging, remote state, hosted Supabase, production service or secret was changed or accessed. No tests were run.
