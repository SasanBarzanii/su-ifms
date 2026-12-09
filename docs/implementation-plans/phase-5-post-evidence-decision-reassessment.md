# Phase 5 Post-Evidence Decision Reassessment

## Purpose and current checkpoint

This document reassesses the open institutional decisions after the official-source evidence review. It does not change the decision register or authorize implementation.

- **Checkpoint:** `56a8213`
- **Branch:** `dev/phase-5-procurement-expenses`
- **Current foundation:** supplier and draft PO register; IQD/USD currency catalog and append-only exchange-rate source registry; empty Phase 5B.1 organizational identity/type/version tables.
- **Not present:** PRs or lines, organizational memberships, organizational financial ownership, budget allocations by unit, operational FX-rate selection, procurement workflow, or procurement-specific audit events.
- **Phase 5B.1 security:** all three organizational tables have forced RLS, no client policies or grants, no API/UI, and no seeded rows/types or permission/role assignments. `recorded_at` is provenance only.

The consolidated Procurement & Finance specification is approved as architectural direction for planning: PRs are internal requests distinct from supplier POs; eventual submissions have lines; budget control and auditability are eventual requirements; IQD is base/reporting currency and IQD/USD are initial transaction currencies. It leaves operational workflow, authority, accounting, budget, and FX rules to Soran University.

## Evidence impact summary

Repository facts below are based on tracked schema, implementation, and reports. The companion `phase-5-official-source-evidence-review.md` explicitly limits its additional findings: they are **user-provided research notes reportedly derived from official Soran University FC Portal files, pending independent repository-accessible verification**. I did not independently open those PDFs/XLSX files. Treat the notes as source-backed context, not repository facts, verified legal/accounting rules, approved institutional policy, or machine-readable master data.

The notes, if verified, make several questions more concrete:

- The reported organizational approval chain and effective date support keeping approval, recording, and institutional effective time separate. One 2024 process does not establish the rule for every future organizational change.
- Reported HR duties make HR a strong candidate stakeholder/custodian for membership governance, but do not establish a membership source contract, membership-time semantics, or financial authorization.
- Reported finance/audit documents support durable provenance and correction history, but do not establish the accounting basis, approval route, audit checkpoints, or event taxonomy.
- Reported expenditure workbooks show a multi-level classification and distinguish past actuals from estimates. They do not establish an authoritative SU-IFMS classification, a COA mapping, budget ownership, posting precision, or an approved budget.

The evidence strengthens the approved architectural invariant: **Organizational change is data, not schema.** Adding, renaming, re-parenting, retiring, or introducing an approved type must not by itself require a core financial schema change. Historical financial ownership must remain attributable to the context applicable to the original transaction.

## Blocker reclassification

The decision register's P0 label should be read against the stage it names. It does not mean every generic or empty technical foundation is blocked. Phase 5B.1 demonstrates that empty, fail-closed identity/type/snapshot schema can exist without settling production data policy. The reported source notes do not resolve any institutional operating decision below.

| Decision | Reassessment | What it blocks now | What may proceed / remaining evidence |
|---|---|---|---|
| **ORG-01 — authoritative organizational source** | Partially narrowed by reported HR/approval context; unresolved. | Loading/certifying real units and any workflow relying on them. | The empty generic foundation exists. Obtain a confirmed authoritative source, accountable custodian, and controlled update/load process. |
| **ORG-03 — unit-type governance** | Architectural direction strengthened by reported varied structure; initial values and governance remain unresolved. | Seeding real types or operating a type-maintenance process. | The data-driven catalog is implemented empty. Confirm who approves types and initial values before loading them. |
| **ORG-04 — authority for unit changes** | Partially narrowed by a reported 2024 approval chain; future scope and authorities unresolved. | Production create/rename/move/retire operations. | No-authenticated-write foundation remains safe. Confirm which authority applies to each change and required evidence. |
| **ORG-05 — organizational effective time** | A date is reportedly stated for one approved structure; general semantics remain unresolved. | Effective/as-of resolution and financial ownership based on historical structure. | `recorded_at` cannot stand in for this rule. Confirm effective-time boundaries, timezone/date convention, and retroactivity before adding temporal selection. |
| **ORG-09 — membership source** | HR is a plausible stakeholder/custodian based on reported duties; authoritative source and contract unresolved. | Creating production membership assertions or using membership for access. | No membership relation exists. Confirm source, mapping, attestation, and change/reconciliation process. |
| **ORG-12 — membership validity** | Reported personnel events identify cases to discuss; they do not define membership intervals. | Membership-backed current/as-of authorization. | Confirm start/end meaning, boundaries, future and retroactive cases, and authorization evaluation time. |
| **ORG-14 — membership administration** | HR appears a strong candidate participant; appointment and correction authority remain unresolved. | Loading memberships and enabling their maintenance or access effects. | Confirm who assigns/corrects/ends memberships and what approval/provenance is required. |
| **ORG-15 — manager/member/delegate distinction** | Reported legal/HR concepts reinforce that these are separate concepts; no SU-IFMS authority rule is established. | Manager/delegation workflow or authority based on position. | Preserve separation of membership, position, delegation, and RBAC. Resolve authority only before using it in workflow. |
| **ORG-16 — hierarchy and descendant access** | Reported organization hierarchy is contextual only; access inheritance remains unresolved. | Any descendant or parent-derived data access. | Default remains exact-scope/no inherited access. Hierarchy can remain descriptive. |
| **ORG-18 — organizational ownership of financial records** | No source note resolves the owner/cardinality rule. | Unit-owned PRs and budgets, and historical financial attribution to organizational context. | Stable identities/version seam exists, but no transaction references it. Define owner versus requester/funder and snapshot semantics before financial integration. |

**Reclassification:** ORG-01/02/03/05/09/12/14 are blockers to real organizational or membership data and downstream use, not to the already completed empty identity foundation. ORG-04/06/07/08/16/17 are principally blockers to operational changes, historical resolution, or access behavior. No reported evidence justifies relaxing those gates.

## Phase 5B.2 membership status

**Keep Phase 5B.2 DEFER.** Reported HR responsibilities strengthen the case for consulting HR and perhaps verifying the relevant personnel-system records. They do not specify which system is authoritative for SU-IFMS membership, how users map to staff identities, whether membership is simultaneous or primary, which HR events change unit membership, or when access starts and ends.

A non-temporal membership row would still invite downstream code to interpret “recorded pair” as “currently authorized.” Phase 5B.1 `recorded_at` is not an effective-time selector, and the organizational snapshot model cannot answer membership validity. No membership table, seed data, read path, RLS policy, or capability should be added on this evidence alone.

## Purchase Requisition status

**Keep PR implementation blocked for now.** The approved distinction remains: a PR is an internal request, while a PO is the separate supplier-facing record. The requester is a person; the owning unit is an organizational identity; membership is a separately governed relationship; budget classification/ownership is a finance concept; and procurement authority is a capability/delegation concept. None can safely substitute for another.

The planned requester-owned descriptive draft could technically be modeled without organizational ownership, but that would create a user-owned register whose visibility and later transfer to unit ownership are unresolved. It risks an unsafe retrofit of ownership, RLS, history, and audit once the University decides whether colleagues or Procurement may see drafts. The source notes do not reduce that risk. Do not implement descriptive PRs, lines, or permissions until ownership, creator/on-behalf rules, visibility, and required line semantics are resolved together. Preserve the PR plan's open questions on header/line fields, quantity/UOM, numbering, edit/delete behavior, submission, and PR-to-PO lineage.

## Budget and expenditure-classification assessment

### Decisions reassessed

| Decision | Reassessment | Consequence |
|---|---|---|
| **BUD-01 — budget owner** | Reported workbook has no visible unit-owner dimension, but that absence does not settle ownership. | Still blocks unit-aware allocations and availability controls. |
| **BUD-02 — ownership model** | Reported expenditure categories and organizational ownership are separate dimensions; no model is approved. | Do not alter `budget_lines` or add a parallel allocation structure yet. |
| **BUD-03 — first reservation/pre-commitment** | No reported evidence identifies a reservation event. | Still blocks budget-controlled PR/PO behavior. |
| **BUD-04 — commitment event** | Audit correspondence and a loss category do not identify the legally/financially binding event. | Still blocks commitment ledger entries and committed-document FX snapshots. |
| **BUD-07 — year-end treatment** | Reported actual years and an estimate year illustrate reporting distinctions, not lapse/carry-forward rules. | Still blocks year-end automation. |
| **BUD-09 — multiple allocations** | No evidence determines allocation cardinality. | Still blocks split funding; do not add a single `budget_line_id` by assumption. |
| **FIN-02 — chart-of-accounts governance** | Reported workbook hierarchy makes a classification dimension worth investigating, but not authoritative. | Still blocks mapping, seeding, and procurement/budget account integration. |

### Should a policy-neutral expenditure-classification foundation be built?

**No.** The repository already has a hierarchical `chart_of_accounts` with `parent_id`, account codes/names, account types, postability and activity controls, validation helpers, and accounting permission/RLS behavior. Existing `budget_lines` reference that chart by `account_id` and are unique by `(financial_year, account_id)`. A second six-level expenditure catalog would overlap the existing hierarchy and could be mistaken for either a duplicate COA or an approved mapping from workbook labels into accounts. The repository has no approved mapping or requirement that the workbooks become SU-IFMS master data.

The classification notes justify a Finance-led reconciliation exercise, not a new database foundation. Determine whether the workbook hierarchy is a reporting taxonomy, a budget classifier, a source representation of the official chart, or something mapped to the current chart. Also confirm version/authority, current values, and the relation of actuals, estimates, appropriations, and approved budgets. Until then, keep workbook data out of migrations and do not claim that `chart_of_accounts` already matches it.

## Audit, accounting, and FX assessment

| Decision | Reassessment | Technical effect |
|---|---|---|
| **FIN-01 — accounting basis** | Reported trial-balance/accounting evidence demonstrates accounting operations exist, but does not define recognition basis or posting events. | No new journal or expenditure foundation is justified. |
| **FX-06 — IQD rounding** | Reported fractional estimates caution against whole-IQD assumptions, but do not define transaction/posting precision or rounding mode. | Keep existing currency precision foundation; do not add rounding logic or use workbook decimals as policy. |
| **FX-08 — FX difference treatment** | A reported “Currency Exchange Loss” classification is contextual evidence only. | No FX loss calculation, account mapping, gain/loss posting, or recognition trigger. |
| **AUD-02 — procurement audit events** | Reported signatures, routes, disbursement requests, and amendment support evidence preservation. | They do not define a digital event taxonomy. No standalone audit-event schema is justified before lifecycle and retention requirements. |
| **AUD-04 — Internal Audit timing** | The reported internal/external audit document does not say whether Internal Audit performs pre-review, post-audit, or both. | Do not add a workflow gate, auditor approval capability, or audit role. |

These notes inform later workflow, accounting, and audit design; they do not justify a technical foundation now. The existing `audit_logs`/accounting audit helper and exchange-rate audit behavior are not a procurement audit contract. The consolidated specification still requires durable audit evidence as an eventual architectural direction, while event types, readers, retention, and responsibilities remain institutional decisions.

## Candidate next-slice comparison

Ratings: **Value** is architectural value now; **Policy dependency**, **retrofit risk**, and **security risk** are relative risk; **duplicate** identifies overlap with repository structures; **operational progress** estimates direct progress toward a usable Phase 5 workflow.

| Candidate | Value | Policy dependency | Retrofit risk | Security risk | Duplicates existing model? | Operational progress |
|---|---|---|---|---|---|---|
| **No implementation; continue targeted evidence gathering** | Medium: resolves the evidence and authority gaps that determine safe data/workflow boundaries. | Low technical dependency; depends on University evidence and decisions. | Low. | Low. | No. | Indirect, but prevents building the wrong owner, classifier, or authorization model. |
| **Policy-neutral expenditure-classification foundation** | Low before taxonomy purpose/mapping is known. | High: Finance must confirm authority, scope, version, and relationship to COA/budget. | High if later found to duplicate or conflict with COA. | Medium: classification can be mistaken for account/budget authority. | **Yes, likely overlap** with hierarchical `chart_of_accounts`; exact mapping is unknown. | Low without approved data or integration. |
| **PR descriptive foundation without organizational authorization** | Medium for a simple register, but not enough for the approved unit-owned process. | High: requester eligibility, owning unit, draft visibility, line contract, edits and audit remain open. | High: likely owner/RLS/data-history retrofit. | High: broadening visibility or inferring authority from creator is unsafe. | No direct schema duplicate, but it would create a competing user-owned ownership model. | Moderate short-term UI progress; weak and potentially misleading operational progress. |
| **Another small repository-grounded procurement/finance foundation** | Low on current evidence; currency and supplier/PO foundations already exist. | Medium/high for audit, budget, and operational FX extensions. | Medium/high. | Medium/high depending on new access paths. | Likely for classifications; otherwise unclear value. | Low without an approved next operational contract. |

No implementation candidate currently offers sufficient value at low policy, retrofit, and security risk. Phase 5B.1 already supplied the policy-neutral organizational identity seam. The currency catalog/rate registry and PO register are already implemented; extending them into operational selection, commitment, or workflow would cross unresolved policy boundaries.

## Single recommended next action: CONTINUE EVIDENCE GATHERING

Do not select a new implementation slice yet. Conduct a bounded evidence and decision-confirmation step, then update the decision register in a separate, controlled documentation task only after provenance and University approval are clear.

### Smallest evidence gaps and requested sources/functions

1. **Organization and membership:** Independently verify the cited FC04 and FC13 documents, including issuing office, version/date, approval scope, and any authoritative machine-readable source/export. Ask Administration/HR and IT/system administration to identify the source owner, stable identifiers, membership event mapping, assignment authority, multiplicity, and effective-time rules. Ask Finance/Procurement which unit ownership and historical snapshot facts their records require. The reported chart and HR job description alone are insufficient.
2. **Expenditure classification and COA:** Have Finance/Budget and Accounting identify the authoritative chart/classification source, explain what the reported workbook hierarchy represents, and provide an approved mapping or confirm that no mapping exists. Confirm how actuals, estimates, appropriations, and approved budgets differ, and how classification relates to current `chart_of_accounts` and `budget_lines`.
3. **PR ownership and visibility:** Ask Procurement/General Contracts, Administration/HR, Finance, IT security, and Internal Audit to decide requester eligibility, owning-unit rule, on-behalf creation, draft audience, draft edit/correction, and the audit evidence required. This must distinguish capability, membership, unit ownership, budget allocation, and procurement authority.
4. **Workflow gates:** Ask Finance/Budget and Procurement/General Contracts to identify reservation and commitment events, PR-to-PO split/aggregate lineage, and the stage at which an FX snapshot is required. Ask Finance/Accounting and Internal Audit to settle the related accounting recognition, audit-event, review timing, and retention questions before those systems are designed.

Source verification should record document title/issuer, version or date, provenance/translation status, and the relevant approving University function. Do not copy personal data or load organizational/classification rows as production configuration as part of this evidence step.

### Exact boundaries of the next action

- No migrations, schema, application code, tests, permission catalog changes, role assignments, UI/API, data imports, or hosted/production changes.
- No organizational or expenditure-classification seeds; no COA mapping inferred from workbooks.
- No membership implementation, PR descriptive register, budget ownership/reservation, operational FX selection, accounting posting, or audit workflow.
- The work product should be verified source references and answered institutional decisions sufficient to reassess the next narrow implementation plan. If the evidence does not resolve ownership/authority semantics, continue to defer affected workflows.

## Stop condition

Stop after this reassessment document. The recommendation is **CONTINUE EVIDENCE GATHERING**, not implementation approval. Keep Phase 5B.2 deferred and PR development blocked pending authoritative membership, ownership, visibility, and line/workflow decisions. Reopen implementation planning only when the bounded evidence step supplies the applicable institutional rules; preserve all unresolved-policy boundaries meanwhile.
