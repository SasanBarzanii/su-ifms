# Phase 5, Stage A: Organizational Units and Funding Ownership — Repository Inspection

## Scope and evidence boundary

This report inspects the checked-in SU-IFMS repository for the requested organizational-unit and funding-ownership stage. It is an inspection and recommendation, not an implementation authorization. No SQL was executed and no migration, Supabase environment, deployment, application file, permission, or role was changed.

**Repository evidence** below means schema and behavior declared in checked-in migrations, application source, tests, and documentation. A migration describes the intended state if applied; it does not prove what is currently deployed. **Live/hosted Supabase schema was not inspected** and must be independently verified through an authorized, read-only process before any deployment-dependent decision. The Phase 5B.1 implementation report records a disposable local migration-chain validation; that report is evidence of that local validation only.

Institutional rules about Soran University’s current organization, assignments, funding, authorities, and workflow are not inferred here. Recommendations are conditional on the relevant University evidence and decisions. Organizational membership is distinct from RBAC capability, managerial authority, delegation, and approval authority. A requesting unit and a budget/funding unit must be represented as separate concepts.

## 1. Existing relevant database objects

The listed objects are present in checked-in migrations. Their current presence and exact state on a hosted database are unverified.

| Object | Repository fields and relationships | Relevance / limitation |
|---|---|---|
| `organizational_unit_types` | `id` UUID PK; unique nonblank `type_code`; nonblank `display_name`; optional `description`; `created_at`. | Data-driven type reference. No seeded types, fixed type enum/check list, or authenticated read/write path. Type rows are immutable by trigger. |
| `organizational_units` | Stable `id` UUID PK; `created_at`. | Identity only; no names, codes, membership, financial owner, or current status stored here. |
| `organizational_unit_versions` | `id` UUID PK; `organizational_unit_id` FK to units; `organizational_unit_type_id` FK to types; `unit_code`, `unit_name`; generic `parent_version_id` self-FK; `recorded_at`, nullable `recorded_by` FK to `auth.users`. Indexes on unit/recorded time, type, and parent. | Append-only structural snapshots. `recorded_at` is recording provenance only: it is not an institutional effective date and does not identify a current/as-of version. Generic parent relation supports varied hierarchy. No unit rows, type rows, membership rows, validity interval, or selector are inserted by the migration. RLS is enabled and forced; all client grants are revoked; there are no policies. |
| `profiles` | `user_id` PK/FK to `auth.users`; `full_name`; `preferred_language`; timestamps. | Display profile only. Self-update policy exists. No employee number, unit assignment, employment state, manager, or membership semantics. The auth-user trigger reads display metadata, not organizational data. |
| `roles`, `user_roles`, `role_permissions`, `permissions` | Role names/description/system flag; user-role links and assignment time; role-permission links; unique `(module, action)` catalog. | Capability/RBAC model. It does not represent organizational membership, hierarchy, current employment, or delegation. `has_permission(module, action)` resolves a user’s capability via these relations. |
| `budget_lines` | `id`; `financial_year`; `account_id` FK to `chart_of_accounts`; `planned_amount numeric(20,2)`; `created_by`; timestamps. Unique `(financial_year, account_id)`. Checks year range and nonnegative/non-NaN amount. | No unit, funding owner, cost-centre, PR, allocation split, reservation, or commitment fields. Existing uniqueness implies one row per account/year in this migration, so adding unit ownership or multiple funding sources needs a deliberate compatibility decision. The migration comment says budget audit integration is deferred. |
| `chart_of_accounts` | UUID `id`; unique `account_code`; English/Kurdish/Arabic names; `account_type` checked against asset/liability/equity/revenue/expense; `normal_balance`; generic `parent_id` self-FK; description; postable/active flags; creator/timestamps. | Accounting classification and account hierarchy, not organizational ownership. COA hierarchy cycles and parent/postable constraints have validation triggers. Do not overload this table with faculties, departments, or funding units. |
| `journal_entries` / `journal_entry_lines` | Entry header with number/date/description/reference/status/creator/approver/posting time/accounting period; lines with `account_id`, description, debit/credit `numeric(20,2)`. FKs restrict deletion. | Accounting records currently have no organizational unit, PR, budget allocation, requester, or funding-unit reference. A future dimension needs explicit accounting and historical attribution decisions. |
| `accounting_periods` | Name, financial year, period type and date range, status, close metadata, creator/timestamps. | Period control only; no organizational ownership. |
| `audit_logs` | Actor user FK (set null on user deletion), action/module/table/record identifiers, description, old/new JSON, IP, created time; indexes for created/module/record/user. Update/delete trigger prevents mutation. | Generic audit store and existing accounting audit trigger, not a completed organizational/procurement audit policy. The baseline has `audit.view` row policy and grants `SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN` to anon/authenticated. These historical ACLs merit security review before any sensitive workflow relies on the table; row RLS does not itself make `TRUNCATE` safe. |
| `suppliers` | UUID; unique supplier code; name/contact/email/phone/address/tax ID; active flag; creator/timestamps. | Phase 5A supplier master, unrelated to internal unit or funding ownership. Forced RLS and capability policies in the migration. |
| `purchase_orders` | UUID; unique `po_number`; supplier FK `ON DELETE RESTRICT`; order date; checked status default `draft`; description; creator/timestamps; later-added `currency_code` FK to `currencies`, default IQD. | Supplier-facing draft PO. No requesting unit, funding unit, PR, budget, line items, or organizational history reference. A PO must remain distinct from an internal requisition. |
| `currencies` / `exchange_rates` | Currency code/name (migration seeds IQD and USD); exchange-rate UUID, currency, `rate_to_iqd numeric(24,12)`, type/source, effective date, creator/time. Rate rows are append-only and audited. | Existing currency foundation; no operational/current/approved rate selection policy. Not an organizational model and not used for budget ownership. |

### Relevant database functions and triggers

- `has_permission(p_module, p_action)` checks `auth.uid()` against user-role, role-permission, and permission records. It answers whether an action capability is granted, not which unit a person belongs to.
- `record_accounting_audit()` serializes row old/new values to `audit_logs` and hard-codes module `accounting`. It should not be reused unchanged for organizational or procurement actions.
- `validate_journal_entry_balance()` and `create_journal_entry(...)` support balanced journal creation; they have no organizational/funding-dimension behavior.
- `set_budget_lines_updated_at()`, `set_suppliers_updated_at()`, and `set_purchase_orders_updated_at()` maintain update timestamps.
- The Phase 5B.1 migration prevents type/version updates and deletes and validates generic version-parent ancestry. These controls support immutable structure snapshots, not membership effectiveness or “current unit” selection.

## 2. Existing pages, routes, and components that may be reused

The repository has no organizational-unit, employee-assignment, budget-owner, or funding-allocation page, route, validator, or component. `rg` results for organizational unit usage outside documentation/migrations find no application implementation.

Existing patterns that could inform later work:

- **Dashboard shell:** `app/page.tsx` uses `getUserAuthorization()`/permission data and `canAccessModule()` to present capability-gated modules. It embeds panels; it is not an organizational administration screen.
- **Procurement register UI:** `components/procurement-panel.tsx` provides list/create form patterns for suppliers and draft POs. It is a useful presentation pattern, but the data model and broad `procurement.view/create` access are not appropriate defaults for unit administration or unit-scoped PR access.
- **Supplier and PO APIs:** `app/api/procurement/suppliers/route.ts` and `app/api/procurement/purchase-orders/route.ts` show session-bound Supabase access, explicit `requirePermission()` checks, validation helpers, allow-listed inserts, and database-owned defaults. A future organization/funding API should use a separate approved capability and stricter scope; these routes do not prove such authority.
- **Authorization:** `src/lib/authorization.ts` loads the authenticated user, profile display name, roles, and capability strings. `src/lib/module-permissions.ts` maps dashboard modules to permissions. Neither has a membership or organizational-scope helper.
- **Current-user route:** `app/api/me/route.ts` returns the authorization object (identity/profile/RBAC) and must not be treated as an organizational assignment endpoint.
- **Accounting:** `app/chart-of-accounts/page.tsx`, account routes, general-ledger/journal routes, and accounting-period panels provide account and accounting workflows; no unit/fund dimensions exist.
- **Exchange-rate UI:** `components/exchange-rates-panel.tsx` is an append-only controlled-data UI pattern, but no real Finance role assignments or rate-selection policy are established.
- **Testing patterns:** Vitest tests cover validators, routes, panels, permissions, and accounting routes. They can be extended once the business model and permissions are settled.

No implementation reuse should imply reuse of the existing permission names. In particular `procurement.view`, `budget.view`, or `users.view` does not establish authority to maintain organizations, assign staff, see unit-scoped financial records, or change funding ownership.

## 3. Missing functionality

### Organizational units

The identity/type/snapshot schema exists, but it is empty and inaccessible to application clients by design. Missing are controlled population, source identifiers, unit administration, effective-time/current-version resolution, retirement/merger/split lineage, searchable read models, and a policy-approved data custodian. Public organizational charts or the presence of types in a document do not authorize seeds.

### Employee assignments / membership

There is no employee table, HR feed, auth-user-to-employee identity mapping, staff-unit membership relation, appointment/transfer/acting assignment capture, or effective membership history. `profiles`, auth metadata, email, job titles, website pages, and RBAC role assignments cannot safely substitute. The Phase 5B.2 plan recommends DEFER because a non-temporal assertion could be misread as current access and effective-time/administration rules are unresolved.

### Funding ownership

`budget_lines` is account/year planning data only. No organizational owner/funder, cost-centre, requesting-unit relation, budget allocation split, balance, availability check, reservation, commitment, release, or cross-unit funding representation exists. Existing journal records likewise have no organization dimension. No source-backed rule says the requesting unit owns the budget.

### Internal Purchase Requisitions

There are no PR headers, PR lines, requester/owning-unit relationships, draft visibility/editing rules, submission boundary, unit-scoped RLS, or PR-to-PO lineage. Existing PO records are supplier-facing and cannot serve as a PR register.

## 4. Recommended data design, integrity, indexes, and audit

These are **conditional design recommendations**, not established University policy or a complete final schema. Keep the existing Phase 5B.1 tables as the identity foundation; do not recreate organizational identity.

### Organizational structure and history

1. Load no real records until an authoritative source, custodian, identifiers, and controlled update process are confirmed. Preserve data-driven `organizational_unit_types`; do not use enums, fixed category checks, or type-specific parent columns.
2. Keep stable unit UUID independent from labels/codes. Treat `organizational_unit_versions.id` as the immutable recorded snapshot identity. The existing `recorded_at` must remain provenance only. Before consumers need “as of transaction date” behavior, approve effective time, boundaries/time zone, retroactive correction, and version-selection rules.
3. Continue append-only snapshots for label/type/parent changes. Do not delete or reuse a unit identity. Merger/split/successor links and retirement semantics need separate policy and design before use.
4. Existing indexes support unit-history lookup and version parent/type joins. After population, evaluate actual query shapes; likely additions include source-key lookup only if an official stable external identifier is approved, and indexes on future membership/ownership FKs. Do not invent a unique unit-code scope.

### Membership

Do not implement or populate membership until the authoritative staff source, account matching, simultaneous membership, assignment start/end and correction semantics, and custodian are approved. Eventual membership should reference stable `auth.users` identity and stable `organizational_units.id`; a version reference, if required, should capture context/provenance and never be mistaken for membership validity. Do not impose one-unit-per-person uniqueness without policy evidence. No primary unit, manager, position, delegation, or approval authority should be included by default.

### Requesting versus funding ownership

For a later PR model, retain distinct identities: the authenticated requester, the **requesting unit**, and the **funding/budget owner**. Do not derive one from another or from membership. A financial record that must preserve history should store the approved stable unit identity and the specific immutable unit-version snapshot applicable under the eventual rule; it must not resolve old records through a mutable “current unit” label.

For budgets, do not simply add `unit_id` to `budget_lines` yet. The current unique `(financial_year, account_id)` and the unanswered cross-unit/multi-source questions make that premature. Once policy establishes cardinality, decide between (a) one approved owning unit per budget line, or (b) a separate allocation relation linking an account/year budget line to one or more funding-unit allocations. A separate allocation model is preferable if split funding/multiple units are permitted, but whether that is required remains unapproved. Any allocation should have exact currency/amount semantics, nonnegative/non-NaN checks, restrictive FKs, and invariants that prevent allocations from silently exceeding or rewriting approved totals. Do not implement a reservation/commitment ledger until Finance defines the triggering events, reversals, year-end, partial fulfilment, and cross-year treatment.

### Constraints and indexes for a later approved implementation

- Retain PK/FK integrity and `ON DELETE RESTRICT` for historical unit/version, user, budget, PR, and accounting references. Prefer retirement/closure records over deleting referenced identities.
- Add only broad structural checks (nonblank identifiers/labels, valid amount signs, allowed FK relationships); do not encode institutional unit lists, hierarchy types, thresholds, approval rules, or unapproved cardinalities as checks.
- Index actual lookup and access paths after the rules are settled: membership `(user_id, unit_id)` plus approved effective-time query columns; PR `(requesting_unit, created_at/status)` and requester; funding allocations `(budget_line, funding_unit)`; accounting ownership FKs. Indexes do not define authorization.
- Make unit/version and financial ownership immutable after the applicable commit point. Corrections should append a controlled amendment/reversal/history event rather than silently rewriting attribution. The exact commit point remains a University decision.

### Audit requirements

Define an event/evidence matrix before exposing writes: who created/changed/certified unit structure; membership source, assignment, end/correction; funding allocation establishment/change; PR create/edit/submit/return/cancel; budget checks/reservations/releases; and later PO/receipt/accounting transitions. Preserve actor, action, target, timestamp, prior/new values or a controlled diff, source-document reference, and correlation to the affected transaction where appropriate. Avoid copying unnecessary personal data into generic JSON logs.

The current `audit_logs` is append-protected by trigger but its legacy grants and accounting-specific trigger are not a ready-made secure organizational audit subsystem. Review its actual deployment ACL/RLS state before relying on it. New records should use narrowly granted insert paths, no client update/delete/truncate, forced RLS where appropriate, and independent access rules. Retention duration, event taxonomy, and audit timing remain unresolved.

## 5. Recommended pages and API routes

No user-facing route should be enabled before ownership, identity, access, and maintenance authority are approved. A possible later structure is:

| Future surface | Purpose | Prerequisite |
|---|---|---|
| `/organizational-units` | Search/browse approved units and recorded snapshots. | Approved unit source, readable scope, version-display rule, and a dedicated view capability. |
| `/organizational-units/[id]` | View a unit’s stable identity and immutable recorded history. | Approved history/provenance disclosure. Do not label “latest recorded” as “current” without an approved selector. |
| `/api/organizational-units` and `/api/organizational-units/[id]/versions` | Read and possibly maintain catalog/snapshots through controlled service paths. | Explicit maintainer authority and a secure source/change workflow. No client path is justified now. |
| `/organizational-memberships` / membership API | Staff assignment administration or controlled import. | Phase 5B.2 prerequisites: source, staff identity matching, effective semantics, correction process, and access policy. |
| Budget/allocation page and API | Maintain approved budgets and funding allocations. | Budget ownership, allocation cardinality, funding/cross-unit, and reservation rules. Do not route this through the COA page. |
| PR page/API | Create and view unit-owned requests, then later perform approved stages. | Membership/ownership, eligible creator/on-behalf rule, draft visibility/editing, line contract, submission, audit, and initial budget boundary. |

Reuse session-bound API clients, explicit validation, allow-listed fields, and layered server/database checks. Do not build a UI first and treat its hidden controls as security.

## 6. Authorization and security requirements

1. **Separate three axes:** action capability (RBAC), organizational membership/scope, and hierarchy. A membership row never grants approval or an action; a role does not prove unit membership; a parent unit does not inherit children’s access unless explicitly approved.
2. **Stay fail-closed:** current organization tables have forced RLS and no policies/grants. Preserve that until a documented maintainer/read audience is authorized. Do not grant `procurement.*`, `budget.*`, `users.*`, or `roles.*` to organization operations by assumption.
3. **Use defense in depth:** future routes must authenticate with the session-bound user, enforce approved capabilities and scope, validate allow-listed input, then rely on RLS/database checks as the data boundary. Test direct REST access as well as routes. Never use client-supplied user IDs or unit IDs as proof of entitlement.
4. **System-owned values:** generated IDs, creator/actor, timestamps, version/ownership snapshots, lifecycle state, audit metadata, and derived access attributes must not be client-controlled. No self-assignment to a unit or funding owner.
5. **Unit-scoped record visibility:** policy must specify creator, owning-unit colleagues, authorized cross-unit staff, Procurement, and historical access for former members. Until that is decided, there is no safe unit-wide PR visibility policy.
6. **Privileged operations:** avoid service-role bypass for normal user actions. If controlled imports/maintenance are approved, isolate the operation and actor/source trace; narrow function execution and grants. Table owner/migration control is adequate for the current empty identity foundation, not a production administration process.
7. **Audit access:** audit read roles and grants need review; `TRUNCATE` is not row-filtered by RLS. Prevent clients from modifying or truncating audit evidence.

## 7. Dependencies and risks

- **Identity / HR:** `auth.users.id` is the system identity, while `profiles` is user-editable display information. No verified staff identifier crosswalk exists. Account provisioning, deactivation, duplicate staff accounts, and employment/assignment events need a controlled mapping source.
- **RBAC:** the permission catalog and role mappings represent capabilities only. No new permission or real role assignment is justified by this inspection. Existing procurement access is broad register access, not per-unit authorization.
- **Accounting:** budget lines point to COA account/year only; journals point to COA accounts and periods. Unit ownership can be a reporting dimension, funding allocation, or both, but the repository does not establish which. Avoid changing COA parentage or encoding organization into account codes. Confirm whether funding attribution is carried to journal lines and how corrections/reporting work before accounting integration.
- **Budget model:** planned amounts are not evidence of appropriation, availability, reserved balance, or legal commitment. Do not interpret `planned_amount` as spendable balance. Distinguish availability check, reservation/pre-commitment, commitment, and payment.
- **Currency:** IQD is the base/reporting design and IQD/USD are the initial transaction currencies. Rate source and selection by stage, commitment event, rounding, and FX accounting remain unresolved; do not derive funding amounts by converting drafts.
- **History:** Phase 5B.1 snapshots have no effective-date semantics. Selecting latest `recorded_at` for historical or current ownership would introduce an unapproved rule.
- **Privacy:** staff assignment data is sensitive. Request only necessary identifiers and assignment evidence; limit exposure and retention under University policy. Do not use public contact/website details or uploader metadata as assignment proof.
- **Operational retrofit:** implementing a user-owned PR now could require ownership/RLS/audit retrofit when unit access rules arrive. Implementing budget ownership directly on `budget_lines` could conflict with cross-unit funding or multiple allocations.
- **Migration drift:** only repository migration files and repository-local validation reports are available here. Hosted deployment state, applied migration ledger, grants, RLS, and data have not been checked.

## 8. Step-by-step implementation plan

The following is a gated roadmap, not approval to start implementation.

1. **Verify the environment read-only.** Confirm branch/working tree and compare repository migrations with the authorized target environment’s migration ledger and schema using an approved read-only procedure. Do not infer hosted state from source files or local validation.
2. **Resolve and document institutional evidence.** Obtain the approved unit register/source and change custodian; staff-to-unit source, account matching and assignment-effective rule; membership multiplicity/acting/on-behalf rules; funding owner and cross-unit/multiple allocation rules; and financial authority/availability/reservation/commitment events. Refer unanswered policy items to the University function with authority; do not infer named approvers.
3. **Confirm the identity/version contract.** Decide how official source identifiers map to stable unit UUIDs, how snapshots are certified, what effective date means, how retroactive corrections and retirement/reorganization preserve history, and which snapshot a financial record records. `recorded_at` remains provenance only.
4. **Plan membership only after its prerequisite rules exist.** Define separate person-to-unit assignments with approved effective-time and source provenance. Decide multiple membership behavior. Do not add primary unit, manager, position, delegation, or approval semantics unless independently required. Keep membership out of authorization until its active/as-of evaluation and scope are tested.
5. **Choose a budget ownership/allocation model from confirmed rules.** Determine whether a budget line has one owner or whether one appropriation can be allocated across units. Preserve existing `(financial_year, account_id)` behavior until a backward-compatible additive design is approved. Define availability, reservation, commitment, release, and year-end independently.
6. **Approve transaction ownership fields and history.** For PRs, model requester identity, requesting unit, and funding unit separately. Choose stable identity plus immutable version references according to approved effective-time semantics. Do not retrofit an existing PO as a PR or add organizational ownership to unrelated records without a reporting/accounting decision.
7. **Design capabilities and data scopes.** Specify what actions each capability permits and how it combines with membership and record ownership. Determine own/unit/cross-unit and former-member visibility. Only then define permission catalog additions, RLS policies, route checks, and authorized role assignments through the University’s approved process.
8. **Implement as additive, reviewable slices.** Preserve historical migrations. Add only approved tables/columns/functions and narrow grants. Keep existing supplier/PO, COA, budget, currency, and journal behavior intact unless a separately approved integration requires change. Make audit writes append-only and reviewable.
9. **Validate locally before any deployment proposal.** Apply the complete migration chain in disposable local PostgreSQL/Supabase with synthetic units, users, budgets, and PRs. Exercise constraints, historical snapshots, direct RLS access, route-level authorization, transaction rollback, and existing workflows. Deployment is a separate approval step.

## 9. Required tests

Test cases should be written against approved semantics, not guessed policy values.

### Database and migration tests

- Full empty-to-current migration chain applies; existing supplier, PO, currency, exchange-rate, COA, journal, and budget structures/behavior remain intact.
- Organization tables stay empty absent explicit controlled seed/load; no type enum/check or fixed organizational list exists.
- Stable unit identity survives rename/re-parent/retirement scenarios; referenced historical versions cannot be rewritten/deleted; generic depth/branches and new type values work as data.
- Approved source-key uniqueness and membership validity constraints only after policy defines their scope; multiple simultaneous memberships are tested if permitted.
- Funding model tests distinguish requesting and funding units; if multiple allocations are permitted, totals, duplicate allocations, over-allocation, cross-unit funding, reversals, and deletion restrictions are covered.
- Budget availability, reservation, commitment, release, partial fulfillment, cancellation, and year-end are separate events if implemented; each has atomicity and invariant tests.
- `budget_lines` current unique `(year, account)` constraint and existing amount checks are preserved or changed only through a reviewed compatibility migration.
- Historical PR/PO/journal references preserve the originally selected unit/version even after a later structural snapshot; no implicit current/as-of lookup is used.
- Audit trigger/event writes capture the approved actor and source and cannot be altered/truncated by application clients; privacy-sensitive values are excluded or minimized.

### Authorization and API tests

- Anonymous, authenticated-without-capability, capability-only, correct membership/scope, wrong-unit membership, former membership, delegated/on-behalf and cross-unit scenarios follow approved rules; membership alone never grants an action or approval.
- Direct database/PostgREST requests are denied where route UI is hidden; RLS and grants fail closed, including line rows reachable through parent records.
- Clients cannot spoof user, creator, owner/funder, status, timestamps, approval fields, unit-version selection, or audit metadata.
- No hierarchy-descendant access unless an explicit approved rule exists; test parent/child access isolation.
- Any privileged import/admin path is unavailable to ordinary application roles and records its authorized operator/source.

### Application / regression tests

- Validation allowlists reject unknown/system-controlled fields and validate IDs/amounts without floating-point monetary arithmetic.
- User authorization and module navigation remain separate from membership and unit scope.
- Existing supplier/PO tests, accounting/COA tests, exchange-rate tests, and budget behavior continue to pass.
- UI presents requester, requesting unit, and funding unit distinctly and does not imply that any one establishes the others.
- Local integration tests use synthetic data only. Do not use hosted Supabase as a fallback for unavailable local validation.

## Inspection conclusion

The repository already has an empty, generic, historically safer organizational identity/type/version seam, but has no operational unit data, employee memberships, funding ownership, or unit-scoped authorization. The smallest next step is institutional evidence and policy resolution, not another organization schema or a user-owned PR implementation. Budget ownership should remain separate from requesting-unit ownership, and `budget_lines` should not be altered until the University confirms whether ownership is singular or allocations can be split. No Soran University office, role, unit, hierarchy, or approval rule is assigned by this report.

## Stop condition

This inspection report is the only authorized file change. No implementation, SQL execution, migration, test run, hosted Supabase access, production-data change, deployment, commit, or push is part of this task.
