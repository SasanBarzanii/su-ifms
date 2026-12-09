# Phase 5 Official-Source Evidence Review

## Purpose and scope

This report records research notes supplied for the SU-IFMS Phase 5 organizational, HR/personnel, audit, and expenditure context. It explains how those notes may inform architecture and the institutional decision register without turning them into University policy or master data.

**Checkpoint:** `e6b036f` on `dev/phase-5-procurement-expenses`.

This is a documentation-only evidence report. It does not change schema, application behavior, the institutional decision register, organizational data, memberships, budgets, or procurement workflows.

## Evidence provenance and verification limitation

The underlying PDF/XLSX evidence is not checked into the repository. The findings below are **user-provided research notes reportedly derived from files in the Soran University KAAE FC Document Portal**, pending independent repository-accessible source verification. I did not independently open or inspect these source documents in this task.

Accordingly:

- Statements about document contents are phrased as reported findings, not as independently verified facts.
- The reported source context may strengthen an architectural direction or clarify what evidence should be requested, but it does not establish an approved SU-IFMS operational rule.
- No file is copied into the repository, and no document-derived organizational chart, staff record, expenditure classification, or account code is loaded as application data.
- The institutional decision register is not modified by this report.

## Reviewed source-file inventory

The supplied notes identify these files and portal collections:

| Collection | Reported source filename | Scope described in the notes |
|---|---|---|
| FCE 04 — Organizational Structure and Institutional Governance | `FC04-E02.1_Soran_University_Organizational_Structure_Approval_and_Charts.pdf` | Organizational-structure approval chain, implementation order, effective date, and structure charts |
| FCE 13 — Human Resources Policies and Performance Evaluation | `FC13-E01.2_University Service Law Law No.23 (2008)_English from Univesrity of Baghdad Website.pdf` | University-service legal concepts; filename indicates an English copy sourced from the University of Baghdad website |
| FCE 13 — Human Resources Policies and Performance Evaluation | `FC13-E04.1_Employ_Job_Description_HR.pdf` | Soran University HR operational responsibilities |
| FCE 14 — Financial Planning, Budgeting, and Sustainability | `FC14-E05_Internal_and_External_Auditing_English_and_Original.pdf` | Internal/external auditing and financial correspondence/evidence |
| FCE 14 — Financial Planning, Budgeting, and Sustainability | `FC14-E03_Expenditure_2026.xlsx` | Reported 2026 expenditure classification and estimates |
| FCE 14 — Financial Planning, Budgeting, and Sustainability | `FC14-E01_Budget_Three years_Exependiture.xlsx` | Reported multi-year actual and estimated expenditure classification |

The inventory records the filenames as supplied. No contents, personal names, or unnecessary monetary amounts are reproduced here.

## Organizational-structure findings

The notes report that the organizational-structure approval document depicts a formal 2024 approval chain involving Soran University Human Resources in proposing/administering the structure, the Ministry of Higher Education and Scientific Research, and the Ministry of Finance and Economy. The notes further report a ministerial approval/order followed by a Soran University implementation order and a stated effective date for that approved 2024 structure.

The structure is reported to include varied concepts: Presidency, vice-presidencies, faculties, academic departments, directorates, departments, units, centres, and research structures. This supports the need for an extensible model that does not encode a fixed list of institutional categories or fixed-depth academic-only hierarchy.

For historical structure, the notes reinforce the need to distinguish at least three concepts:

- **Approval time:** when the competent authority approved a structure or change.
- **Recording time:** when SU-IFMS captured a version or source assertion.
- **Institutional effective time:** when the University says that structure applies.

These times are not interchangeable. Phase 5B.1's `recorded_at` remains recording provenance only; the reported 2024 effective date does not establish a general rule for future structures. The notes do not establish that every later creation, rename, move, merger, split, or retirement must use the same approval chain or effective-date process.

The chart itself must not be loaded as the canonical SU-IFMS organization master. It remains source evidence pending confirmation of the authoritative data source, unit identifiers/types, completeness, and controlled update process.

## HR and personnel-governance findings

### University-service legal context

The supplied notes report that the University Service Law document contains concepts involving university-service employees; appointment and reappointment; academic, technical, and administrative staff; administrative assignments; transfers between educational institutions; assignments to government departments; and managerial/administrative positions.

This is useful context for keeping distinct data concepts distinct: organizational membership, employee category, job title/position, administrative assignment, managerial responsibility, delegation, and RBAC capability are not synonyms. A person holding a position or receiving an administrative assignment does not, from these notes alone, acquire financial authority in SU-IFMS.

The source provenance requires caution: the filename describes an English copy from the University of Baghdad website, although the file was reportedly present in Soran University's official FC collection. The supplied notes do not independently establish the legal text's authoritative version, translation status, current applicability, or local implementation. It does not establish Soran University's current membership source, access rules, or SU-IFMS authorization model.

### Soran University HR operations

The HR job-description document is reported to assign HR responsibilities including maintaining staff data and personnel/contract files; updating academic and administrative employee lists; processing appointment, commencement, transfer, reassignment, leave, return, retirement, suspension, and reinstatement events; producing staffing statistics; digitizing staff information in an identified external/ministerial system; and keeping attendance-related records.

This makes Soran University HR a strong candidate stakeholder and possible custodian/source for organizational membership data. It does **not** establish:

- a formal SU-IFMS user-to-unit membership data contract;
- that the external/ministerial system is authoritative for SU-IFMS memberships;
- exact membership start/end semantics or how any listed HR event maps to a membership event;
- simultaneous-membership or primary-unit rules;
- which HR event creates, changes, or terminates SU-IFMS membership;
- an approved synchronization/import process or who may authorize it;
- that job title, position, administrative assignment, or manager status grants financial authority.

Therefore the Phase 5B.2 **DEFER** recommendation remains unchanged. HR's reported responsibilities identify a strong party to consult, not a resolved membership source or operational contract.

## Financial-control and audit findings

The internal/external auditing document is reported to contain financial correspondence and evidence involving Soran University Finance; expenditure/budget functions; treasury/government accounting functions; periodic trial-balance or accounting evidence; expenditure/disbursement requests; account references; signatures, stamps, routing/referral markings; and an amended monetary amount in one document. No amount or personal name is reproduced here.

This reported evidence supports preserving documentary provenance and externally reviewable financial evidence. It also supports separation among budget, accounting, authorization, disbursement, settlement, and external review. A visible amended amount is a reason to preserve corrections/amendments as history rather than silently overwriting values.

It does not establish whether Internal Audit performs pre-review, post-audit, or both; the University's accounting basis; a complete digital approval route; who may authorize or execute payments; or a procurement audit-event taxonomy. It cannot be used to infer roles, permission assignments, or approval order.

## Expenditure classification and multi-year reporting findings

The supplied workbook notes report a hierarchical expenditure classification with these levels:

`Asset Type → Expenditure Type → Chapter → Item → Category → Category Details`

The multi-year workbook is reported to distinguish actual expenditure for fiscal years 2023, 2024, and 2025 from estimated expenditure for fiscal year 2026. The workbooks reportedly contain procurement-relevant groupings such as supplies, stationery, laboratory supplies, fuel, electricity, maintenance, equipment, computers, consultancy, printing, internet services, furniture, and protective materials. These are examples of reported workbook content, not active SU-IFMS catalog entries.

The notes also report fractional estimated values, a `Currency Exchange Loss` classification, and no visible organizational-unit owner dimension in the reviewed workbook structure.

This supports considering a richer expenditure-classification dimension than a single free-text budget description; separating actual expenditure from estimated/planned figures; keeping accounting/expenditure classification distinct from organizational ownership; and ensuring future monetary representation does not assume whole-IQD internal arithmetic. The reported FX-loss category indicates that a classification label exists in the workbook; it does not define the recognition or posting rule.

The workbooks do **not** establish that they are the authoritative chart of accounts, that every listed category remains active, or that their hierarchy maps to the repository's `chart_of_accounts`. Estimated expenditure is not necessarily an approved budget. The absence of a unit-owner field in the reviewed workbook does not prove budgets lack organizational owners. Fractional estimates do not establish accounting/posting precision. No FX posting rule, year-end lapse/carry-forward policy, or budget-owner design can be inferred.

## Architecture decisions strengthened by the evidence

Subject to verification of the source files, the notes strengthen—but do not operationally resolve—the following directions:

- Organizational types should be data-driven, and hierarchy should be generic and variable-depth. Do not hard-code categories or seed the reported chart.
- Stable unit identity and immutable structural snapshots are appropriate. Approval, recording, and institutional effective times must remain distinct; `recorded_at` must not be treated as effective time.
- Organizational membership, employee category, job title/position, administrative assignment, manager/delegation, and RBAC capability must remain separate concepts.
- HR is a strong candidate stakeholder/source custodian for membership governance, but no feed or membership semantics are yet approved.
- Financial classifications and organizational ownership should remain separate dimensions. The workbook's reported expenditure hierarchy should not be copied into `chart_of_accounts` without Finance confirmation.
- Actual expenditure and estimated/planned values should not be conflated. Fractional estimates caution against assuming whole-dinar calculation precision.
- Financial evidence should preserve document provenance and correction history. The reported audit material supports external reviewability, but does not specify the digital audit event model.
- A `Currency Exchange Loss` classification supports keeping future architecture capable of representing FX-related accounting classification, but no recognition, calculation, or posting behavior is established.

## Decision-register mapping

Each status below is one of the required evidence-impact categories. “Strengthened” means the research notes support an architectural concern or direction only; it does not mean an institutional operating rule is resolved.

| Decision | Evidence impact status | What the notes add | What remains unresolved |
|---|---|---|---|
| **ORG-01 — Authoritative organizational source** | **partially clarified but still unresolved** | HR is reported to participate in proposing/administering structure; a formal approval chain is reported. | Which office/system is the authoritative machine-readable source, who certifies updates, data completeness, and controlled loading. |
| **ORG-03 — Unit-type governance** | **strengthened by source-backed context** | The reported structure contains varied academic, administrative, unit, centre, and research concepts. | Initial types, catalog custodian, approval to add/change a type, and type-specific rules. |
| **ORG-04 — Unit-change authority** | **partially clarified but still unresolved** | A formal 2024 approval and implementation chain is reported, with HR participation. | Whether and how that chain applies to future changes, other change classes, delegated authority, and required audit evidence. |
| **ORG-05 — Organizational effective dates** | **partially clarified but still unresolved** | An explicit effective date is reported for the approved 2024 structure, alongside approval and implementation orders. | General date/time convention, time zone, retroactive corrections, and whether future changes use the same rule. |
| **ORG-09 — Membership source** | **partially clarified but still unresolved** | HR is reported to maintain employee data/lists and process personnel events; it is a strong candidate stakeholder/custodian. | Authoritative membership source, data contract, mappings from HR events, certification, and synchronization process. |
| **ORG-12 — Membership validity semantics** | **partially clarified but still unresolved** | HR events that may affect staff records are reported, including transfer, reassignment, leave, return, retirement, suspension, and reinstatement. | Which event affects unit membership, valid-from/to meanings, boundaries, timezone, future dates, and access evaluation. |
| **ORG-14 — Membership administration** | **partially clarified but still unresolved** | Reported HR duties make HR a credible candidate administrator/source stakeholder. | Authority to assign/correct memberships, approval controls, self-assignment prohibition implementation, and audit responsibilities. |
| **ORG-15 — Manager/member/delegate distinction** | **strengthened by source-backed context** | Reported legal concepts distinguish staff categories, assignments, transfers, and managerial/administrative positions. | SU-IFMS appointment/delegation model, scope, duration, financial authority, and role assignments. |
| **ORG-16 — Hierarchy and descendant access** | **unchanged and unresolved** | The chart is reported to show organizational hierarchy and varied branches. | Whether hierarchy grants access; no source note establishes access inheritance. Default remains no inherited access. |
| **BUD-01 — Organizational budget owner** | **partially clarified but still unresolved** | The reviewed workbook is reported to show no visible unit-owner dimension. | Whether budget allocations have unit owners, whether owner differs from requester, and cardinality. Absence in the workbook is not proof of no owner. |
| **BUD-02 — Budget ownership model** | **partially clarified but still unresolved** | A multi-level expenditure classification is reported, separate from any shown organizational-owner dimension. | Whether owner belongs on `budget_lines` or separate allocation records; mapping and allocation cardinality. |
| **BUD-07 — Year-end treatment** | **unchanged and unresolved** | Actual years 2023–2025 and estimated 2026 are reportedly distinguished. | Lapse/carry-forward, open commitment handling, fund-specific year-end rules, and approval requirements. |
| **FIN-01 — Accounting basis** | **unchanged and unresolved** | Periodic accounting/trial-balance and treasury evidence are reportedly present. | Recognition basis and event rules for procurement, receipt, invoice, FX, and payment. |
| **FIN-02 — Chart-of-accounts governance** | **partially clarified but still unresolved** | A hierarchical expenditure classification is reported. | Whether it is the authoritative chart, mapping to repository `chart_of_accounts`, account governance, and permitted posting accounts. |
| **FX-06 — IQD rounding** | **strengthened by source-backed context** | Fractional estimated workbook values are reported. | Storage/calculation precision, rounding stage/mode, and any adjustment account. Estimates do not establish posting precision. |
| **FX-08 — FX difference treatment** | **partially clarified but still unresolved** | `Currency Exchange Loss` is reported as an expenditure classification. | FX recognition trigger, calculation, favorable/adverse treatment, account mapping, funding, and posting policy. |
| **AUD-02 — Procurement audit events** | **strengthened by source-backed context** | Financial documents reportedly contain routing, signatures/stamps, account references, disbursement requests, and an amendment. | Digital procurement event taxonomy, before/after payload, audit access, retention, and implementation controls. |
| **AUD-04 — Internal Audit pre/post review** | **unchanged and unresolved** | An internal/external auditing document is reported, showing financial evidence and correspondence. | Whether Internal Audit pre-reviews, post-audits, or both, selection criteria, and any workflow gate. |

No listed decision is marked resolved.

## Decisions that remain unresolved

The supplied notes do not settle the authoritative organization or membership master, stable official identifiers, type governance, future change approval chains, organization/member effective-time rules, membership multiplicity or primary unit, membership source/process, unit access scope, manager/delegation authority, budget ownership, budget model, year-end behavior, accounting basis, chart-of-accounts governance, FX rounding/posting, procurement audit events, or Internal Audit review timing.

The notes also do not establish a production procurement authority matrix, PR workflow, membership-based authorization, budget reservation timing, accounting treatment, retention schedule, or permission-to-role assignments. These remain institutional decisions.

## Phase 5B.2 status

**Phase 5B.2 remains deferred.** HR responsibilities in the supplied notes make HR an important stakeholder and a plausible membership-data custodian, but do not provide an approved SU-IFMS membership source contract or valid-time semantics. A non-temporal membership row still cannot safely answer whether a user is currently authorized or was a member at a transaction date. Do not create membership records or use membership for PR authorization until the source, stewardship, effective semantics, and access policy are approved.

## Recommendations for a later controlled decision-register update

After the source files and their authority are independently verified through an approved repository-accessible process:

1. Record provenance precisely: portal collection, exact filename/version/date, issuing/approving office where shown, language/translation source, and verification date.
2. Attach only the minimum relevant excerpts or references needed to support a decision; do not copy whole source documents or personal data into the decision register.
3. Update ORG-01/03/04/05/09/12/14/15, budget/finance, FX, and audit items with “source-backed context” and a clear statement of what remains a University decision.
4. Keep source-backed context separate from approved policy. A source may resolve a register item only when it gives the complete operational rule needed for SU-IFMS and the responsible University authority confirms it applies to the system.
5. Preserve the Phase 5B.2 DEFER recommendation unless an approved membership source, time semantics, administration process, and authorization contract are supplied.

No decision-register changes are made by this report.

## Source-handling and privacy notes

- The listed PDFs/XLSX files were not copied into the repository.
- This report avoids staff names and specific monetary amounts because they are unnecessary to the architecture questions.
- Workbook categories are described only as reported examples; no expenditure, account, or organization data is seeded.
- The service-law filename's stated University of Baghdad English-copy provenance is retained as a caution; no legal conclusion is drawn from the reported translation.
- Do not use public or portal organizational charts as a machine-readable SU-IFMS master without an approved source, completeness check, and controlled update process.

## Stop condition

This report records the supplied research notes and their bounded architectural implications. It does not independently verify the source files or decide University policy. Stop after this report; do not modify the institutional decision register, plans, schema, code, tests, configuration, or external systems.
