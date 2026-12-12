# Phase 5A Existing Work Review: Organizational Units and Funding Ownership

## Purpose and evidence limits

This is a read-only review of the checked-in Phase 5B.1 and Phase 5B.2 artifacts, the Stage A inspection report, and migration text related to organizational units and audit-log access. The branch is `dev/phase-5-procurement-expenses`.

Migration source and prior implementation reports are repository evidence. They do not prove the current hosted Supabase schema or privileges. No live database was queried, and no SQL or migrations were executed during this review. The Phase 5B.1 report describes validation against a disposable local Supabase/PostgreSQL environment at the time it was written; its results were not re-run for this task.

No Soran University unit, staff assignment, funding rule, or approval authority is assumed. Synthetic development data remains the only appropriate fixture data until policy and data stewardship are approved.

## 1. Exact Phase 5B.1 and 5B.2 artifacts inspected

- **Implemented migration:** `supabase/migrations/20261208130000_phase_5b1_organizational_identity_foundation.sql`
- **Implementation and local-validation report:** `docs/agent-reports/phase-5b1-organizational-identity-foundation-implementation.md`
- **Phase 5B.2 decision/design plan:** `docs/implementation-plans/phase-5b2-organizational-membership-foundation.md`
- **Phase 5B.1 plan:** `docs/implementation-plans/phase-5b1-organizational-identity-foundation.md`
- **Earlier organizational-units plan:** `docs/implementation-plans/phase-5-organizational-units-foundation.md`
- **Prior Stage A repository inspection:** `docs/agent-reports/phase-5a-organizational-units-plan.md`
- **All checked-in migrations:** baseline, budget lines, Phase 5A suppliers/procurement, currency/exchange-rate foundation, and Phase 5B.1 identity foundation.

The repository contains a Phase 5B.2 **plan**, not an implementation report or membership migration. The B.2 recommendation is **DEFER**.

## 2. Organizational features already implemented in migration SQL

The single Phase 5B.1 migration creates exactly three empty tables:

| Table | Implemented content |
|---|---|
| `organizational_unit_types` | UUID primary key, unique `type_code`, `display_name`, optional description, `created_at`; nonblank checks for code and display name. It is data-driven: no PostgreSQL enum, fixed category check list, or seeded type. Type records are immutable through an update/delete trigger. |
| `organizational_units` | Stable UUID primary key and `created_at`. This table is an identity anchor; names, codes, unit type, and parent are held in snapshots. |
| `organizational_unit_versions` | UUID primary key; FKs to stable unit identity and type; nullable `unit_code`; required `unit_name`; nullable generic `parent_version_id`; `recorded_at`; nullable `recorded_by` FK to `auth.users`. `recorded_at` is recording provenance only. It is not an effective date, current marker, or as-of selector. |

The version parent relation is generic and supports variable hierarchy depth. No faculty/department/directorate-specific columns exist. Version identity is the immutable UUID; there is no `version_number`.

### Integrity, indexes, triggers, functions, and access controls

- **Constraints:** primary keys on all tables; unique type code; nonblank type code/name and snapshot name/code checks; restrictive FKs from snapshots to unit identity, type, parent snapshot, and optional recording user. FKs use `ON DELETE RESTRICT` so referenced history cannot be removed through ordinary deletion.
- **Indexes:** `(organizational_unit_id, recorded_at DESC)`, `organizational_unit_type_id`, and `parent_version_id` on snapshots. The migration does not add speculative unit-name/code uniqueness or indexes for nonexistent membership/funding rows.
- **Triggers/functions:** `prevent_organizational_unit_type_mutation()` rejects type update/delete; `prevent_organizational_unit_version_mutation()` rejects snapshot update/delete; `validate_organizational_unit_version_parent()` recursively rejects ancestry that would make a stable unit its own ancestor. Function execution privileges are revoked from `PUBLIC`, `anon`, `authenticated`, and `service_role`; functions are used by table triggers.
- **RLS/grants:** RLS is enabled and FORCEd on each of the three tables. All table privileges are revoked from `PUBLIC`, `anon`, `authenticated`, and `service_role`. No policies or replacement grants are created. There is no authenticated read/write path, API, UI, permission definition, or role assignment.
- **Data:** the migration inserts no types, units, or versions. The implementation report says the tables were empty after migration and after its synthetic validation transaction was rolled back. Current hosted row counts were not checked.

The implementation report records a successful local complete-chain validation, including synthetic unknown type values, stable identities, multiple immutable snapshots, deeper generic hierarchy, FK/delete protection, and rejected cycles. It also records application test/lint/type checks. Those are reported historical results; this task did not rerun them.

## 3. Implemented, planned, and missing

| Area | Status in repository |
|---|---|
| Generic unit type reference | **Implemented** as a table; empty and inaccessible to clients. |
| Stable unit UUID identity | **Implemented**; no institutional unit records. |
| Immutable recorded structure snapshots | **Implemented**; no effective-time or current/as-of semantics. |
| Generic parent/child snapshot hierarchy | **Implemented** with cycle/self-ancestry validation; no real hierarchy loaded. |
| Owner/migration-controlled population | **Constrained by grants/RLS**, but no production import or organizational administration process exists. |
| Membership table or user-to-unit relation | **Missing and intentionally deferred.** No membership migration exists. |
| Membership source, valid-time semantics, multi-membership, primary unit, manager/delegation | **Unresolved/planned for later only.** B.2 says do not encode these yet. |
| Funding ownership/cost centre/allocation | **Missing.** No organizational reference on `budget_lines`, POs, journals, or accounting lines. |
| PR requesting-unit ownership / funding-unit ownership | **Missing.** No PR schema exists. The PR design remains separately gated. |
| Organizational UI/API, permissions, role assignments | **Missing by design** in B.1; no authenticated path is justified yet. |
| Effective dates, current version selection, retroactive correction, retirement, merger/split lineage | **Missing/unresolved.** Snapshot history provides a seam but not a complete temporal organization model. |

The earlier `phase-5-organizational-units-foundation.md` describes a broader candidate migration that includes memberships and administration capabilities. The reduced B.1 plan and its implemented migration supersede that broader proposal for the current foundation; B.2 explicitly recommends DEFER. Implementing the older plan wholesale would duplicate existing tables and contradict the later B.2 decision.

## 4. Audit-log privileges issue

The checked-in baseline `supabase/migrations/20261206113100_phase_1_3_schema_baseline.sql` declares `audit_logs` with RLS enabled but **NO FORCE**, an authenticated SELECT policy requiring `has_permission('audit','view')`, and an update/delete-prevention trigger. Later checked-in migrations found by repository search do not revoke or narrow the baseline table privileges.

At the end of the baseline, the migration explicitly grants:

- `anon`: `SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN`
- `authenticated`: `SELECT, TRUNCATE, REFERENCES, TRIGGER, MAINTAIN`

The SELECT policy limits row reads for authenticated users. It does not protect `TRUNCATE`: PostgreSQL row-level security does not filter or block table truncation. The immutable row trigger is defined for `UPDATE OR DELETE`, not `TRUNCATE`. Consequently, **the migration text grants anonymous and authenticated database roles a table-wide destructive privilege that is not constrained by that policy or trigger**. The extra `REFERENCES`, `TRIGGER`, and `MAINTAIN` privileges are also broader than ordinary audit-reader access. This is a repository-source security finding, not confirmation that the live hosted grants currently match it.

The baseline’s audit trigger function `record_accounting_audit()` is `SECURITY DEFINER`, writes to `audit_logs`, and labels events as `accounting`. Its function execution is revoked from client roles; it is invoked by database triggers. This is not a reusable organizational audit policy. Any ACL correction must preserve the intended trigger-based audit writes while preventing client truncate/write access and preserving only a deliberately approved read path.

## 5. Conflicts with Stage A requirements

The existing B.1 foundation is aligned with the Stage A architectural direction: stable UUID identity, data-driven types, generic hierarchy, immutable recorded snapshots, no speculative unit data, and no fixed structure in the core financial schema. It does not conflict with the requirement that requesting and funding units remain distinct; neither is represented yet.

Important limits are not conflicts but prevent operational use:

- `recorded_at` cannot choose the historically applicable structure for a PR, budget, PO, or journal entry.
- The tables are intentionally unreadable/unwritable to application roles, so they cannot currently populate dropdowns or support organizational administration.
- No membership exists, so a user cannot be shown as belonging to a unit or authorized by membership.
- No funding ownership exists. `budget_lines` remains keyed by financial year and COA account with unique `(financial_year, account_id)`; adding a unit directly may be incompatible with multi-unit allocation. This cardinality is unresolved.
- There is no operational audit/change-maintenance flow, and the baseline `audit_logs` ACL issue should be addressed before relying on it for new sensitive workflows.

No mismatch requires replacing or duplicating the three B.1 tables. The main risk is proceeding beyond their intentionally empty seam without temporal, data-governance, membership, funding, and authorization semantics.

## 6. Smallest safe next step

**Do not add more organizational schema now.** The identity/type/version tables already exist, while membership and funding ownership cannot be represented safely without deciding their meaning. No Soran University data or assignments should be loaded. Adding synthetic data to a test transaction is appropriate for validation, but it does not justify production API access or a user-facing management workflow.

The smallest clear security repair indicated by the repository is a **separate additive migration that narrows `audit_logs` client privileges**, without editing the historical baseline: revoke the current `anon` and `authenticated` table privileges and grant only the explicitly intended authenticated `SELECT` privilege, retaining its `audit.view` row policy; grant no client `TRUNCATE`, write, `REFERENCES`, `TRIGGER`, or `MAINTAIN` privilege. Preserve database-trigger audit writes and review service-role treatment separately rather than changing it by assumption. Validate the privilege matrix and trigger behavior in disposable local PostgreSQL using synthetic audit rows before considering any deployment. This is a focused security correction, not implementation of organizational policy.

For Stage A organizational work after that prerequisite, the only policy-neutral follow-on worth considering is a focused **local regression test/validation artifact** for the existing B.1 guarantees. It should create synthetic type/unit/version rows inside a rollback-only transaction and verify RLS/grants, immutability, generic hierarchy, and historical references. Do not add a duplicate identity migration. Defer membership, financial ownership, and PR ownership until their rules are specified; keep requesting unit and funding unit as separate future references. Any later financial record must preserve the unit identity and applicable immutable version according to a still-to-be-approved temporal rule.

## 7. Inspection record and stop condition

Inspected the exact B.1 migration, B.1 implementation/validation report, B.2 defer plan, B.1 and earlier organizational plans, prior Stage A inspection, all migration filenames and relevant grant/table/function references. The repository was not connected to or queried against hosted Supabase. No SQL was executed; no tests or migrations were run.

This review is the only new file authorized by the task. Do not modify application files or historical migrations, create University data, change permissions/roles, deploy, commit, push, or merge as part of this review.
