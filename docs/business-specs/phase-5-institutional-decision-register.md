# SU-IFMS Phase 5 Institutional Decision Register

**Audience:** Soran University Finance, Administration, Procurement/General Contracts, Internal Audit, IT/system administrators, and relevant University leadership.

**Purpose:** A decision log of institutional rules needed to move Phase 5 procurement and finance work safely from technical foundations toward operational workflows. It translates implementation dependencies into questions for University decision-makers. It records no decisions on their behalf.

## How to use this register

Each item has a unique ID, priority, question, reason, options where useful, a safe current direction, the University function that should provide or approve the answer, implementation impact, whether it blocks work now, and evidence/status labels.

### Priority definitions

- **P0 – Blocking now:** Cannot safely implement the next foundational slice without the answer.
- **P1 – Needed before related workflow goes live:** Architecture may proceed, but the related production workflow must remain disabled until resolved.
- **P2 – Configurable/deferred:** The design should accommodate the decision; development need not stop now.

“Blocking now” distinguishes whether foundational work must stop from whether later operational use must stop. A P1 item can affect architecture today while still allowing a non-operational foundation to proceed.

### Evidence/status labels

- **Verified repository fact:** Explicitly represented in checked-in schema, code, tests, or reports.
- **Source-backed context:** Supported by an official/public source or the consolidated specification's research context; not itself an SU-IFMS operating rule.
- **Approved SU-IFMS architectural decision:** Direction approved for technical planning; does not settle operational policy.
- **Unresolved institutional policy:** Requires a University authority to decide; no answer is inferred here.

The consolidated Procurement & Finance specification is marked **approved for technical planning only**. Its architectural directions are distinguished from unresolved institutional values below. Public University pages are contextual evidence, not an approved machine-readable organization master. No public organization-chart rows should be loaded into SU-IFMS as configuration without an approved source and controlled process.

## Repository and source baseline

- The repository defines suppliers and supplier-facing draft Purchase Orders (POs), IQD/USD currency support, and an append-only exchange-rate source registry. It has no Purchase Requisition (PR), PR-line, organization-unit, or user-to-unit membership schema.
- Existing `profiles` hold display name and language; `roles`/`user_roles` grant permissions through `permissions`. These roles are capabilities, not organizational memberships. `budget_lines` associate financial year, chart-of-accounts account, and planned amount, but have no organizational owner.
- Phase 5 plans report that procurement, budget, accounting/FX, approval, and payment behavior remains deferred where policy is unresolved. Local currency-migration validation was performed in a disposable database; hosted Supabase was not modified.
- Official Soran University [organizational-chart page](https://main.soran.edu.iq/about/organizational-chart) describes the Presidency, three Vice-Presidencies, faculties and departments, the Scientific Research Centre/centres, and administrative directorates, including administrative and financial structures. The official [About page](https://main.soran.edu.iq/about) states five faculties and a research centre and describes scientific departments. These pages show organizational variety, but may change and do not establish official identifiers, complete records, effective dates, reporting rules, or financial authority.

## A. Organizational structure and membership

### ORG-01 — Authoritative organizational source of record

- **Priority:** P0 – Blocking now.
- **Question for Soran University:** Which University office or approved system owns the authoritative organization structure for SU-IFMS, and who certifies each initial and changed structure before it is loaded?
- **Why SU-IFMS needs the answer:** PR ownership, access scope, budget responsibility, and reporting need a trusted unit list; public web pages are not an operational master.
- **Options to consider:** A University-owned HR/administrative system feed; a controlled export from an officially appointed custodian; or a named administrative process with documented approvals.
- **Current direction:** No organizational records or memberships are seeded until the source, owner, and load/change control are confirmed.
- **University function:** Administration/HR and IT/system administration, with Finance and Procurement confirming financial scope; leadership designates the accountable source owner.
- **Implementation impact:** Determines onboarding/import, reconciliation, data provenance, and who may change unit and membership records.
- **Blocks:** Blocks an authoritative organizational foundation with real data and unit-scoped PR creation. Generic schema planning can proceed only if it does not presume source semantics.
- **Evidence/status:** **Verified repository fact:** no organization/membership source or seed exists. **Source-backed context:** official public organization chart exists. **Approved SU-IFMS architectural decision:** authoritative, controlled, data-driven organization is required. **Unresolved institutional policy:** source and custodian.

### ORG-02 — Stable official unit identifier

- **Priority:** P0 – Blocking now.
- **Question:** What official identifier uniquely and persistently identifies each organizational unit, and can it change when a unit is renamed or reorganized?
- **Why:** Financial records need stable ownership references independent of names and mutable codes.
- **Options:** A permanent ID from the authoritative source; or a SU-IFMS UUID mapped to a stable source-system key. Treat display/code changes separately from identity.
- **Current direction:** Use an internal immutable UUID and retain an external source key where available; never reuse an identity for a different unit. Confirm the official mapping before loading records.
- **University function:** Organizational source custodian with IT/system administration.
- **Implementation impact:** Defines deduplication, synchronization, foreign keys, and historical attribution.
- **Blocks:** Blocks loading real units and safe unit-owned transactions; the architectural schema can use UUIDs without actual records.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** stable internal identity independent of mutable names/codes. **Unresolved institutional policy:** official identifier and source mapping.

### ORG-03 — Governance of organizational-unit types

- **Priority:** P0 – Blocking now.
- **Question:** Who approves the meaning and creation of organizational-unit categories, and which initial category values are needed for University records?
- **Why:** Faculties, departments, directorates, centres, offices, and future categories need consistent descriptions without locking the schema to today's categories.
- **Options:** Types maintained as approved catalog data by the source custodian; or types supplied and governed by the authoritative source.
- **Current direction:** Data-driven `organizational_unit_types` reference catalog; no speculative types seeded; adding an approved type is a data operation, not a PostgreSQL enum/check/TypeScript-union change. Type labels alone do not grant access.
- **University function:** Administration/source custodian; IT administers controlled catalog loading; Finance/Procurement confirm any type-specific business meaning.
- **Implementation impact:** Controls catalog governance and prevents future category additions from requiring financial-schema changes.
- **Blocks:** Blocks real type seeding and governance APIs; does not block a generic catalog design.
- **Evidence/status:** **Source-backed context:** official sources show varied academic/administrative structures. **Approved SU-IFMS architectural decision:** types must be data-driven and extensible. **Unresolved institutional policy:** initial values and approver.

### ORG-04 — Authority to create, rename, re-parent, or retire units

- **Priority:** P1 – Needed before organizational data is maintained operationally.
- **Question:** Which University office may propose, approve, and record a unit's creation, renaming, parent change, or retirement?
- **Why:** Uncontrolled edits could change who appears to own historic spending or who can see active records.
- **Options:** One appointed organizational custodian; source-system synchronization after source approval; or a proposal/approval process with a separate loader.
- **Current direction:** No direct authenticated self-service edits. Govern changes through an approved source/process and preserve prior versions.
- **University function:** Administration/leadership appoints the custodian; IT implements approved control; Internal Audit advises evidence needs.
- **Implementation impact:** Determines admin permissions, import workflow, maker/checker controls, audit events, and version creation.
- **Blocks:** Blocks production maintenance and any reliance on a mutable organization directory; generic schema can be designed now.
- **Evidence/status:** **Verified repository fact:** no organization administration path exists. **Approved SU-IFMS architectural decision:** structure changes are data and must be historically safe. **Unresolved institutional policy:** change authority and approval path.

### ORG-05 — Organizational effective dates

- **Priority:** P0 – Blocking now for versioned foundation; P1 before any as-of financial ownership is used.
- **Question:** On what date/time does a unit creation, rename, move, closure, or membership change take effect, in which time zone, and are interval end dates inclusive?
- **Why:** A transaction must be associated with the unit context applicable at its event; overlapping or ambiguous versions can produce different owners in reports.
- **Options:** Date-only effective intervals; or timestamp intervals with an approved local time zone/cutoff. Decide whether validity uses half-open intervals.
- **Current direction:** Store separate effective time and recorded time where required; do not invent timezone or inclusive/exclusive behavior. No “current” flag should erase prior context.
- **University function:** Administration/source custodian with IT; Finance validates financial-event date semantics.
- **Implementation impact:** Drives version selection, membership checks, historical reporting, and database overlap constraints.
- **Blocks:** Blocks version history and time-dependent authorization implementation until semantics are agreed.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** historical context must be preserved. **Unresolved institutional policy:** effective-time convention.

### ORG-06 — Organization history and retroactive corrections

- **Priority:** P1 – Needed before organization changes affect live financial records.
- **Question:** Must SU-IFMS retain the structure as it was effective at a past date, what evidence is required, and may approved changes be backdated or corrected retroactively?
- **Why:** A current-only unit row can make old requisitions, budgets, POs, receipts, invoices, journals, or payments appear to have a different owner/context.
- **Options:** Forward-only effective versions; or effective-dated plus recorded-time history for corrections and audit reconstruction.
- **Current direction:** Stable unit UUID plus immutable unit-version references is the minimum seam. Do not overwrite a published name/type/parent version. A full bitemporal workflow is deferred until retention/correction requirements are settled.
- **University function:** Finance and Internal Audit for financial evidence; Administration for source records; Legal/Archives for retention if applicable.
- **Implementation impact:** Determines version schema, financial snapshot references, retroactive correction controls, and reports.
- **Blocks:** Blocks production use of organizational ownership until historical attribution behavior is confirmed; a non-operational foundation can preserve version IDs now.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** historical financial ownership must remain attributable to original context. **Unresolved institutional policy:** required history depth and retroactivity.

### ORG-07 — Rename, move, and retirement semantics

- **Priority:** P1 – Needed before related records go live.
- **Question:** When a unit is renamed, moved, or closed, should it retain its identity, and how should its old name and reporting placement remain visible for existing financial records?
- **Why:** Mutable labels and parent links otherwise alter the apparent historical context.
- **Options:** Append a new organizational-unit version for changes and close a unit prospectively; or create a new unit identity for changes that University policy treats as a new entity.
- **Current direction:** Never delete or repurpose a referenced UUID. Preserve immutable versions; the University defines whether an event is a new identity or a new version.
- **University function:** Administration/source custodian, Finance, and Internal Audit.
- **Implementation impact:** Determines version transition and report-as-of behavior.
- **Blocks:** Blocks organizationally attributed financial workflow go-live; configuration/model scaffolding can proceed.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** historical ownership is immutable. **Unresolved institutional policy:** continuity criteria for identity versus version.

### ORG-08 — Merger, split, and successor handling

- **Priority:** P1 – Needed before restructuring is recorded against live financial history.
- **Question:** How should old units and their open/closed financial responsibilities be treated when units merge, split, or are replaced?
- **Why:** Redirecting old references to a successor can misstate historical ownership and budget accountability.
- **Options:** Retire old identities and create successors with explicit lineage; or retain old unit IDs with policy-defined effective versions where legal/administrative continuity exists.
- **Current direction:** Do not repurpose old IDs or rewrite past financial references. Successor links and transfer of open obligations require an approved rule.
- **University function:** Administration and leadership, with Finance, Procurement, Internal Audit, and Legal/Archives as appropriate.
- **Implementation impact:** Affects open PR/PO/budget records, rollups, audit trail, and migration of active assignments.
- **Blocks:** Does not block initial schema; blocks live merger/split processing and related transfers.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** preserve historical financial attribution. **Unresolved institutional policy:** successor and open-record treatment.

### ORG-09 — User-to-unit membership source

- **Priority:** P0 – Blocking now.
- **Question:** What approved system or office determines which staff member belongs to which unit, and how is that assignment certified for SU-IFMS?
- **Why:** Unit-scoped PR ownership and access cannot safely rely on user input, email, or job capability.
- **Options:** Governed feed from an approved identity/HR system; or custodian-approved membership import/administration until such a feed exists.
- **Current direction:** Separate membership data from `profiles` and RBAC. No auth metadata or self-service profile field is authoritative.
- **University function:** Administration/HR and IT/system administration; unit heads may attest under a University-approved process, not by assumed authority.
- **Implementation impact:** Determines membership synchronization, provenance, access revocation, and provisioning controls.
- **Blocks:** Blocks unit-owned PR create/access and membership-backed RLS.
- **Evidence/status:** **Verified repository fact:** no membership source/table exists; auth metadata only seeds profile display fields. **Approved SU-IFMS architectural decision:** membership is distinct from RBAC. **Unresolved institutional policy:** authority/source.

### ORG-10 — Multiple simultaneous memberships

- **Priority:** P1 – Needed before unit-scoped PR access goes live.
- **Question:** May one user be an active member of more than one organizational unit at the same time, and if so, under what conditions?
- **Why:** A user may need to create or access requests for more than one unit; assuming a single unit would constrain later authorization and attribution.
- **Options:** One active unit only; multiple memberships with explicit unit selection; or multiple membership types if University defines them.
- **Current direction:** Design membership as a separate relationship capable of multiple rows per user; do not impose a one-unit-per-user constraint before the answer.
- **University function:** Administration/HR with Procurement and Finance for operational cases.
- **Implementation impact:** Affects PR unit selection, membership constraints, access queries, and reporting.
- **Blocks:** Blocks production unit selection/authorization; generic membership model can support multiplicity.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** unit membership is a distinct relationship. **Unresolved institutional policy:** allowed multiplicity and conditions.

### ORG-11 — Primary unit

- **Priority:** P2 – Configurable/deferred.
- **Question:** Does the University designate a primary unit for a person? If yes, what does it control (display default, HR reporting, financial authority, or something else), and may it change over time?
- **Why:** A default selection must not silently decide financial ownership or authority.
- **Options:** No primary-unit concept; or an effective-dated primary designation with exactly one at a time if University requires it.
- **Current direction:** Omit primary-unit state until its meaning and invariants are approved; require explicit unit selection for actions involving multiple memberships.
- **University function:** Administration/HR; Finance and Procurement clarify any financial use.
- **Implementation impact:** Affects profile/default UI and possibly membership history, but should not affect core transaction ownership.
- **Blocks:** No; can remain deferred if explicit unit selection is supported.
- **Evidence/status:** **Verified repository fact:** no primary-unit field exists. **Unresolved institutional policy:** whether one exists and meaning.

### ORG-12 — Membership valid-from/valid-to semantics

- **Priority:** P0 – Blocking now for membership-backed authorization.
- **Question:** What do membership start and end dates mean, are end dates inclusive, and can a membership have an open-ended end date?
- **Why:** Access must stop and start at the right time without gaps or overlaps that grant unauthorized unit access.
- **Options:** Date-only inclusive dates; or timestamps with a defined local time zone and boundary convention.
- **Current direction:** Effective-dated membership; derive active state from approved intervals rather than a second mutable active flag. Do not guess interval semantics.
- **University function:** Administration/HR and IT, with Internal Audit reviewing access evidence.
- **Implementation impact:** Determines database constraints, current/as-of membership queries, RLS, and revocation.
- **Blocks:** Blocks operational unit authorization until settled.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** membership must be independently represented. **Unresolved institutional policy:** interval semantics.

### ORG-13 — Future-dated memberships

- **Priority:** P2 – Configurable/deferred.
- **Question:** May a membership be entered before its effective start date, and should the user gain access only at that date?
- **Why:** Advance onboarding may be useful, but early access could expose financial records.
- **Options:** No future assignments; or preloaded membership with access beginning only at `valid_from`.
- **Current direction:** If supported, future membership is not active for authorization before its start; keep provisioning separate from access.
- **University function:** Administration/HR and IT security.
- **Implementation impact:** Affects membership admin and access date checks, not organizational identity.
- **Blocks:** No for initial generic schema; yes before enabling advance provisioning.
- **Evidence/status:** **Unresolved institutional policy.**

### ORG-14 — Membership administration

- **Priority:** P0 – Blocking now for real membership data.
- **Question:** Which office may assign, change, end, and correct a user's unit membership, and what approval/evidence is required?
- **Why:** Membership drives access to unit-owned financial records and must not be user-self-assigned.
- **Options:** Central Administration/HR custodian; approved unit-admin process with central oversight; or controlled import from an authoritative system.
- **Current direction:** No self-assignment. Keep assignment permissions separate from transaction permissions and do not seed membership rows.
- **University function:** Administration/HR and IT; Internal Audit advises control evidence.
- **Implementation impact:** Determines admin roles, APIs/import, maker-checker controls, audit, and emergency revocation.
- **Blocks:** Blocks production membership/RLS data; schema can be planned.
- **Evidence/status:** **Verified repository fact:** no assignment flow exists. **Approved SU-IFMS architectural decision:** user metadata/profile is not membership authority. **Unresolved institutional policy:** administrators and approval path.

### ORG-15 — Manager, member, and delegate distinction

- **Priority:** P1 – Needed before manager/delegated workflow actions go live.
- **Question:** What is the institutional distinction between being a unit member, holding a managerial post, and receiving delegated authority? Who appoints each and what actions/time period does it cover?
- **Why:** Membership alone must not grant manager functions; managers are not automatically approvers, and delegated authority needs scope and expiry.
- **Options:** Record only memberships initially; later maintain separately appointed positions and explicit time-limited delegations if required.
- **Current direction:** Keep capability, membership, hierarchy, managerial appointment, and delegation separate. Do not infer authority from a title or parent-child position.
- **University function:** Administration/leadership and Legal, with Finance/Procurement defining workflow authority and Internal Audit reviewing controls.
- **Implementation impact:** Determines separate authority records, conflict checks, approval routing, and segregation-of-duties tests.
- **Blocks:** Blocks manager/approval/delegation workflows, not the basic unit catalog.
- **Evidence/status:** **Source-backed context:** official public chart depicts organizational offices/structures but not SU-IFMS authorities. **Approved SU-IFMS architectural decision:** no implicit manager-to-approver mapping. **Unresolved institutional policy:** appointments/delegations.

### ORG-16 — Hierarchy and descendant access

- **Priority:** P1 – Needed before hierarchical access/reporting goes live.
- **Question:** Does membership in a parent unit provide access to child-unit financial records, or must access be explicitly assigned at every unit? Should reports roll up separately from access?
- **Why:** A reporting hierarchy does not automatically define confidentiality or delegated authority.
- **Options:** Exact-unit access only; explicit descendant scope per capability; or a separately approved reporting-only rollup.
- **Current direction:** Generic parent/child structure; no inherited access by default. Separate reporting aggregation from authorization.
- **University function:** Administration, IT security, Finance, Procurement, and Internal Audit.
- **Implementation impact:** Determines RLS scope, query semantics, recursion controls, and disclosure tests.
- **Blocks:** Blocks descendant-scoped workflows; exact-unit foundation can proceed.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** hierarchy does not automatically grant child access. **Unresolved institutional policy:** desired scopes.

### ORG-17 — Historical versus current organizational access

- **Priority:** P1 – Needed before financial records are visible across reorganizations.
- **Question:** After a user leaves a unit or a unit changes structure, who may view prior unit records: current unit members, prior members, designated reviewers, or another group? Is authorization evaluated now or as of the transaction date?
- **Why:** Current access and historical attribution are distinct; retaining an old owner must not accidentally preserve access for every former member.
- **Options:** Current authorized unit scope; explicit historical-review capability; or a combination governed by record state and audit need.
- **Current direction:** Preserve immutable transaction owner/version and actor history; make current read authorization a separate policy.
- **University function:** Finance, Administration, Internal Audit, IT security, and Legal/Archives.
- **Implementation impact:** Affects RLS, offboarding, audit/report access, and historical views.
- **Blocks:** Blocks production cross-unit/history access policy; versioned ownership can be designed.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** historical ownership must not be rewritten. **Unresolved institutional policy:** historical reader population.

### ORG-18 — Organizational owner of transactions and budgets

- **Priority:** P0 – Blocking now for unit-owned PR foundation; P1 for budget and downstream workflows.
- **Question:** Which organizational entity owns each PR and budget allocation, and can a transaction or allocation have more than one owning/funding unit?
- **Why:** “Requester,” creator, budget holder, and approver may differ; the system needs an accountable owner without conflating those roles.
- **Options:** One owning unit plus separately recorded funding allocations; or an explicit multi-unit allocation/ownership model.
- **Current direction:** Keep actor identity separate from owning unit. Future financial records retain both stable unit identity and the applicable immutable unit-version reference. Do not add ownership fields to existing tables until cardinality is approved.
- **University function:** Finance and Administration, with Procurement/General Contracts and leadership.
- **Implementation impact:** Determines PR ownership, budget model cardinality, reports, cross-unit approval, and future PO attribution.
- **Blocks:** Blocks PR implementation that claims unit ownership and budget integration; generic organizational data model alone can proceed.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** requesters are units; financial ownership is historically attributable. **Unresolved institutional policy:** exact owner and multi-unit cases.

## B. Purchase Requisition decisions

### PR-01 — Who may create a PR

- **Priority:** P1 – Needed before PR creation goes live.
- **Question:** Which staff populations or capabilities may create draft requisitions, and may creation be limited by unit membership, job function, or explicit authorization?
- **Why:** Current `procurement.create` is for supplier/PO register creation and does not establish requester authority.
- **Options:** Dedicated requester capability; unit membership plus a requester capability; or an explicitly approved broader staff capability.
- **Current direction:** Define PR permissions separately from `procurement.*`; no role assignments are inferred from RBAC names.
- **University function:** Administration/IT security with Procurement and Finance.
- **Implementation impact:** Determines API/RLS policy and role-assignment matrix.
- **Blocks:** Blocks production creation; a technical draft-only slice can be built only with explicit permission design.
- **Evidence/status:** **Verified repository fact:** `procurement.view/create` protect supplier/PO only. **Approved SU-IFMS architectural decision:** PR and PO are separate records. **Unresolved institutional policy:** requester eligibility.

### PR-02 — Requester membership in the owning unit

- **Priority:** P0 – Blocking now for unit-owned PR creation.
- **Question:** Must the person creating a PR be an active member of its owning unit at creation? Can another person create on behalf of a unit, and what authorization is required?
- **Why:** The transaction needs attributable unit ownership and safe access checks.
- **Options:** Require active membership; permit a separately authorized representative/delegate; or both with explicit evidence.
- **Current direction:** Verify membership at creation, but do not permit on-behalf creation until a governed delegation rule exists.
- **University function:** Administration/HR, Procurement, and Finance; leadership approves exceptions.
- **Implementation impact:** Determines PR validation, RLS, and immutable actor/owner records.
- **Blocks:** Blocks unit-owned PR API/RLS implementation.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** unit is distinct from requester. **Unresolved institutional policy:** membership requirement and representation.

### PR-03 — Creating PRs for multiple units

- **Priority:** P1 – Needed before PR creation goes live.
- **Question:** If a user belongs to multiple units, may they choose any of those units for a PR, and may they act for units they do not belong to under an explicit authorization?
- **Why:** A default/primary unit cannot safely select financial ownership by itself.
- **Options:** Choose among active memberships; restrict to one designated unit; allow separately approved delegation.
- **Current direction:** Require explicit owning-unit selection and server verification; do not infer from primary unit or role.
- **University function:** Administration/HR, Procurement, and Finance.
- **Implementation impact:** Determines UI selection, authorization checks, and attribution.
- **Blocks:** Blocks multi-unit user creation behavior; single-unit use could proceed only if confirmed.
- **Evidence/status:** **Unresolved institutional policy.**

### PR-04 — Who can view draft PRs

- **Priority:** P1 – Needed before PR register goes live.
- **Question:** Which users may see a draft PR: only its creator, all members of its owning unit, designated unit staff, central reviewers, or another group?
- **Why:** Drafts may contain sensitive plans and unit data; a broad procurement read capability could expose them prematurely.
- **Options:** Creator-only; creator plus exact-unit members; named capability with limited scope; explicit combination.
- **Current direction:** Do not use current `procurement.view` as blanket access. Separate view-own, view-unit, and cross-unit review capabilities if approved.
- **University function:** Procurement and Administration, with Finance and IT security.
- **Implementation impact:** Directly determines RLS on headers and lines.
- **Blocks:** Blocks PR list/read access policy.
- **Evidence/status:** **Verified repository fact:** no PR access policy exists. **Unresolved institutional policy.**

### PR-05 — Colleagues viewing one another's drafts

- **Priority:** P1 – Needed before unit draft access goes live.
- **Question:** May colleagues who are members of the same unit see each other's draft PRs before submission?
- **Why:** This differs from creator-only access and affects privacy, collaboration, and RLS scope.
- **Options:** No, creator-only; yes, all current unit members; or specified unit roles/capabilities.
- **Current direction:** No colleague access unless explicitly granted by an approved rule; unit membership alone need not imply view rights.
- **University function:** Administration and Procurement, with IT security.
- **Implementation impact:** Determines whether RLS joins active membership and how changes affect old drafts.
- **Blocks:** Blocks unit-wide draft visibility; not a prerequisite for a creator-only prototype.
- **Evidence/status:** **Unresolved institutional policy.**

### PR-06 — Procurement access to unsubmitted drafts

- **Priority:** P1 – Needed before Procurement review workflow goes live.
- **Question:** May Procurement/General Contracts see draft PRs before requesters submit them? If so, for what purpose and which records?
- **Why:** Early visibility can support assistance but may expose incomplete or confidential planning and blur the submission gate.
- **Options:** No access until submitted; read-only assistance access; or named staff access by explicit request.
- **Current direction:** Keep draft visibility limited to requester/approved unit scope until a separate Procurement capability is authorized.
- **University function:** Procurement/General Contracts, Administration, and IT security.
- **Implementation impact:** Determines cross-unit read policies and status-aware workflows.
- **Blocks:** Blocks pre-submission Procurement access; does not block requester-owned drafts.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** PR and sourcing are separate stages. **Unresolved institutional policy:** early access.

### PR-07 — PR numbering/reference

- **Priority:** P1 – Needed before operational PR register goes live.
- **Question:** What official PR reference format, uniqueness scope, and issuing authority should be used, and must references be gapless or year/unit-specific?
- **Why:** Users need a stable reference for correspondence and audit; a guessed number format may conflict with existing records.
- **Options:** System-generated sequence/opaque ID; approved institutional numbering pattern; or approved unit/year components.
- **Current direction:** Use immutable UUID internally; do not expose a fabricated institutional numbering convention. Adopt an external reference only after approval.
- **University function:** Procurement/General Contracts and Records/Administration; IT implements.
- **Implementation impact:** Affects database uniqueness, concurrent creation, printed forms, and integrations.
- **Blocks:** Blocks operational references/forms; not generic schema planning.
- **Evidence/status:** **Verified repository fact:** POs use caller-provided `po_number`; there is no PR reference rule. **Unresolved institutional policy.**

### PR-08 — Minimum header fields

- **Priority:** P1 – Needed before PR create form goes live.
- **Question:** Which information must a requester provide in a draft PR beyond owning unit, requester, and a brief request title/justification (for example need date, purpose, project/fund, attachments)?
- **Why:** Required fields shape validation and record evidence; optional data should not be mistaken for an approved requirement.
- **Options:** Minimum title/justification and owner; add need-by date, supporting documents, project, or other fields only when defined.
- **Current direction:** Keep system ownership fields (UUID, creator, timestamps, status) database-controlled; do not add supplier or PO fields to internal requests.
- **University function:** Procurement and requesting-unit representatives, with Finance and Records/IT.
- **Implementation impact:** Determines PR schema/API/UI and retention/security for attachments.
- **Blocks:** Blocks final PR data contract; draft scaffolding can proceed only with a minimal approved set.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** PR is an internal request, separate from PO. **Unresolved institutional policy:** required business fields.

### PR-09 — Required line fields

- **Priority:** P0 – Blocking now for a coherent PR line foundation.
- **Question:** What information must each requested good/service line contain, and which fields are required at draft versus submission (description/specification, quantity, unit, estimated price, category, attachment, or other)?
- **Why:** The approved target requires every submitted requisition to have at least one line, while line content determines data validation and whether draft-only creation is useful.
- **Options:** Draft descriptive line; full priced line at draft; or staged required fields (description/quantity/unit in draft, additional approved fields by submission).
- **Current direction:** The specification's eventual line concepts are description/specification, quantity, UOM, unit price, inherited currency, and calculated amount; defer any field whose policy/precision is not approved. Never accept a user-entered calculated total as authoritative.
- **University function:** Procurement/General Contracts and requesting units, with Finance for monetary fields.
- **Implementation impact:** Determines line schema, atomic creation, submission validation, and calculations.
- **Blocks:** Blocks PR line implementation until the minimum draft contract is agreed; submitted workflow remains blocked in all cases pending process decisions.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** submitted PRs eventually require at least one line and totals are calculated. **Unresolved institutional policy:** draft/submission field requirements.

### PR-10 — Quantity precision

- **Priority:** P1 – Needed before quantity-bearing PR lines go live.
- **Question:** What quantity precision/range is needed across goods and services, and may quantities be fractional?
- **Why:** Database precision affects valid quantities; technical capacity must not accidentally define a procurement unit rule.
- **Options:** Whole units only; approved decimal scale; or field-specific conventions if the University requires them.
- **Current direction:** Decimal/numeric storage, never floating point; do not infer precision from journal or budget amount columns.
- **University function:** Procurement and requesting units; Finance reviews monetary interactions.
- **Implementation impact:** Sets accepted input scale, constraints, display, and totals.
- **Blocks:** Blocks production quantity entry; not non-quantity organizational design.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** numeric rather than floating point for financial data. **Unresolved institutional policy:** quantity scale.

### PR-11 — Unit-of-measure governance

- **Priority:** P1 – Needed before PR lines go live.
- **Question:** Should units of measure be free text or selected from an approved shared list, and who governs additions/translations?
- **Why:** Inconsistent units make quotations and fulfillment comparisons unreliable.
- **Options:** Controlled UOM catalog; free-text with guidance; or catalog plus an approved “other” path.
- **Current direction:** Do not hard-code a UOM list from assumptions; if controlled, manage as extensible reference data.
- **University function:** Procurement/General Contracts and stores/receiving representatives; IT maintains approved data.
- **Implementation impact:** Determines line validation, catalog access, and downstream receiving compatibility.
- **Blocks:** Blocks production line standardization; can be configurable/deferred for an initial descriptive draft.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** UOM is a target line concept. **Unresolved institutional policy:** vocabulary/governance.

### PR-12 — Estimated unit prices in drafts

- **Priority:** P1 – Needed before draft pricing is enabled.
- **Question:** May a requester include an estimated unit price in a draft PR? If so, what evidence/source and qualifications should accompany it?
- **Why:** Estimates may aid budget review but can be mistaken for an approved quote, commitment, or price.
- **Options:** No prices in drafts; optional non-binding estimate; or price entered only at a later review stage.
- **Current direction:** Keep draft price fields omitted until Finance/Procurement define status, source, and usage. No budget effect or FX selection follows from an estimate.
- **University function:** Finance and Procurement/General Contracts.
- **Implementation impact:** Determines monetary schema, UI wording, calculation and later review.
- **Blocks:** Blocks draft pricing; does not block descriptive requests.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** financial commitment and FX snapshot happen at a later defined gate. **Unresolved institutional policy:** draft estimate use.

### PR-13 — Price precision and rounding

- **Priority:** P1 – Needed before any PR price is stored or calculated.
- **Question:** What precision is needed for unit prices and line calculations in IQD and USD, and at which stage/how should values be rounded?
- **Why:** Early rounding can distort totals and future IQD equivalents; existing `numeric(20,2)` columns do not settle procurement price scale.
- **Options:** Set a high precision for unit values with a separately approved rounding point; or define stage-specific calculation precision and display precision.
- **Current direction:** PostgreSQL numeric/decimal only; do not infer storage scale, final rounding mode, or rounding account from existing accounting columns or display defaults.
- **University function:** Finance/Accounting with Procurement.
- **Implementation impact:** Determines column precision, API decimal-string handling, calculation and reconciliation.
- **Blocks:** Blocks priced lines/totals and monetary approval; descriptive PRs may proceed.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** no floating point; calculated totals are eventual target. **Unresolved institutional policy:** precision/rounding.

### PR-14 — Draft PR totals

- **Priority:** P1 – Needed before draft totals are shown or used.
- **Question:** If drafts can contain estimated prices, should SU-IFMS calculate a clearly non-binding draft total, and may anyone use it for budget screening or approval routing?
- **Why:** A total can be mistaken for a budget commitment or authoritative amount.
- **Options:** No total until submission; calculated estimate with explicit non-binding status; or total only after a designated verification stage.
- **Current direction:** Any eventual total is system-calculated, not independently typed. Do not calculate or expose totals until price precision and estimate meaning are approved.
- **University function:** Finance and Procurement.
- **Implementation impact:** Controls calculations, currencies, UI labels, and downstream budget/threshold behavior.
- **Blocks:** Blocks draft total and any amount-based routing; not descriptive drafts.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** totals are calculated, not independently entered. **Unresolved institutional policy:** draft total use.

### PR-15 — Editing/deleting drafts

- **Priority:** P1 – Needed before requester draft workflow goes live.
- **Question:** May a requester edit or delete a draft, and which fields/lines can change after creation? What history must remain?
- **Why:** The proposed initial foundation considered create-only immutable drafts; ordinary draft work usually needs correction, but adding mutation grants without an audit rule is unsafe.
- **Options:** Immutable drafts with replacement/cancel records; editable drafts with version history; or edit/delete limited to owner before submission with audit history.
- **Current direction:** No update/delete behavior until policy defines owner, audit, and correction semantics. Never silently mutate a submitted/approved record.
- **University function:** Procurement, Administration/IT, and Internal Audit; Records/Legal for history.
- **Implementation impact:** Determines grants, RLS, audit triggers, UI lifecycle, and data retention.
- **Blocks:** Blocks usable draft maintenance; create-only technical demonstration is possible but not an operational workflow.
- **Evidence/status:** **Verified repository fact:** supplier/PO register currently has no authenticated update/delete. **Approved SU-IFMS architectural decision:** approved/posted records use controlled correction. **Unresolved institutional policy:** draft mutation.

### PR-16 — Meaning of “Submitted”

- **Priority:** P1 – Needed before submission is implemented.
- **Question:** What action makes a PR formally submitted, what completeness checks apply, who may submit, and what acknowledgment/reference is generated?
- **Why:** The target process names submission but does not define its authority or exact event; this can trigger budget/review obligations.
- **Options:** Requester submission after validation; authorized unit representative submission; or a two-step preparation/attestation process.
- **Current direction:** Keep `draft` only until submission semantics, minimum line requirements, and downstream routing are approved.
- **University function:** Procurement, Finance, Administration, and requesting units.
- **Implementation impact:** Defines status transition, immutable event/audit data, permissions, and workflow entry point.
- **Blocks:** Blocks submit action and every later stage.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** target progression includes Submitted; submitted PR eventually has at least one line. **Unresolved institutional policy:** meaning/authority.

### PR-17 — Submitted immutability

- **Priority:** P1 – Needed before submission/review goes live.
- **Question:** After submission, can the PR or its lines be edited? If changes are allowed, who can request/approve them and how is the prior version retained?
- **Why:** Reviews and approvals must refer to the exact version assessed.
- **Options:** Immutable after submission with amendment/resubmission; return-to-draft with version history; or controlled field-level amendments.
- **Current direction:** Preserve submitted content/version and use explicit amendment or return events rather than silent edits.
- **University function:** Procurement and Finance, with Internal Audit and Legal/Records.
- **Implementation impact:** Determines versioning, status transitions, approval signatures and audit.
- **Blocks:** Blocks submitted workflow and approvals.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** post-approval changes require controlled amendments/cancellation/short-close. **Unresolved institutional policy:** pre-approval edit path.

### PR-18 — Cancellation and correction

- **Priority:** P1 – Needed before submitted PRs go live.
- **Question:** Who may cancel or correct a PR at each stage, what reasons/evidence are required, and what happens to any associated budget reservation or sourcing record?
- **Why:** Deletion or simple status change could erase a control trail or leave budget commitments inconsistent.
- **Options:** Stage-specific cancellation; amendment/revision; withdrawal and resubmission; defined combinations.
- **Current direction:** Preserve history; no physical deletion or budget release behavior until reservation policy is decided.
- **University function:** Procurement and Finance, with Internal Audit and Administration.
- **Implementation impact:** Drives lifecycle, audit, line history, and eventual release entries.
- **Blocks:** Blocks cancellation/correction workflow; not initial non-operational records.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** immutable approved/posted records are corrected through controlled events. **Unresolved institutional policy:** actors and process.

### PR-19 — PR-to-PO cardinality and lineage

- **Priority:** P1 – Needed before sourcing/PO creation goes live.
- **Question:** Can one PR create multiple POs, can one PO combine multiple PRs, and how are partial awards, line splits, and shared costs attributed?
- **Why:** This determines owner lineage, budget consumption, historical reporting, and whether a direct one-to-one foreign key is valid.
- **Options:** One-to-one only; one PR to many POs; many PRs to one PO; or a documented many-to-many line-level relationship.
- **Current direction:** Keep PRs and POs separate; do not auto-convert or add a relationship until cardinality and approved stage are decided.
- **University function:** Procurement/General Contracts and Finance, with Administration and Internal Audit.
- **Implementation impact:** Determines linking tables, line lineage, unit attribution, commitment, and audit.
- **Blocks:** Blocks PR-to-PO integration and sourcing completion; standalone PR/PO records can remain separate.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** PR and PO are distinct; an approved PR may feed sourcing/PO. **Unresolved institutional policy:** cardinality and split/aggregate handling.

## C. Currency and Finance decisions

The repository already implements an IQD/USD catalog and a source-entry exchange-rate registry. These architectural foundations should be reused. They do **not** select an operational rate or approve a transaction-stage policy.

### FX-01 — Rate source/type by transaction stage

- **Priority:** P1 – Needed before any USD transaction becomes financially committed or amount-based routing is enabled.
- **Question:** Which official rate source/type applies at requisition review, budget reservation, PO commitment, invoice recognition, and payment, if the stages use different rates?
- **Why:** A source record is not an approved operational rate; an incorrect stage rate changes IQD reporting and authority calculations.
- **Options:** A specified CBI rate/type by stage; another formally authorized public/bank source; or stage-specific approved rules.
- **Current direction:** Keep rates as auditable source records only; do not label/select a current or approved rate.
- **University function:** Finance/Treasury, approved by the institutionally designated financial authority.
- **Implementation impact:** Determines selection service, snapshots, controls, and reproducibility.
- **Blocks:** Blocks committed USD processing; draft IQD/USD records can continue without conversion.
- **Evidence/status:** **Verified repository fact:** append-only source registry exists, no selection policy. **Approved SU-IFMS architectural decision:** freeze rate metadata at eventual commitment. **Unresolved institutional policy:** source/type per stage.

### FX-02 — Rate maintenance and approval authority

- **Priority:** P1 – Needed before operational rate entry/use.
- **Question:** Which University function may enter, verify, approve, and publish exchange rates for each stage? Is independent second-person review required?
- **Why:** Existing `exchange_rates.manage` is a technical capability with no real role assignment; no named role is authorized by repository evidence.
- **Options:** One authorized maintainer; maker-checker; or source import plus Finance approval.
- **Current direction:** Keep view/manage capabilities separate and unassigned until an approved role/action matrix exists; entry alone must not imply rate approval.
- **University function:** Finance/Treasury and IT/security; leadership assigns accountable roles.
- **Implementation impact:** Controls permission assignments, rate states/workflow, audit, and production access.
- **Blocks:** Blocks operational approval/selection, not the existing source-entry foundation if administrators deliberately enable it under approved controls.
- **Evidence/status:** **Verified repository fact:** permissions exist but no role assignment was seeded. **Approved SU-IFMS architectural decision:** authorized Finance/Treasury capability and independent audit. **Unresolved institutional policy:** actual authority and second-person rule.

### FX-03 — Rate correction/supersession

- **Priority:** P1 – Needed before rates are selected for financial documents.
- **Question:** How is an erroneous or superseded rate corrected, who approves it, and what happens to documents already using the old rate?
- **Why:** Registry is append-only; changing a rate in place would destroy evidence, but adding a new row alone does not tell the system which one to use.
- **Options:** Append correction with explicit supersession link; retain both and require a governed selection; or separate correction/reversal workflow.
- **Current direction:** Never rewrite a source record or historical document snapshot; do not implement current-rate resolution before policy.
- **University function:** Finance/Treasury and Internal Audit.
- **Implementation impact:** Determines correction linkage, selection, notification, and historical document handling.
- **Blocks:** Blocks operational rate selection; source records can still be captured as records only.
- **Evidence/status:** **Verified repository fact:** rate rows append-only and no supersession semantics. **Approved SU-IFMS architectural decision:** history is preserved. **Unresolved institutional policy:** correction treatment.

### FX-04 — Rate effective-date/time convention

- **Priority:** P1 – Needed before operational rate lookup.
- **Question:** Is a rate effective by calendar date or exact time, what timezone/cutoff applies, and which transaction timestamp determines the applicable rate?
- **Why:** A date without a cutoff can map the same transaction to different rates around local day boundaries.
- **Options:** Source calendar date with approved local cutoff; or timestamped validity with timezone and event-time rules.
- **Current direction:** Existing registry stores source-provided effective date; do not infer a time zone or convert it to an invented cutoff.
- **University function:** Finance/Treasury with IT.
- **Implementation impact:** Determines lookup and immutable snapshot values.
- **Blocks:** Blocks operational rate lookup; not source record storage.
- **Evidence/status:** **Verified repository fact:** registry has `effective_date date`. **Unresolved institutional policy:** operational timing.

### FX-05 — Stale rates, weekends, holidays

- **Priority:** P1 – Needed before operational rate lookup.
- **Question:** How old may a rate be at each transaction stage, and what should SU-IFMS do on weekends, holidays, or source publication gaps?
- **Why:** A technically available previous rate may be institutionally unacceptable for a new commitment or payment.
- **Options:** Carry forward last approved rate for a defined period; require manual approval; block transaction; or stage-specific rules.
- **Current direction:** No fallback or validity window is implemented or assumed.
- **University function:** Finance/Treasury.
- **Implementation impact:** Determines stale-rate warnings, blocking behavior, and exceptional approval.
- **Blocks:** Blocks committed foreign-currency processing when no acceptable rate is available.
- **Evidence/status:** **Verified repository fact:** no rate selection/staleness logic. **Unresolved institutional policy.**

### FX-06 — IQD rounding

- **Priority:** P1 – Needed before IQD conversion, comparison, or posting goes live.
- **Question:** At which calculation stage and by what rounding mode/precision should converted IQD values be rounded, and is a rounding adjustment account required?
- **Why:** Whole-dinar display default is not an arithmetic rule; rounding can affect totals, budgets, approvals, and journals.
- **Options:** Preserve precision through line calculations and round at document total; round each line; or stage-specific treatment approved by Finance.
- **Current direction:** Store rates/amounts as decimal numeric; do not round to whole IQD based on display default or existing `numeric(20,2)` columns.
- **University function:** Finance/Accounting.
- **Implementation impact:** Determines calculation scale, reconciliation, budget consumption, and chart-of-accounts mapping.
- **Blocks:** Blocks converted IQD totals and posting; display-only records may proceed.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** IQD whole-dinar display default only; numeric storage. **Unresolved institutional policy:** final rounding.

### FX-07 — Approval evaluation currency

- **Priority:** P1 – Needed before approval thresholds are implemented.
- **Question:** Should approval authority be evaluated using the original transaction-currency amount, frozen IQD equivalent, or both, and which rate snapshot/date applies?
- **Why:** Foreign-currency approval routing cannot be reliable until amount basis and rate are fixed.
- **Options:** IQD equivalent only; transaction amount plus IQD equivalent; or separate thresholds by currency.
- **Current direction:** The specification direction is to evaluate FX approvals using locked IQD equivalent, but exact snapshot stage and thresholds remain unresolved.
- **University function:** Finance and leadership/authority-designating body.
- **Implementation impact:** Determines frozen amount, routing and threshold configuration.
- **Blocks:** Blocks threshold-based approval routing.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** foreign-currency approval should evaluate locked IQD equivalent. **Unresolved institutional policy:** rate stage and actual approval rule/threshold.

### FX-08 — FX difference treatment

- **Priority:** P1 – Needed before invoice/payment accounting goes live.
- **Question:** How are favorable/adverse FX differences recognized, funded, approved, and posted between commitment, invoice, and payment?
- **Why:** Different stage rates can create variances; no accounting behavior can be inferred from the rate table.
- **Options:** Stage-specific variance accounts and journal events; approved policy-specific treatment; or no automatic posting pending manual accounting.
- **Current direction:** No FX gain/loss calculation or posting until Accounting confirms basis and accounts.
- **University function:** Finance/Accounting and leadership; Internal Audit reviews controls.
- **Implementation impact:** Determines journals, budget variance, payment amount, and reconciliation.
- **Blocks:** Blocks automated invoice/payment posting for foreign-currency transactions.
- **Evidence/status:** **Verified repository fact:** no procurement FX posting. **Unresolved institutional policy.**

### FIN-01 — Accounting basis

- **Priority:** P1 – Needed before procurement accounting events go live.
- **Question:** What accounting basis and recognition rules govern SU-IFMS procurement, receipt, invoice, payable, and expenditure events?
- **Why:** The repository has journals and periods but does not establish the University's accrual/cash/other basis for these events.
- **Options:** University-confirmed basis and event rules; phased manual posting until adopted; no inferred IPSAS/accrual model.
- **Current direction:** Do not generate GRNI/AP or other procurement journals before Accounting confirms policy.
- **University function:** Finance/Accounting and University leadership.
- **Implementation impact:** Determines posting event, accounts, period, reversals, and reports.
- **Blocks:** Blocks automated procurement journal integration.
- **Evidence/status:** **Verified repository fact:** accounting schema exists; no procurement posting rules. **Unresolved institutional policy.**

### FIN-02 — Authoritative chart-of-accounts governance

- **Priority:** P1 – Needed before budget coding or procurement posting is operational.
- **Question:** Which chart of accounts is authoritative, who approves changes, and which accounts/funds may be used for budget allocation and procurement events?
- **Why:** Existing chart-of-accounts structure is technical data; it does not define procurement mappings, active/postable rules for budget lines, or FX variance accounts.
- **Options:** Finance-maintained approved chart; controlled import; defined account mapping by event after approval.
- **Current direction:** Preserve account coding as distinct from organizational ownership; no procurement account mappings inferred.
- **University function:** Finance/Accounting.
- **Implementation impact:** Determines coding validation, budget allocation, journals, and reporting.
- **Blocks:** Blocks budget and journal integration; not descriptive PR creation.
- **Evidence/status:** **Verified repository fact:** `chart_of_accounts` and `budget_lines` exist. **Unresolved institutional policy:** authority and mappings.

### FIN-03 — Tax and withholding

- **Priority:** P1 – Needed before priced procurement, invoice, or payment workflows go live.
- **Question:** Which taxes, withholding, stamp duties, customs, or retention deductions apply to University purchases and at what stages?
- **Why:** These change payable, budget, supplier settlement, and journal amounts.
- **Options:** Confirmed rules by purchase type/vendor; defer categories until authoritative Legal/Finance guidance.
- **Current direction:** No tax or withholding fields/calculations are included in current foundation.
- **University function:** Finance, Legal, and Procurement.
- **Implementation impact:** Affects line totals, invoices, supplier payment, reporting, and compliance evidence.
- **Blocks:** Blocks affected transaction/payment cases; may remain deferred for a non-monetary PR foundation.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** tax/withholding deferred pending confirmation. **Unresolved institutional policy.**

## D. Budget decisions

### BUD-01 — Organizational owner of budget

- **Priority:** P0 – Blocking now for a unit-owned budget model; P1 before budget controls go live.
- **Question:** Which organizational entity owns an approved budget allocation, and can the budget holder differ from the unit requesting expenditure?
- **Why:** Current `budget_lines` have no unit owner; procurement needs an accountable source for availability and reporting.
- **Options:** One unit per allocation; central budget owner with unit sub-allocations; or another Finance-defined model.
- **Current direction:** Do not infer ownership from chart-of-accounts account or requester. Preserve account classification separately.
- **University function:** Finance/Budget Office and Administration, approved by leadership as needed.
- **Implementation impact:** Determines budget data model, PR checks, reports, and authority.
- **Blocks:** Blocks unit-aware budget allocation and availability checking.
- **Evidence/status:** **Verified repository fact:** `budget_lines` has year/account/amount but no owner. **Approved SU-IFMS architectural decision:** eventual budget control and auditable ledger effects. **Unresolved institutional policy:** ownership.

### BUD-02 — Budget ownership location/model

- **Priority:** P1 – Needed before budget allocation changes go live.
- **Question:** Should organizational ownership be attached to each existing budget line, or should separate allocations connect a budget line/account to one or more units/funds/projects?
- **Why:** Current unique key `(financial_year, account_id)` permits only one line per year/account; adding units may require different allocation cardinality.
- **Options:** Add owner to `budget_lines` if exactly one owner per row; create a separate allocation model for multiple unit/fund splits.
- **Current direction:** No schema modification until BUD-01 and cardinality are resolved; do not overload `account_id`.
- **University function:** Finance/Budget Office.
- **Implementation impact:** Determines keys, allocations, audit ledger, and migration/backfill.
- **Blocks:** Blocks production organizational budget mapping.
- **Evidence/status:** **Verified repository fact:** existing key is year/account. **Unresolved institutional policy.**

### BUD-03 — First reservation or pre-commitment event

- **Priority:** P1 – Needed before PR/PO budget availability control goes live.
- **Question:** At what event, if any, should funds first be reserved or pre-committed: PR submission/approval, sourcing award, PO approval/issue, or another point?
- **Why:** Research inputs differ on whether reservation begins at PR or PO approval; selecting the wrong gate can overstate unavailable funds.
- **Options:** Check-only at PR; optional pre-commitment; binding reservation at approved PR; binding commitment at PO; stage-specific ledger entries.
- **Current direction:** Keep availability checks and reservations out until Finance chooses the event and semantics.
- **University function:** Finance/Budget Office and Procurement, approved by financial leadership.
- **Implementation impact:** Determines ledger event, concurrency controls, releases, workflow gates, and audit.
- **Blocks:** Blocks budget-controlled PR/PO workflow.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** distinguish appropriation, available, pre-commitment, commitment, actual, release/reversal. **Unresolved institutional policy:** first reservation point.

### BUD-04 — Commitment event

- **Priority:** P1 – Needed before commitment records and FX snapshots are created.
- **Question:** Which approved event makes an obligation a financial commitment, and is it the same for PR, award, PO, contract, or another instrument?
- **Why:** This event governs budget commitment, immutable FX snapshot, reporting, and authority checks.
- **Options:** Approved PR; award/contract; approved/issued PO; or distinct stage-specific events.
- **Current direction:** Do not invent a commitment event or require FX on draft PR/PO. Freeze amount/rate only at the University-approved gate.
- **University function:** Finance/Budget Office and Procurement/General Contracts.
- **Implementation impact:** Determines transition, reservation ledger, rate snapshot and commitment reports.
- **Blocks:** Blocks financial commitment behavior and committed USD processing.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** approved USD snapshot required before financial commitment. **Unresolved institutional policy:** exact event.

### BUD-05 — Release and cancellation behavior

- **Priority:** P1 – Needed before reservations/commitments go live.
- **Question:** When a request, award, PO, or contract is reduced/cancelled, who authorizes release of the unspent balance and what evidence is retained?
- **Why:** The approved direction requires releasing only unused reservation/commitment; no current ledger behavior exists.
- **Options:** Release on cancellation approval; release after close/short-close; stage-specific release after reconciliation.
- **Current direction:** Record release/reversal as auditable ledger events; never delete prior budget history.
- **University function:** Finance/Budget Office and Procurement; Internal Audit reviews.
- **Implementation impact:** Determines cancellation transitions and budget ledger entries.
- **Blocks:** Blocks safe cancellation after reservations are introduced.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** release unused balances through history-preserving events. **Unresolved institutional policy:** triggering authority/timing.

### BUD-06 — Partial fulfillment

- **Priority:** P1 – Needed before receiving/invoice budget conversion goes live.
- **Question:** How should partial receipt/fulfillment convert committed amounts to actual expenditure while retaining the unfulfilled remainder?
- **Why:** The specification expects partial quantities to be matched and only the matched portion to move to actual; current schema has no receiving or budget ledger.
- **Options:** Convert on accepted receipt; matched invoice; or accounting recognition event, with remainder committed.
- **Current direction:** Do not consume budget at receipt/invoice until event and matching rules are approved.
- **University function:** Finance, Procurement, receiving unit, and Internal Audit.
- **Implementation impact:** Determines ledger movements, partial quantities, invoice matching, and reversal behavior.
- **Blocks:** Blocks partial fulfillment/budget conversion workflow.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** partial fulfillment converts only matched portion and leaves remainder committed. **Unresolved institutional policy:** exact event and valuation.

### BUD-07 — Year-end treatment

- **Priority:** P1 – Needed before year-end close with open procurement commitments.
- **Question:** How are unspent budgets, open PRs, POs, and commitments treated at year-end by fund source: lapse, carry forward, reapprove, or another rule?
- **Why:** Existing budget lines are annual, but no carryover/lapse behavior is defined.
- **Options:** Lapse; carry forward with approval; fund-specific rules.
- **Current direction:** Keep year-end rules configurable and do not assume carry-forward.
- **University function:** Finance/Budget Office and leadership.
- **Implementation impact:** Affects budget periods, open commitment balances, and reports.
- **Blocks:** Blocks year-end automation; not initial foundation work.
- **Evidence/status:** **Verified repository fact:** `budget_lines.financial_year` exists. **Unresolved institutional policy.**

### BUD-08 — Cross-unit funding

- **Priority:** P1 – Needed before cross-unit PRs or allocations go live.
- **Question:** May one unit's request be funded by another unit, central funds, or several units, and who authorizes that transfer/split?
- **Why:** Requesting ownership and funding ownership may differ; conflating them harms access and reporting.
- **Options:** Requesting unit only; centrally approved transfer; multiple explicit allocations with percentages/amounts.
- **Current direction:** Keep requester/owning unit separate from funding allocation; no implicit cross-unit access or budget transfer.
- **University function:** Finance/Budget Office, Administration, and leadership.
- **Implementation impact:** Determines allocation model, approvals, and accounting lineage.
- **Blocks:** Blocks cross-unit funding; single-owner flows may proceed once approved.
- **Evidence/status:** **Unresolved institutional policy.**

### BUD-09 — Multiple budget allocations per transaction

- **Priority:** P1 – Needed before split-funded transactions go live.
- **Question:** May a PR, PO, invoice, or payment draw on more than one budget allocation, and at what level (document, line, or quantity)?
- **Why:** Determines budget allocation cardinality and calculation/reversal behavior.
- **Options:** One allocation per document; multiple allocations per line/document; or staged limits.
- **Current direction:** Do not add a single `budget_line_id` until this is decided; use a separate allocation relation if multi-source funding is approved.
- **University function:** Finance/Budget Office and Procurement.
- **Implementation impact:** Affects schema, authorization, total validation, partial fulfillment, and audit.
- **Blocks:** Blocks multi-funded transactions; does not block a confirmed single-allocation workflow.
- **Evidence/status:** **Unresolved institutional policy.**

## E. Procurement governance

### PROC-01 — Approval thresholds

- **Priority:** P1 – Needed before approval workflow goes live.
- **Question:** What monetary approval ceilings apply, by currency/fund/type if relevant, and who approves changes to those ceilings?
- **Why:** No verified Soran-specific thresholds exist; threshold routing must use a confirmed amount basis and cannot be hard-coded from research.
- **Options:** Effective-dated configurable thresholds approved by the designated authority; avoid production values until signed.
- **Current direction:** No thresholds in code; eventual rules should be configurable/effective-dated, with foreign currency evaluated on an approved locked IQD equivalent if confirmed.
- **University function:** University leadership/authorized governing body with Finance and Procurement.
- **Implementation impact:** Determines routing, delegation, and test cases.
- **Blocks:** Blocks threshold-based approvals; does not block draft register.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** configurable rules; no invented production values. **Unresolved institutional policy:** values/approver.

### PROC-02 — Approver and delegation hierarchy

- **Priority:** P1 – Needed before approval workflow goes live.
- **Question:** Which offices/authorities approve each transaction class, how may authority be delegated, for what period, and who is barred from approving their own work?
- **Why:** The specification states creators/requesters cannot finally approve their transaction, but does not validate named SU roles, authority limits, or delegation hierarchy.
- **Options:** Effective-dated authority matrix; explicit limited delegation; emergency acting authority with recorded evidence.
- **Current direction:** Use capability concepts in design only; do not seed guessed titles or role mappings. Enforce creator/requester separation when the approved workflow is defined.
- **University function:** Leadership/Administration and Legal, with Finance, Procurement, and Internal Audit.
- **Implementation impact:** Determines role assignments, routing, conflicts, and audit.
- **Blocks:** Blocks approvals/delegations; not base RBAC or draft records.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** segregation of duties and no self-final-approval. **Unresolved institutional policy:** roles and delegation.

### PROC-03 — RFQ/quotation/tender thresholds

- **Priority:** P1 – Needed before sourcing method selection goes live.
- **Question:** Which procurement method and minimum number/type of quotations or tender steps apply by value, category, funding source, and exception?
- **Why:** Research reports do not verify SU-specific thresholds or applicable operational rules.
- **Options:** Approved effective-dated method thresholds and minimum evidence; interim manual compliance process.
- **Current direction:** No RFQ/tender thresholds or method selection in software until authorized values and legal basis are confirmed.
- **University function:** Procurement/General Contracts, Legal, and leadership.
- **Implementation impact:** Determines sourcing workflow, evidence fields, and compliance reporting.
- **Blocks:** Blocks sourcing workflow automation.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** no unverified thresholds. **Unresolved institutional policy.**

### PROC-04 — Sourcing evidence

- **Priority:** P1 – Needed before sourcing/award records go live.
- **Question:** What quotations, tender documents, evaluation records, conflict declarations, approvals, and exception reasons must be retained for each method?
- **Why:** Durable evidence is needed to justify supplier selection and withstand review.
- **Options:** Method-specific checklist approved by Procurement/Legal; configurable evidence requirements by method.
- **Current direction:** Keep evidence requirements configurable; no guessed checklist or threshold.
- **University function:** Procurement/General Contracts, Legal, Internal Audit.
- **Implementation impact:** Determines document storage, validation, audit, retention, and award controls.
- **Blocks:** Blocks operational sourcing/award.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** auditable sourcing and approvals are target capabilities. **Unresolved institutional policy:** evidence rules.

### PROC-05 — Emergency/direct award

- **Priority:** P1 – Needed before exception procurement is supported.
- **Question:** Under what circumstances is direct/emergency procurement permitted, who authorizes it, what evidence and review are required, and how is retrospective review handled?
- **Why:** No emergency/direct-award rules are verified; a generic override could bypass ordinary controls.
- **Options:** No system exception until policy exists; or separately configured exception route with mandatory justification and review.
- **Current direction:** Do not implement bypasses or inferred exceptions.
- **University function:** Leadership, Procurement/General Contracts, Legal, Finance, and Internal Audit.
- **Implementation impact:** Determines exception statuses, approval matrix, evidence and audit.
- **Blocks:** Blocks emergency/direct-award workflow only.
- **Evidence/status:** **Unresolved institutional policy.**

### PROC-06 — Supplier selection authority

- **Priority:** P1 – Needed before award and PO issue go live.
- **Question:** Which body recommends, evaluates, approves, and records supplier selection, and how are conflicts/appeals handled?
- **Why:** Current supplier register records basic supplier information only; it has no sourcing, evaluation, award, or suspension policy.
- **Options:** Procurement-led selection under approved committee/authority; threshold-specific committee; other University-approved method.
- **Current direction:** Do not infer authority from access to `procurement.create` or supplier data.
- **University function:** Procurement/General Contracts and leadership; Legal/Internal Audit advise controls.
- **Implementation impact:** Determines award records, permissions, segregation and supplier history.
- **Blocks:** Blocks supplier award and PO conversion.
- **Evidence/status:** **Verified repository fact:** no supplier-selection workflow. **Unresolved institutional policy.**

### PROC-07 — Receiving and acceptance responsibility

- **Priority:** P1 – Needed before receipt/acceptance workflow goes live.
- **Question:** Which role/unit confirms delivery or service acceptance, what evidence is required, and who must be independent from requester, PO creator, invoice verifier, and payment executor?
- **Why:** Receipt drives matching, partial fulfillment, budget conversion, and payment eligibility.
- **Options:** Unit receiver plus independent verification; technical acceptance for specified goods/services; defined combinations.
- **Current direction:** Separate receipt record and actor from PO creation/payment; exact separation must be approved.
- **University function:** Procurement, requesting units, stores/receiving, Finance, Internal Audit.
- **Implementation impact:** Determines receipt model, evidence, quantity controls and downstream matching.
- **Blocks:** Blocks receiving/acceptance and dependent invoice/payment workflows.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** receipt is a distinct stage and duties are separated. **Unresolved institutional policy:** accountable functions.

### PROC-08 — Soran-specific segregation of duties

- **Priority:** P1 – Needed before workflow permissions go live.
- **Question:** Which combinations of requester, budget reviewer, procurement preparer, evaluator, approver, receiver, invoice verifier, accountant, payment authorizer, executor, and auditor are prohibited or require compensating review at Soran University?
- **Why:** The consolidated specification gives high-level incompatibilities but not staffing realities, permitted exceptions, or local control assignments.
- **Options:** Hard incompatibilities; risk-based exceptions with independent compensating controls; capability separation by stage.
- **Current direction:** Preserve “creator cannot finally approve own transaction”; do not assign named roles or assume staffing exceptions.
- **University function:** Internal Audit and leadership, with Finance, Procurement, Administration, and Legal.
- **Implementation impact:** Determines role matrix, workflow constraints, conflict checking and audit alerts.
- **Blocks:** Blocks production workflow role assignment and approval/payment enablement.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** segregation of duties; **Unresolved institutional policy:** Soran-specific combinations and exceptions.

## F. Accounting, payment, and audit

### ACC-01 — Invoice matching

- **Priority:** P1 – Needed before supplier invoice processing goes live.
- **Question:** Must invoices match the PO, accepted receipt, or both; what tolerances/partial matching/price variance are allowed; and who resolves exceptions?
- **Why:** No invoice model exists, and matching controls determine when liabilities and payments may proceed.
- **Options:** Two-way PO/invoice; three-way PO/receipt/invoice; stage/category-specific rules with approved tolerances.
- **Current direction:** Keep invoices and matching separate from PR/PO foundations; do not post or pay unmatched invoices automatically.
- **University function:** Finance/Accounts Payable, Procurement, receiving units, Internal Audit.
- **Implementation impact:** Determines invoice schema, exceptions, receipt linkage, and posting/payment gate.
- **Blocks:** Blocks invoice verification and payable workflow.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** invoice is a distinct stage; **Unresolved institutional policy:** matching rules.

### ACC-02 — Accounting recognition/posting point

- **Priority:** P1 – Needed before automated procurement journals go live.
- **Question:** At what verified event should each procurement obligation, receipt, invoice, expense, and payment be recognized and posted?
- **Why:** Accounting basis is unresolved; current journal APIs do not establish procurement recognition rules.
- **Options:** Receipt/acceptance, invoice verification, payment, or staged events according to confirmed accounting basis.
- **Current direction:** No automated procurement journals, GRNI/AP, or FX entries until Finance confirms basis and chart mapping.
- **University function:** Finance/Accounting and leadership.
- **Implementation impact:** Determines journal generation, period selection, reversals, and audit evidence.
- **Blocks:** Blocks accounting integration.
- **Evidence/status:** **Verified repository fact:** accounting journal infrastructure exists, procurement integration does not. **Unresolved institutional policy.**

### PAY-01 — Payment authorization versus execution

- **Priority:** P1 – Needed before payment processing goes live.
- **Question:** Which University functions authorize a payment and which execute it, must they be different people, and what evidence/bank controls apply?
- **Why:** Payment authorization and treasury execution create distinct fraud/control risks; no payment system or banking policy is represented.
- **Options:** Separate authorizer/executor; distinct roles where staffing permits with compensating review where approved; staged approval and release.
- **Current direction:** Keep authorization and execution as separate records/actions; no supplier banking or payment credentials in current scope.
- **University function:** Finance/Treasury, leadership, and Internal Audit.
- **Implementation impact:** Determines permissions, payment workflow, supplier bank verification, and audit.
- **Blocks:** Blocks payment workflow.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** separate authorization/execution, distinct where staffing permits. **Unresolved institutional policy:** actual assignments and controls.

### AUD-01 — Document and evidence retention

- **Priority:** P1 – Needed before records lifecycle/deletion is enabled.
- **Question:** How long must PR, sourcing, contract, receipt, invoice, accounting, payment, membership, and audit evidence be retained, and what legal/digital-record rules apply?
- **Why:** Research recommendations conflict and are not verified SU policy; retention affects deletion, archival, privacy, and storage design.
- **Options:** University-approved schedule by record class; legal hold/indefinite preservation where required; retention review before any purge capability.
- **Current direction:** No destructive deletion or final retention configuration until Legal/Archives confirms policy; preserve auditability meanwhile.
- **University function:** Legal/Archives, Internal Audit, Finance, Administration, and IT.
- **Implementation impact:** Determines archival, purge, anonymization, backups, and audit storage.
- **Blocks:** Blocks deletion/purge and production lifecycle policy; not initial additive schema.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** retain records safely pending confirmation. **Unresolved institutional policy:** duration and legal requirements.

### AUD-02 — Procurement audit events

- **Priority:** P1 – Needed before mutable procurement workflows go live.
- **Question:** Which events and before/after values must be recorded for PR, sourcing, approval, PO, receipt, invoice, budget, and payment records, and who may read audit evidence?
- **Why:** Current procurement register has no audit triggers; accounting audit helper hard-codes module `accounting`; exchange-rate audit does not define procurement policy.
- **Options:** Append-only event history per lifecycle action; immutable snapshots plus audit events; defined sensitive-field exclusions and role-limited audit read.
- **Current direction:** Do not reuse accounting audit unchanged or assume the exchange-rate trigger is a full workflow audit contract.
- **University function:** Internal Audit, Finance, Procurement, IT security, Legal/Archives.
- **Implementation impact:** Determines event model, transactions, visibility, evidence payload and retention.
- **Blocks:** Blocks mutable lifecycle/governance actions; simple draft foundation may proceed only with its limited provenance clearly documented.
- **Evidence/status:** **Verified repository fact:** procurement has no audit trigger; `audit_logs` is permission-gated. **Approved SU-IFMS architectural decision:** durable audit evidence is a target. **Unresolved institutional policy:** event/read/retention requirements.

### AUD-03 — Organization and membership change audit

- **Priority:** P1 – Needed before organization/membership administration goes live.
- **Question:** Which changes to unit types, names/codes, hierarchy, memberships, primary designation, and authority/delegation must be auditable, and what source/approval evidence is retained?
- **Why:** These changes can alter future access and organizational reporting; historical unit versions alone do not establish who authorized a change.
- **Options:** Append-only change events; source-file/version provenance; maker-checker approval plus event history; combination.
- **Current direction:** Preserve immutable unit versions and membership dates; no administrator changes without authenticated actor/provenance. Do not decide audit visibility/retention by implementation convenience.
- **University function:** Administration/source custodian, Internal Audit, IT security, Legal/Archives.
- **Implementation impact:** Determines change APIs/import logs, audit tables, and review access.
- **Blocks:** Blocks production organization maintenance; generic data model can be planned.
- **Evidence/status:** **Approved SU-IFMS architectural decision:** historical organizational context must remain reconstructable. **Unresolved institutional policy:** audit events, evidence, retention.

### AUD-04 — Internal Audit pre-review versus post-audit

- **Priority:** P1 – Needed before audit checkpoints are included in live workflows.
- **Question:** Does Internal Audit review selected procurement/payment activity before commitment or payment, after the event, or both; what selection criteria and escalation path apply?
- **Why:** The repository and research do not establish Soran University's audit operating model; pre-review can change workflow and segregation design.
- **Options:** Post-audit only; risk/threshold-based pre-review plus post-audit; pre-review for defined cases.
- **Current direction:** Do not give auditors transactional approval powers or add a mandatory pre-review gate without formal direction.
- **University function:** Internal Audit leadership and University leadership, with Finance/Procurement.
- **Implementation impact:** Determines holds, notification, audit roles, and evidence.
- **Blocks:** Blocks audit gates if required; general read-only audit access can be designed separately.
- **Evidence/status:** **Source-backed context:** consolidated spec flags this as an open decision. **Unresolved institutional policy.**

## G. Architectural decisions to preserve (not reopened here)

These are approved SU-IFMS design directions; confirm operational policies above without treating the architecture itself as undecided:

- **Organizational change is data, not schema.** Adding, renaming, re-parenting, retiring, or adding an approved unit type must not require core financial-schema changes. Use a data-driven type reference, generic parent-child relationship, stable UUID identity, and preserve the organizational context applicable to historical financial records. Do not seed public chart data as the institutional master.
- Keep RBAC capability, user-unit membership, and organizational hierarchy separate. Membership does not itself grant permissions; hierarchy does not grant descendant access; managers do not automatically become approvers; parent units do not automatically inherit financial access to children.
- IQD is base/reporting currency; IQD and USD are initial transaction currencies. Reuse the existing currency catalog and append-only exchange-rate source registry. No new currency model, operational rate selection, or draft-stage FX commitment is introduced by this register.
- PR is an internal request, separate from supplier PO. Eventual submitted PRs and issued POs require at least one line; line amounts/totals are calculated, not typed independently. Exact draft fields, monetary precision and workflow gates remain questions above.
- Financial records eventually preserve their relevant amount/currency/rate snapshot at the approved commitment stage; later rate changes do not rewrite the record. Budget effects should be auditable ledger events, but the first reservation point remains unresolved.
- Thresholds, delegations, sourcing rules, tax, retention, accounting basis, FX treatment, and named Soran roles are not approved by research recommendations. No permission should be assigned to a real role without an authorized role/action matrix.

## Immediate decision sequence

To unlock the next safe foundation work, first resolve **ORG-01, ORG-02, ORG-03, ORG-05, ORG-09, ORG-12, ORG-14, ORG-18, PR-02, and PR-09**. This provides an authoritative source, stable identity/type and history direction, membership authority/semantics, initial transaction owner, and minimum PR-line contract. Other P1 questions must be decided before their related workflow is enabled. P2 items can remain open while software preserves extension points and defaults safely.

## Decision record template

For each ID, record: decision/outcome; approving office/body; evidence or policy reference; effective date; affected workflows; configuration/schema impact; review date; and any superseded decision ID. Until approved, retain the status “unresolved institutional policy” and do not convert a recommendation into a production rule.
