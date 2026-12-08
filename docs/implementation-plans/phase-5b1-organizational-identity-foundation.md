# Phase 5B.1 – Organizational Identity Foundation

## Purpose and scope

Planning-only implementation plan for a generic, empty organizational identity foundation. It must create architectural value without deciding Soran University's current organization, operational data source, membership rules, authorization scope, or effective-date policy.

**Approved invariant:** **Organizational change is data, not schema.** Adding, renaming, re-parenting, retiring, or introducing an approved organizational-unit type must not by itself require changes to the core financial transaction schema. Historical financial ownership must remain attributable to the organizational context that applied to the original transaction.

## 1. Verified repository facts

- Current checkpoint is `df54529` on `dev/phase-5-procurement-expenses`. Existing schema is represented in additive Supabase migrations. No organizational-unit/type/version or user-to-unit membership tables, records, source feed, or application UI exist in this repository.
- `profiles` contains display name and preferred language. The auth-user trigger reads `raw_user_meta_data` only for those display fields. Users can update their own profile; it is not a trusted organization assignment source.
- `roles`, `user_roles`, `role_permissions`, and `permissions` represent RBAC capabilities. `has_permission()` evaluates those assignments; they do not represent organizational membership or hierarchy.
- `budget_lines` is keyed by financial year and chart-of-accounts account and has no organizational owner. Supplier/PO records have no unit ownership. The existing schemas cannot be repurposed as organizational identity.
- Phase 5 currencies are already data-backed by `currencies`; exchange-rate records are append-only and have forced RLS with narrowly limited grants. This demonstrates existing patterns but does not establish a need for authenticated organizational-data access.
- Existing permissions and route helpers are capability-oriented. No policy authorizes any role to maintain organizational data. The baseline migration includes broad historical grants in some tables, while later financial migrations demonstrate safer revoke/limited-grant/forced-RLS patterns.
- The consolidated business specification is approved for technical planning only. It requires organizational requesting units eventually, distinct PR/PO stages, eventual budget control and reporting, immutable historical financial evidence, and data-driven configurable rules. It does not provide actual source data, unit identifiers, or governance.
- Official public Soran University pages provide contextual evidence of a varied structure (Presidency, Vice-Presidencies, faculties/departments, research centres, administrative directorates). They are not an approved machine-readable master dataset and must not be seeded as institutional configuration.
- Prior local database validation covered the currency migration only. It is not evidence that the proposed organizational model has been applied or validated.

## 2. Decisions required now versus later

### Required to safely implement an empty generic foundation

- Preserve stable internal UUID identity and generic type/hierarchy extensibility.
- Decide that database owner/migration-controlled operations are sufficient for this phase, with no authenticated read/write surface and no assigned permission.
- Define a minimal immutable **recorded snapshot/version** shape that stores structure values and provenance without claiming that it is current or valid at a particular business date.
- Ensure financial records can later reference a stable unit UUID and a specific version UUID without changing the core financial schema when organization data changes.

These are architectural design choices supported by the approved invariant. They do not require selection of the current organization source, real unit types, official identifiers, or users.

### Required before real Soran University organizational data is loaded

- Confirm authoritative organization source/custodian and controlled load/change process.
- Confirm initial official type values, unit names/codes, and source-key mapping.
- Confirm who approves additions, renames, re-parenting, retirement, mergers, and splits.
- Decide effective-date/time conventions and whether retroactive correction or bitemporal history is required.

### Required before user memberships are loaded

- Confirm authoritative membership source, assignment administrators, multiplicity, primary-unit need, valid-from/to and future-date semantics, and user offboarding/history handling.
- Define whether any position/manager/delegation data is needed. It is not included in 5B.1.

### Required before organizational data drives authorization or PRs

- Approve whether a requester must be an active member of the owning unit, who can see own/unit/cross-unit drafts, treatment of prior members, and whether hierarchy affects access. Do not infer any of these from the presence of organization tables.
- Approve PR owner cardinality and record-time unit-version reference behavior. Resolve the PR plan's minimum fields, creation permission, draft visibility/editing, and required lines before implementation.

### Required before budgets or production workflow go live

- Approve budget owner/cardinality and whether ownership belongs on `budget_lines` or separate allocations; reservation/commitment/release timing; cross-unit funding; approval/sourcing/payment authority; audit and retention requirements; and effective-date/current-version selection rules.
- None of these decisions blocks an empty, owner-controlled identity/type/version schema. They do block operational use in the affected workflow.

## 3. Evaluation of the two options

### Option A — Identity + type + minimal immutable version seam

Create data-driven unit types, stable unit identity rows, and append-only structural snapshot rows. A snapshot records the unit's label/code/type and generic parent snapshot plus when the row was recorded and by what controlled actor. It has no valid-from/to interval, `is_current`, timezone, inclusive/exclusive boundary, or automatic “as-of” selector.

**Value:** A future PR, budget allocation, PO, receipt, invoice, accounting record, or payment can retain both `organizational_unit_id` and the exact `organizational_unit_version_id` used when the financial record was created/committed. Subsequent snapshots do not rewrite that reference. New unit types and units are catalog/data rows, not DDL changes.

**Limit:** Without approved effective-time semantics, the snapshot means “structure recorded for this identity at this recorded point,” not “structure legally applicable at business event date.” There is intentionally no API or production data, and consumers cannot infer which snapshot is current or appropriate for a backdated transaction.

### Option B — Identity + type only

Create `organizational_unit_types` and stable `organizational_units` identities, omitting names/types/hierarchy snapshots, memberships, and financial references until temporal rules are known.

**Value:** Smallest table count; permits new types and identities as data.

**Risk:** It cannot preserve what a unit was called, how it was categorized, or where it sat in the hierarchy when a financial event occurred. Adding a later version relation is possible, but the current foundation would not provide a safe reference target for financial records if another feature proceeded early. Mutable attributes on the identity row would violate historical attribution; forbidding all labels/hierarchy also makes the foundation nearly unusable and does not advance historical safety.

### Decision

Choose a **reduced Option A**: type catalog + stable identity + minimal immutable recorded snapshot. This is the smallest option that creates genuine value under the invariant. Do not add effective intervals or any current/as-of selection policy. Option B should wait because it provides no historical context reference for a financial record and invites either later schema redesign or premature mutable labels. The version seam remains useful even while policy-dependent version selection is deferred.

## 4. Selected Phase 5B.1 implementation slice

Add only three empty, owner/migration-controlled tables with primary/foreign keys, generic integrity checks, and indexes:

1. `organizational_unit_types` — extensible category records; no seed rows.
2. `organizational_units` — stable UUID identities only; no actual unit records.
3. `organizational_unit_versions` — immutable recorded structural snapshots; no real versions.

No UI, API, authenticated table read/write, capability definition, real role assignment, organization import, membership, financial ownership column, or workflow behavior is in this phase. A database owner or explicit migration process may populate synthetic local fixtures for validation; this is not a production administration workflow.

## 5. Proposed schema

### `organizational_unit_types`

- `id uuid PRIMARY KEY DEFAULT gen_random_uuid()` — stable type identity.
- `type_code text NOT NULL UNIQUE` and `display_name text NOT NULL` — generic reference values. Any format/length constraints must be broad syntax/size limits, never a fixed list of allowed categories.
- Optional `description text` only if useful; `created_at timestamptz NOT NULL DEFAULT now()` and system provenance may be included.
- No `is_system`, fixed category enum/check, behavior flags, or type-to-parent restrictions. A future approved category is inserted as a data row through a then-approved controlled process, without a schema or TypeScript change. Do not seed speculative categories.
- To keep history simple, these rows are immutable in 5B.1. Type rename/deprecation semantics and any type-version relation are deferred; new type identity/data can be added without DDL.

### `organizational_units`

- `id uuid PRIMARY KEY DEFAULT gen_random_uuid()` — stable internal identity, independent from mutable institutional labels/codes.
- `created_at timestamptz NOT NULL DEFAULT now()`; optionally migration-controlled `created_by` if actor provenance has a well-defined non-null owner. Do not accept client values.
- No unit code/name/type/parent column in the identity row: those belong in immutable snapshots so a future update cannot alter what an old financial reference displays.
- No type-specific columns such as `faculty_id`, `department_id`, or `directorate_id`.
- No actual rows or externally defined identifiers are inserted in 5B.1.

### `organizational_unit_versions`

- `id uuid PRIMARY KEY DEFAULT gen_random_uuid()` — immutable snapshot identity; this is the reference future financial records preserve.
- `organizational_unit_id uuid NOT NULL REFERENCES organizational_units(id) ON DELETE RESTRICT`.
- `organizational_unit_type_id uuid NOT NULL REFERENCES organizational_unit_types(id) ON DELETE RESTRICT`.
- `unit_code text NULL`, `unit_name text NOT NULL` — snapshot values. They are data, not keys; distinct units may share labels/codes unless later source policy defines stronger rules. Do not infer a format or uniqueness scope.
- `parent_version_id uuid NULL REFERENCES organizational_unit_versions(id) ON DELETE RESTRICT` — generic parent snapshot, permitting arbitrary depth/branches. No `faculty_id`/`department_id`/`directorate_id` relations.
- `recorded_at timestamptz NOT NULL DEFAULT now()` and optional system-controlled `recorded_by uuid NULL REFERENCES auth.users(id) ON DELETE RESTRICT` — database/migration provenance, not effective time. Null actor is permitted for a schema migration/system operation if no user actor exists.
- Optional `version_number integer` scoped unique to unit, generated/assigned only by a controlled owner operation if needed. No client-supplied version numbers.
- No `valid_from`, `valid_to`, `is_current`, `validity` status, timezone convention, or automatic selection function. `recorded_at` must never be presented as the effective date.
- Version records are append-only for application access; owner/migration changes should also append rather than update. Parent snapshots must belong to a different unit identity and cannot form a cycle. Enforce at minimum no self-identity parent; any recursive/cycle-safe integrity mechanism must be validated locally before inclusion.

The first snapshot for a unit establishes a recorded structure, but the database does not decide that it is the present/current unit state. There must be no authenticated endpoint that uses “latest recorded” as an operational answer until University source, effective-time, correction, and selection rules are approved.

## 6. Extensibility and historical-safety guarantees

- **New unit:** create a stable UUID and an initial snapshot using an already-approved type row. No core financial schema change.
- **New category/type:** insert a new type-catalog row through a future authorized source process. No PostgreSQL enum, fixed `CHECK`, TypeScript union, or migration-per-type.
- **Rename or code change:** append a new snapshot with the same stable unit UUID and new labels. Historical financial references retain the older version UUID and labels.
- **Re-parent/move:** append a new snapshot with the same unit UUID and a parent-version reference representing the new structure. Old snapshot links remain unchanged. Effective date and which snapshot applies to a transaction remain unresolved.
- **Retirement/closure:** retain unit and version rows; do not delete or repurpose them. A closure marker/effective period is not part of 5B.1 and must be added only after policy is approved. Until then, the foundation cannot declare a unit operationally retired.
- **Merger/split:** create successor unit identities and snapshots; retain predecessor identities/snapshots. Explicit successor/lineage links and treatment of open financial records are deferred. Never redirect historical financial references to a successor.
- Future financial rows should store the stable `organizational_unit_id` plus the chosen immutable `organizational_unit_version_id` (or an explicitly approved equivalent snapshot). That reference freezes the original context even if live structure changes. A future effective-date rule selects the version at transaction time; this plan does not invent that rule.

This guarantees that the schema has a durable historical reference seam. It does not claim complete bitemporal reconstruction, retroactive correction, source approval history, or a production-ready as-of organization service.

## 7. Permissions, RLS, grants, and system-owned fields

- **No authenticated write path is justified yet.** No organization custodian, source of record, data values, or assignment authority has been confirmed. Do not add organizational permission definitions, API/UI, or role assignments just to make empty tables editable.
- Revoke table privileges from `PUBLIC`, `anon`, `authenticated`, and service-role clients unless deployment conventions require a carefully scoped non-client privilege; no authenticated SELECT/INSERT/UPDATE/DELETE/TRUNCATE grants.
- Enable and FORCE RLS on all three tables with no authenticated policies. This is fail-closed for PostgREST roles. Database owner/migration process remains the only population mechanism in this phase; validate owner behavior explicitly because table owner/superuser and `BYPASSRLS` have distinct semantics.
- Do not use current `procurement.*`, `budget.*`, `users.*`, or `roles.*` permissions for organization data. Capability names/administration policy are deferred until a controlled maintainer is approved.
- All IDs, recorded timestamps, version numbers, recording actor, and relationships are system/owner controlled. No client controls type assignment, parent reference, name/code snapshot, creator, or history rows.
- If the database has no controlled owner-only path for routine data maintenance after deployment, keep the catalog empty until a separately approved admin/import operation exists. Do not silently enable authenticated writes.

## 8. Exact proposed implementation files

If this plan is later approved for implementation, the only initially justified files are:

- `supabase/migrations/<timestamp>_phase_5b1_organizational_identity_foundation.sql` — create the three generic tables, PK/FK/check constraints and lookup indexes; enable and FORCE RLS; revoke all client privileges; define no real data, policies, permissions, or auth write operations.
- `supabase/tests/phase_5b1_organizational_identity_foundation.sql` only if a local SQL test convention is established; otherwise keep SQL validation as an explicitly recorded local manual procedure, consistent with current repository practice.

No application code, API, component, validation helper, TypeScript unit union, permission catalog row, or role assignment is justified in Phase 5B.1. `AGENTS.md`'s installed Next.js guide requirement applies before any later application-code work, not this SQL/document planning.

## 9. Migration and backward compatibility

- Add one timestamped migration after the current currency/exchange-rate foundation. Do not edit existing baseline, budget, Phase 5A, or currency migrations.
- The migration creates empty tables and indexes; it performs no backfill, organization-chart seed, type seed, profile mutation, role change, auth metadata change, budget/PO change, or financial ownership alteration.
- Existing suppliers, POs, currencies, exchange rates, journals, and budget lines remain unchanged. No new FKs are added to financial tables in 5B.1.
- New unit/type/version records are separate data operations after institutional approval. Adding them must not require another migration. Adding a category must not require an enum/check/TypeScript change.
- Treat created versions as permanent once referenced. Rollback in a disposable local database may remove new objects; a data-bearing environment must never drop referenced organizational identities or versions. Prefer forward repair and retain history.
- Do not add unique constraints on unit name/code until the source defines their stability and uniqueness scope. Generic keys and FK integrity must not encode University structure.

## 10. Unit/application tests

There is no application surface in this phase, so no application tests are needed or justified. If a minimal SQL test harness is available, cover:

- Empty migration succeeds after the complete current migration chain and does not alter existing table rows/grants.
- Anonymous/authenticated clients cannot read or mutate any organization table; no role permission was added or assigned.
- Owner/migration fixtures can create a type, unit, initial snapshot, and generic parent/child snapshots with arbitrary depth and mixed branch types without DDL.
- A new type and unit are represented as data with no enum/check/TypeScript change.
- Snapshot history remains unchanged when a later snapshot records a renamed/re-coded or moved unit; earlier IDs and parent links remain resolvable.
- Referenced types, units, and versions cannot be deleted; identity cannot be reused for a different unit; invalid and self/cyclic parent relationships are rejected where enforced.
- No effective-date/current/as-of behavior is inferred from `recorded_at`; tests/documentation reject such a selector until policy is added.

Do not create/run automated tests for this planning-only task. These are future implementation acceptance criteria.

## 11. Local PostgreSQL/Supabase validation

Before accepting implementation, use a disposable local PostgreSQL/Supabase environment only:

1. Apply the entire migration chain from empty and verify no changes to existing schema behavior/data.
2. Apply the new migration over a local database with Phase 5 suppliers, POs, currencies, rates, budget lines, and accounting objects; inspect exact grants, policies, and FORCE RLS status.
3. As `anon` and `authenticated`, verify no SELECT or mutation path. As the intended migration/table owner, create synthetic type/unit/version fixtures and prove database writes are owner-controlled.
4. Insert an unanticipated type and unit through SQL data changes only; add deep/mixed hierarchy; prove no DDL or application union is required.
5. Append snapshots for rename and move; verify the old snapshot, parent links, and IDs remain unchanged. Test retirement/successor examples without deleting/redirecting predecessors.
6. Verify FK delete restrictions, uniqueness rules only where included, and cycle protection if included. Confirm `recorded_at` is recording provenance only and no “current” selector exists.
7. Confirm no role assignments, real organization rows, memberships, financial ownership fields, or hosted changes.

Use synthetic local fixture data only. Never use hosted Supabase or production organization/user data as a validation fallback.

## 12. Deliberately deferred functionality

- Actual Soran University organizational units, public-chart seed data, initial type rows, source identifiers, and data import/synchronization.
- Organizational type/unit administration permissions, authenticated reads/writes, admin UI/API, and role assignments.
- Effective dates, timezone/boundary rules, current-version selection, as-of lookup, retroactive corrections, bitemporal history, and source approval workflow.
- Closure/retirement markers, merger/split successor lineage, open-record transfer, and complete reorganization audit/retention policy.
- User memberships, primary unit, managers, positions, delegates, identity provisioning, and HR functionality.
- Hierarchy-derived authorization, descendant access, organizational access control, and RLS helper functions.
- PRs, budget ownership/allocation/ledger behavior, unit-owned financial references, PO/receipt/invoice/accounting/payment changes, and reporting changes.

## 13. Criteria before Phase 5B.2 memberships or Purchase Requisitions

Phase 5B.2 memberships must not proceed to real data or access use until the University has approved:

- the authoritative membership source/custodian and controlled assignment process;
- user/membership multiplicity, valid-from/to and future-date semantics, termination/offboarding handling, and whether a primary unit is needed;
- the approved relationship between a membership and a unit identity/version, including which date determines active membership;
- who administers memberships and the minimum audit evidence/retention requirements.

Purchase Requisitions must not reference organizational ownership or use membership for authorization until, in addition:

- authoritative unit records/types and their controlled load process are approved and loaded;
- unit-version selection semantics are approved for PR creation and historical display (without rewriting old owners);
- requester eligibility, on-behalf authority, one/multiple owning-unit rules, and own/unit/cross-unit draft visibility are approved;
- required draft header/line fields and create/edit/delete behavior are resolved sufficiently for the requested PR slice;
- RBAC capabilities are approved separately from membership and hierarchy. No manager or hierarchy-derived access is implied.

Budget ownership remains a separate later decision and must not be inferred from PR ownership.

## 14. Stop condition

This plan recommends reduced Option A and is the complete deliverable for this planning task. Implementation should stop at empty, owner-controlled identity/type/snapshot tables. Do not load real University data or enable authenticated access until their respective prerequisites are approved. Do not modify the organizational-units plan, Purchase Requisitions plan, decision register, code, migrations, tests, hosted Supabase, production data, deployment, credentials, or `main`; do not commit or push.
