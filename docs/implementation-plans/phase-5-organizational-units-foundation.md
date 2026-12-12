# Phase 5 Organizational Units Foundation

## Purpose and scope

Planning-only investigation of the smallest authoritative organizational-unit and user-membership foundation SU-IFMS needs before implementing unit-owned financial workflows. This is not an HR system and does not define Soran University’s actual organization, populate memberships, or assign managers. It does not modify the Purchase Requisitions plan or authorize implementation.

### Approved architectural invariant

**Organizational change is data, not schema.** Creating, renaming, re-parenting, retiring, or introducing an approved new type of organizational unit must not by itself require changes to the core financial transaction schema. Historical financial ownership must remain attributable to the organizational context applicable to the original transaction. Organizational identity must therefore be stable and distinct from mutable names, codes, types, and hierarchy. This invariant is an SU-IFMS architectural requirement; it does not approve any particular current organization chart or category list.

## 1. Verified repository facts

- The repository at `df54529` on `dev/phase-5-procurement-expenses` has no organization, faculty, department, directorate, office, organizational hierarchy, user-unit membership, primary-unit, unit-manager, or unit-delegation table or application model. A repository-wide search across migrations, application code, components, configuration, documentation, and tests found no authoritative data for these concepts.
- Existing database migrations are the schema source of truth in this workspace. They define `profiles(user_id, full_name, preferred_language, created_at, updated_at)`, `roles`, `permissions`, `role_permissions`, and `user_roles`. A role assignment grants capability permissions; it does not identify the user's organizational membership. Do not reinterpret RBAC as unit membership.
- `handle_new_user()` reads only `raw_user_meta_data.full_name` and `.preferred_language` when creating a profile. No migration consumes unit, department, faculty, manager, or membership claims from auth metadata. Auth metadata is therefore not an authoritative institutional source in this repository.
- `profiles` permits users to update their own profile under existing policies, so it is not an appropriate authoritative store for a user's unit or manager. `components/user-profile.tsx` displays a name, email, roles, and permissions; it has no organizational fields.
- The `supabase/config.jsonc` defines local Supabase development configuration; it provides no institution structure or membership seed/configuration. Repository migrations contain no Soran organizational-unit seed data. No application data export or user/unit roster is present in tracked repository files. This investigation does not query any live database or auth tenant.
- `has_permission(module, action)` uses `user_roles → role_permissions → permissions` to decide capabilities. `src/lib/authorization.ts` performs the corresponding session-bound permission lookup. These are capability controls only.
- Existing `budget_lines` identify a financial year, chart-of-accounts account, and planned amount. They do not identify a department/unit, budget owner, or unit membership. Existing accounting and procurement schemas likewise do not supply organizational ownership.
- The Procurement & Finance consolidated specification is approved for technical planning only. It states that departments/requesting units create internal requisitions; requisitions and POs are distinct; budget control and reporting are eventual requirements; budget effects require auditable ledger entries; creators cannot finally approve their own transaction; and definitive responsibilities of Finance, General Contracts, Magazines/Supplies, Engineering/Projects, and academic units require University confirmation. The research-derived names and mappings are expressly not verified institutional policy.
- The Purchase Requisitions foundation plan identifies the missing unit and membership model as a blocker to true unit-scoped access. Its intended eventual process distinguishes requester, budget review, sourcing review, approval, and PO creation, while deliberately stopping short of workflow and budget integration.

## 2. Official-source context versus approved SU-IFMS decisions

The official Soran University [organizational-chart page](https://main.soran.edu.iq/about/organizational-chart) presents the University through the Presidency, three Vice-Presidencies, faculties and departments, the Scientific Research Centre and other centres, and administrative directorates. Its chart also represents administrative and financial structures alongside academic structures. The official [About page](https://main.soran.edu.iq/about) states that the University has five faculties and a research centre and describes its scientific departments. These pages are evidence that the institution has a structured organization and varied branch/entity concepts.

This public material is **context, not an approved machine-readable master dataset**. It does not establish canonical identifiers, current complete records, entity type taxonomy, parent relationships, effective dates, membership assignments, or financial authorization. The public pages may change and must not be treated as a permanent organization definition. Do not copy their units, names, or relationships into a migration. Obtain an authoritative source and controlled load/update process from Soran University.

The approved SU-IFMS decisions are architectural: organizational data must be extensible and historically safe; organizational structure and membership are separate from RBAC; future financial workflows require organizational ownership. Specific unit data, types, maintenance authority, access semantics, and history policy remain unresolved.

## 3. Authoritative repository model finding

There is no repository-backed authoritative model to reuse. In particular:

- `roles` / `user_roles` must remain RBAC and must not be treated as departments or unit assignments.
- `profiles` is a user-facing profile record, and its self-edit policy rules it out as the authoritative membership source.
- Auth user metadata is used only for initial display profile fields and is not governed as an institutional assignment feed.
- `budget_lines.account_id` and `chart_of_accounts` describe accounting classification, not organizational ownership.
- Business-specification examples of University units are descriptions of areas requiring confirmation, not a canonical organization chart or permission to seed units.

Accordingly, there is no model to reuse; the smallest safe step is a generic, separately administered type catalog, unit identity/hierarchy, unit-structure history, and effective-dated user membership, populated only through a controlled process from a University-confirmed source.

## 4. Business requirements that require organizational ownership

The approved design direction requires organizational attribution eventually for:

- Identifying which requesting department/unit owns an internal requisition, separately from the individual who created it.
- Scoping access so authorized requesters can work with their unit's records, while reviewers see only records covered by their capability and organizational scope.
- Reporting requests and eventual expenditure by originating/owning unit.
- Relating future budget authority or allocations to an accountable organizational owner. Current budget lines do not provide that dimension.
- Maintaining segregation of duties and audit attribution across requester, budget reviewer, procurement, approver, receiver, accounting, and payment capabilities.

These are architectural ownership needs, not approval of particular unit names, reporting rollups, user assignments, or an access/delegation policy. A person's RBAC capability and their unit membership are separate facts; access may require both.

## 5. Unresolved Soran University institutional requirements

- What is the authoritative organization chart/source of record and which organizational entities are in scope for SU-IFMS financial ownership? Who owns reconciliation and updates?
- Which official organizational-unit types and localized names/categories should initially be loaded; who may approve a new type; and whether any parent/type combinations are invalid. The type model must remain data-driven even as these initial decisions are made.
- Which official codes are stable identifiers versus changeable labels, their uniqueness scope, and whether each source has a permanent identifier that can be retained for reconciliation.
- Which organizational events require version history, their effective-time convention, whether retroactive corrections are allowed, and how a record's “as-of” organization version is chosen.
- How rename, move/re-parent, closure/retirement, merger, and split events are approved and represented. A merger/split must not rewrite or repurpose prior unit identity; successor/correspondence links, if needed, require policy.
- Who can maintain unit and membership records, how changes are approved, and what verified HR/identity feed or controlled administrative process supplies them.
- Whether users can belong to multiple units, which unit is primary if any, how memberships become active/inactive, whether future-dated memberships are allowed, and whether an end date is inclusive.
- Whether managers are organizational positions, per-unit assignments, delegated authorities, or workflow capabilities; who appoints them; delegation scope/time limits; and conflict/segregation constraints. No manager/delegate convention exists in repository evidence.
- For each financial record, whether ownership is a single unit or can involve several units; whether parent units inherit access/reporting; and how cross-unit requests or funding are represented.
- Which capabilities can view own, unit, descendant-unit, or all-unit records, and whether scope is evaluated at current membership or preserved as-of the transaction event. Which reviewers may see drafts is unresolved.
- How the organizational owner of a budget line relates to financial year, fund source, account coding, delegated budget authorities, and transfers. The consolidated spec leaves budget reservation timing and year-end behavior unresolved.
- Whether membership history is retained indefinitely or under a confirmed retention policy, and which changes require durable audit records.

## 6. Assumptions that must not be encoded

- Do not seed or hard-code actual faculties, departments, directorates, offices, unit codes, parent-child links, or named managers from research, public references, or guessed naming.
- Do not encode unit categories in a PostgreSQL enum, fixed `CHECK` list, TypeScript union, or migration-per-category pattern. Do not seed speculative categories. A University-approved new type must be addable as data through the governed catalog process.
- Do not use RBAC roles, email domains, profile names, user metadata, or self-entered profile fields as unit membership or evidence of authority.
- Do not assume exactly one unit per user, a primary unit, exactly one root, fixed hierarchy depth, or that every unit must have a parent. Do not assume membership grants capability, a capability proves membership, hierarchy grants descendant access, a parent inherits children's financial access, or a manager becomes an approver.
- Do not assume unit ID, code, name, type, or parent will remain unchanged for the life of financial records. Never repurpose a stable unit UUID for a different institutionally distinct unit.
- Do not infer membership activity from user login status or make users self-assign, approve, or edit their own organizational membership.
- Do not silently cascade access to child units; hierarchy for reporting does not automatically imply authorization inheritance.
- Do not make this foundation an HR/personnel, payroll, identity provisioning, job-position, committee, delegation, or authority-limit system.
- Do not add organizational ownership to `budget_lines`, requisitions, POs, or other financial records as part of an organizational-model plan unless the business ownership contract is separately approved.

## 7. Smallest recommended generic model

After the University identifies the authoritative source and approves basic governance, use a data-driven type catalog, stable unit identity, generic hierarchy, and effective-dated membership. Do not seed institutional units or types. The structure must permit new entity records and new type records without a schema or TypeScript change.

### `organizational_unit_types`

- `id uuid primary key default gen_random_uuid()` — stable type identity.
- `type_code text NOT NULL UNIQUE` and `display_name text NOT NULL` — values governed as data. The code and name constraints must be generic format/length constraints only, never a whitelist of categories.
- Optional description and provenance/timestamps as approved. Do not assign behavior such as access, budget ownership, or allowed parent types to a type row unless separately governed.
- Adding a legitimate University type is an authorized catalog-data operation, not an enum/check/TypeScript/migration update. Role/capability to add types remains to be decided.

### `organizational_units` (stable identity)

- `id uuid primary key default gen_random_uuid()` — permanent internal identity, independent of official code, name, type, and parent.
- `source_system text NULL` and `source_identifier text NULL` — optional source-key pair only if the confirmed source provides a stable external ID. Do not substitute a mutable code for a permanent identity. Uniqueness applies to the pair when present.
- No `faculty_id`, `department_id`, `directorate_id`, or other type-specific parent columns. Type-specific structures must not require schema redesign.
- The unit identity row should be minimally mutable. Display attributes and parent relation belong in structure versions, not in-place edits that silently change the apparent historical context.

### `organizational_unit_versions` (minimum historical seam)

The architectural requirement makes a wholly mutable unit row insufficient: an old financial row referencing that UUID alone would show a new name/parent after a rename or move. The smallest safe schema proposal therefore includes an append-only version relation (or a demonstrated equivalent) from the start, without implementing a full organization-change workflow:

- `id uuid primary key` — immutable version identity.
- `organizational_unit_id uuid NOT NULL REFERENCES organizational_units(id) ON DELETE RESTRICT`.
- `organizational_unit_type_id uuid NOT NULL REFERENCES organizational_unit_types(id) ON DELETE RESTRICT`.
- `unit_code`, `unit_name` and optional source-provided description/localized names for this version.
- `parent_version_id uuid NULL REFERENCES organizational_unit_versions(id) ON DELETE RESTRICT` — generic parent/child relation over versions, so hierarchy at a given point can be reconstructed without type-specific columns. Parent must refer to a valid version under approved temporal rules.
- `valid_from`, `valid_to` only after effective-time semantics are approved; `recorded_at`, `recorded_by`, and optional correction/supersession provenance are system-maintained. Never UPDATE a published version to change historical attributes; append a replacement version.
- A unit's current version is a lookup based on approved validity rules, not a mutable `is_current` flag that rewrites history. Enforcing non-overlapping versions and acyclic versioned hierarchy requires local-tested database constraints/transactions.

This is a minimum historical reference seam, not a complete bitemporal audit/change workflow. If Soran University requires retroactive corrections, exact “known at transaction time” reconstruction, or legal-grade audit, requirements may justify additional recorded-time/supersession structures before production use.

### `organizational_unit_memberships`

- `id uuid primary key default gen_random_uuid()`.
- `user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT` — preserve referenced membership history; account lifecycle/anonymization policy must be resolved before deployment.
- `organizational_unit_id uuid NOT NULL REFERENCES organizational_units(id) ON DELETE RESTRICT`; a membership relates a person to a stable unit, not to an RBAC role.
- `valid_from` and nullable `valid_to` define date-effective membership only after inclusive/exclusive semantics are approved; `valid_to IS NULL` may mean open-ended if confirmed.
- A uniqueness/exclusion rule should prevent overlapping duplicate memberships only after the date semantics and requirement to rejoin the same unit are settled. Index user/unit and effective interval for lookup.
- Derive whether membership is effective at a given date from the interval rather than storing a separately mutable `is_active` flag. Define which date is used for access checks before using membership in RLS.
- Do not add `is_primary` yet. Multiple-unit membership and primary-unit semantics are undecided. A later primary designation should be modeled with effective dates and a database-enforced one-primary-per-user-at-a-time invariant, not a profile text field.
- Do not add manager/delegate fields. Model those only after authority, scope, effective period, appointment source, and separation-of-duties rules are approved; they may require a separate authority/delegation relation rather than membership attributes.

The type catalog, stable identities, version rows, and memberships are proposed generic tables, not a complete migration specification. The controlled source/load process, temporal semantics, authorization model, and identity deletion requirements must be confirmed before implementation. New units and types must be addable through governed data operations without DDL. Renaming, moving, retiring, merging, or splitting a unit must preserve old version IDs and all financial references; closure/successor relationships and the operation protocol remain unresolved.

## 8. Hierarchy implications

An adjacency-list parent link between version records is the smallest generic representation and supports roots and arbitrary depth without fixed University entity levels. It does not, by itself, define a valid tree or authorization inheritance. Before using ancestors/descendants for access, resolve and enforce:

- whether cycles are prohibited (they should be for a hierarchy), how concurrent updates are protected, and whether multiple parentage is allowed;
- which parent/child type pairs are valid, if any, and whether different organizational branches have different depth;
- whether a unit can be moved, merged, split, or retired and how new identities/versions/successor links preserve historic requisition/budget attribution. Rename or move creates a new unit version; retirement closes a version/identity without deletion; merger/split creates appropriate new identities and never redirects old references;
- whether roll-up reports traverse current hierarchy or hierarchy as of the financial event date;
- whether RLS scope includes a unit only or its descendants, and whether a user's parent-unit membership covers child units.

Until these are decided, versioned parent links may support descriptive navigation/report preparation only. Authorization should use exact unit membership, not inferred descendant scope. A full temporal hierarchy and correction workflow can be deferred, but the version references and immutable stable identities must exist so future financial records can retain the applicable organizational version.

## 9. Authorization and RLS implications

- Keep three independent concepts separate: RBAC capability, user-to-unit membership, and unit hierarchy. An access decision for a future unit-owned requisition may require (a) the exact action permission and (b) an active membership/access-scope relation. Neither alone is sufficient. Hierarchy never grants descendant access by default.
- Add distinct capabilities for unit catalog and membership administration (candidate names `organizational_units.view/manage` and `organizational_unit_memberships.view/manage`) only after naming and administration responsibilities are approved. Do not assign these to real roles in a migration. If read access is needed for authenticated user choices, define the minimum fields and scope rather than exposing directory data globally by default.
- No authenticated user should directly insert/update/delete organizational units or assign memberships absent a governed admin API. Revoke broad table privileges; use restricted server-side operations and policies. Do not trust client-supplied `created_by`, actor, validity, active, or approval fields.
- RLS for future financial tables must validate requested unit ownership through the parent relation and the caller's active membership plus action permission. RLS must not rely on a UI filter. Tests must include cross-unit and cross-tenant-style identifier guessing, membership end dates, unit deactivation, and unauthorized membership assignment.
- Avoid a recursive RLS policy that can recurse through the same protected membership table. A carefully audited helper (fixed `search_path`, minimal definer rights, explicit `auth.uid()`, no caller-controlled user ID) or a narrowly scoped server/RPC check may be needed. Validate with the actual authenticated role locally before selecting the approach.
- Users need a safe way to discover/select units for a request, but exposing all membership records or relying only on route checks is insufficient. The eventual requisition route should derive or verify the requester's active membership and reject a unit ID outside it. Where users can choose among several units, UI selection remains advisory and server/RLS must revalidate.
- Historical access has two distinct questions: whether a user may currently read a record after leaving a unit, and whether event attribution should preserve their membership at creation/approval time. Financial rows should retain both the stable owning-unit ID and the applicable immutable unit-version ID (or an approved equivalent snapshot) at creation/commit. Current unit name, code, parent, membership, and type must not be joined in a way that makes old records appear to have had today's structure. Store actors separately; do not use current membership to rewrite ownership history.
- Audit must cover governed changes to unit hierarchy and memberships, but the exact event/payload, audit visibility, and retention policy must be agreed. Do not reuse the accounting trigger that labels all events as `accounting`; do not mirror exchange-rate audit behavior without deciding the required audit contract.

## 10. Future financial references

### Purchase Requisitions

The requisition header should eventually reference `organizational_unit_id NOT NULL` and the applicable `organizational_unit_version_id NOT NULL`, independently from immutable `created_by`/requester identity. The creator must have an effective membership in that stable unit at creation (and any stronger authorization/delegation required by policy). The version reference freezes the historical name/type/parent context used for the transaction. Later changes create new organization versions and must not update old requisition references. The owning unit is used for access/reporting only under approved rules; later workflow actors do not overwrite it. The existing PR foundation is draft-only and should remain blocked from unit-scoped implementation until this model and access rules are approved. Do not create requisitions or change that plan in this investigation.

### Budget ownership

Future budget design may add `organizational_unit_id` and an applicable unit-version reference to a budget allocation/ledger model, or to `budget_lines` if Finance confirms one line maps to exactly one organizational owner. A version reference preserves the organization applicable when that budget was approved. Do not assume the current unique key `(financial_year, account_id)` remains valid once ownership is introduced; multiple unit allocations may require a revised key or a separate allocation table. Preserve `account_id` as accounting classification, not unit ownership. No budget schema or behavior is proposed for implementation here.

### Reporting and other financial records

PO, receipt, invoice, accounting, and payment records may need originating-unit identity and applicable unit-version attribution copied or referenced from the approved PR/award lineage, while legal supplier-facing records remain separate. Later changes to the live organization must never alter these references. The source of ownership when a PO aggregates or splits requisitions is unresolved. Define that relationship before adding foreign keys or financial roll-up semantics.

## 11. Exact proposed files and migration strategy

Only after University source-of-record, unit identity, membership governance, effective-date rules, and initial access semantics are approved, the smallest implementation proposal is:

- `supabase/migrations/<timestamp>_phase_5_organizational_units_foundation.sql` — create `organizational_unit_types`, stable `organizational_units`, append-only `organizational_unit_versions`, and `organizational_unit_memberships`; add generic keys/FKs/indexes, type-catalog governance, RLS, narrow grants/policies, administration capabilities, and any approved audit mechanism. No actual type/unit/user rows and no role assignments. No enum, category CHECK list, type-specific parent columns, or DDL tied to adding a type/unit.
- `src/lib/organizational-units-validation.ts` and `.test.ts` — validate only source-approved unit/membership fields, effective-date bounds, and system-field rejection.
- `app/api/organizational-units/route.ts` and `.test.ts` — minimal authenticated read/admin endpoints if a UI/API is approved; session-bound client and exact capability checks.
- `app/api/organizational-unit-memberships/route.ts` and `.test.ts` — governed membership lookup/assignment operations with no self-assignment path; add only operations permitted by the approved admin process.
- `src/lib/authorization.ts` or a dedicated server-side scope helper plus tests only if RLS-safe membership checks need application integration. Do not overload `user_roles` or `getUserAuthorization()` with membership semantics.
- Optional admin UI/module files only if University administrators need application maintenance and the approved operator/permissions are known. A controlled import/owner process may be preferable; do not choose a source integration without evidence.

Use a new additive migration after existing migrations. Do not rewrite baseline/Phase 5 migrations or mutate current profiles, role assignments, auth metadata, budget lines, or requisition plans. Validate empty-database installation and upgrade over the existing Phase 5 schema; no backfill is justified because no authoritative unit/member/type data is present. A controlled import/API/process, not hard-coded migration seed data, will load records only after University confirms the master source and approval process. Once financial records reference unit/version IDs, rollback must not drop these referenced records; preserve them and use forward corrections. Rollback guidance must never recommend destructive removal in a data-bearing environment.

## 12. Tests and local database validation

Application tests should cover:

- Validation and privilege boundaries for unit and membership writes; reject client IDs, actors, system timestamps, fabricated source fields, manager/delegation flags, unsupported primary-unit assignments, and invalid dates.
- Exact capability checks separately from membership checks. A user with a role permission but no unit membership is not a unit member; a member without the requested action capability cannot perform the action.
- Multiple unit memberships, no membership, ended membership, future-dated membership (if supported), and the approved date-boundary convention.
- Unauthorized self-assignment, cross-user membership assignment, membership revocation, and protected administrator paths.
- Hierarchy parent validation, self-parent rejection, cycles, depth/type rules only if those rules are approved and implemented. Assert that hierarchy alone grants no descendant access unless explicitly approved.
- Data-driven extensibility tests must add a synthetic new organizational type and new unit entirely through data operations, without schema migration, enum/check changes, or TypeScript-union changes. Test additional hierarchy depth and mixed branches with synthetic data.
- Version/history tests must create a synthetic unit, rename it, move it, close it, and represent merger/split successors as new identities; old version IDs and financial references must continue resolving to their original names/type/parent. Verify no update/delete can rewrite a version referenced by a financial record. Test validity boundaries and approved as-of lookup behavior.
- Future requisition authorization tests must verify active membership in the exact owning unit, separately require the action permission, pin the appropriate unit-version ID, preserve owner immutability, and deny cross-unit access absent explicit capability. Future budget tests must separately verify budget ownership and `budget.*` capabilities.

Local-only PostgreSQL/Supabase validation should apply the entire migration chain and the new migration over a database containing existing baseline/Phase 5 objects. Inspect grants, RLS enabled/forced state, function owners/search paths, and whether authenticated clients can bypass governed type/unit/membership assignment. Use synthetic types, units, versions, and users only. Verify no seeded institution data or role assignments; insert a previously unknown type and unit without DDL; verify stable IDs and immutable version snapshots through rename/move/retire/successor cases; test parent and membership FK behavior, temporal boundaries, cycle prevention if implemented, and safe delete restrictions for referenced users/units/types/versions. Exercise RLS as authenticated users with distinct capability and membership fixtures; test direct table/API access and any admin import/RPC. Do not query or change hosted Supabase or production identity data.

## 13. Deliberately deferred functionality

- Population of Soran University organization chart, translation/localization, identity-system synchronization, user onboarding/offboarding, HR personnel and job-position records.
- Primary unit, managers, delegated authority, appointments, acting assignments, approval limits, committee assignments, and role-to-unit mappings.
- Unit-level requisition access, requisition implementation/workflow, budget ownership/integration, budget reservations/consumption, and financial reporting changes.
- Full reorganization/change approval workflow, retroactive corrections, bitemporal “recorded versus effective at” history, merger/split lineage policy, historical reporting snapshots beyond preserving version references, hierarchy-derived permission inheritance, cross-unit funding, and multiple-owner transaction handling. The core model must retain stable identity and immutable version references so these can be added without invalidating existing financial references.
- Unit admin UI/import automation, audit event policy/retention, and application role assignments until governance is approved.
- Procurement thresholds, approvals, RFQ/tender, supplier selection, PO conversion, receiving, invoice/payment, accounting/FX, tax/withholding, and retention policy.

## 14. Stop condition

No authoritative repository model exists to reuse. Before implementation, SU must identify the organization source of record and approve unit identifiers, initial type data/governance, membership provisioning and effective-date semantics, primary-unit need, version validity/time conventions, and access-administration responsibilities. Before using hierarchy for authorization or budget/requisition ownership, SU must also decide membership scope, hierarchy inheritance, historical ownership/as-of reporting, and budget allocation cardinality. The core architectural invariant remains: organizational changes are data, never schema, and historical financial ownership remains attributable to its original organizational context. This document is the only authorized deliverable for this task. Do not modify the Purchase Requisitions plan, application code, migrations, tests, hosted Supabase, production data, deployment, credentials, or `main`; do not commit or push.
