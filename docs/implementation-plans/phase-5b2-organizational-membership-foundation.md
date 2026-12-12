# Phase 5B.2 – Organizational Membership Foundation

## Purpose and scope

Planning-only decision on whether SU-IFMS should implement an empty organizational membership relation before Soran University approves membership governance and time semantics. This plan does not add a table or authorize membership data. It treats the Phase 5B.1 organizational identity/type/snapshot tables as the current foundation.

## 1. Verified repository facts

- The repository is at checkpoint `ced9206` on `dev/phase-5-procurement-expenses`.
- Phase 5B.1 creates `organizational_unit_types`, stable UUID `organizational_units`, and immutable recorded `organizational_unit_versions`. They contain no Soran University data, no memberships, no effective dates/current selector, no application access, and no permissions or role assignments.
- `organizational_unit_versions.recorded_at` is recording provenance only. It does not say when a structure became institutionally effective and cannot identify which structure applied on a business date.
- There is no `organizational_unit_memberships` relation, membership source, identity feed, or real organizational/user assignments in repository migrations, application code, configuration, tests, or reports.
- `profiles` contains `user_id`, display name, language preference, and timestamps. The auth trigger reads only `full_name` and `preferred_language` from user metadata. Users can update their own profile, so neither profile fields nor auth metadata provide an authoritative membership source.
- `roles`, `user_roles`, `role_permissions`, and `permissions` implement RBAC capabilities through `has_permission()` and the server authorization helper. They do not represent organizational membership. Existing UI/module permissions do not establish an organizational scope.
- Current financial schema does not use organizational membership. `budget_lines` has year/account/amount but no unit owner; supplier/PO register permissions do not provide requester membership semantics.
- The Phase 5 decision register leaves authoritative membership source, assignment authority, multiple memberships, primary unit, valid-from/to and future-date rules, historical access, manager/delegation, and unit-scoped authorization unresolved.
- The PR foundation plan requires a trustworthy owning unit and distinguishes creator from unit owner. It explicitly says not to substitute RBAC roles or user-entered profile data for membership. PR implementation is not included in this plan.

## 2. Institutional decisions still unresolved

The following are University rules, not technical defaults, and this plan does not invent them:

- Which approved source or University office attests that a person belongs to a unit; how the source is controlled and reconciled.
- Who may assign, change, end, or correct a membership, and what approval/provenance is required.
- Whether a user can have multiple simultaneous memberships, and whether there are distinct membership kinds.
- Whether there is a primary unit and what it means; whether managers, positions, or delegates are represented separately.
- When membership begins/ends; whether dates are effective dates, employment dates, assignment dates, or some other concept; whether start/end are inclusive; whether timestamps/time zones matter; whether future or retroactive records are allowed.
- How an ended membership affects access to old records and how current membership is distinguished from historic membership.
- Whether membership to an exact unit alone grants any read scope, whether a capability is also required, and whether hierarchy affects access. The approved architecture says capability, membership, and hierarchy are separate; hierarchy does not imply descendant access.
- Which organizational version is associated with membership at a relevant business event. `recorded_at` on a unit-version row is not an effective-date answer.

## 3. Options considered

### Option A — Empty, non-temporal `organizational_unit_memberships`

A minimal relation could contain a UUID, `user_id`, stable `organizational_unit_id`, `recorded_at`, and `recorded_by`, with no rows, no client access, and no permissions.

It is possible to create this schema without choosing real users or units. Multiple rows per user could remain structurally possible by omitting a uniqueness rule on `user_id`. Primary unit, position, manager, and delegation fields could also be omitted.

However, the relation would only mean “SU-IFMS recorded this user/unit pair at this time.” It would not mean the person is currently a member, was a member on a transaction date, or remains a member. Without authoritative source provenance and an end/revocation model, the row is ambiguous. Consumers are likely to treat an `EXISTS` result as current membership and grant access indefinitely. Making the row mutable/deletable would lose history; making it immutable would prevent correction or membership termination. Adding a version FK records only which structural snapshot was selected during entry and does not establish membership effectiveness.

**Assessment:** Structurally feasible, but no genuine safe operational value now; it creates a dangerous semantic affordance.

### Option B — Non-temporal assertion plus unit version reference

Store both `organizational_unit_id` and `organizational_unit_version_id` so the assertion can retain the recorded unit label/type/parent snapshot.

This can preserve a structure snapshot but still cannot answer whether the asserted membership is active now or was active at the time of a requisition. If the version ID is chosen by “latest recorded,” it also silently introduces an unapproved selector. Membership can be structurally attached to one stable identity and a contextual version, but that contextual reference is not an effective period.

**Assessment:** Adds historical structure context but does not solve the authorization ambiguity; likely to be misread as an active membership relation.

### Option C — Effective-dated membership

Use a relationship with approved validity intervals, status/current semantics, source evidence, and an agreed way to select active/as-of membership.

This is the most likely eventual model for authorization and historical audit. It requires decisions on the authority/source, effective-time meaning, interval boundaries, future/retroactive changes, correction/revocation, and how to evaluate membership during access checks. Defining even generic validity behavior now would invent policy.

**Assessment:** Appropriate only after institutional membership-time semantics and stewardship are approved.

## 4. Recommendation: DEFER Phase 5B.2 implementation

Do not implement an organizational membership table in this phase. Continue to rely on Phase 5B.1's empty, owner-controlled organizational identity foundation without any membership data or access semantics.

The recommendation is not based on an inability to create a foreign key. It is based on the meaning downstream code would naturally assign to a membership row. A non-temporal row cannot safely answer “is this user a member for this action now?” or “was this user a member when this financial record was created?” If a future RLS policy checks only whether a row exists, the row can grant unbounded and possibly stale access. If the row is freely updated/deleted, history and correction evidence are lost. `recorded_at` only records when the system captured the assertion and cannot repair that ambiguity.

An empty relation provides little value while also inviting premature use as an authorization source. Waiting for University rules allows the eventual model to include the right source provenance, effective-time semantics, revocation/history, and access query contract in one coherent design. No existing schema constraint requires a membership relation to exist before PR schema design; however, unit-scoped PR authorization and production PR ownership must remain blocked until membership semantics are approved and implemented.

## 5. Identity and unit-version relationship

When a later membership model is approved:

- Membership should identify the stable person (`auth.users.id`) and stable organizational identity (`organizational_units.id`). The unit UUID remains independent of mutable unit names, type, and hierarchy.
- A membership should not reference only `organizational_unit_version_id`: a structural snapshot is not the identity of the member-to-unit relationship, and snapshot `recorded_at` is not membership effective time.
- Whether to also retain a `organizational_unit_version_id` as the structure observed/approved when a membership assignment was recorded is a separate provenance decision. If captured, label and semantics must explicitly say it is the recorded structural context, not an active/as-of selector. A later membership may need both stable unit identity and that contextual version.
- Do not infer a version by selecting the highest/latest snapshot. Phase 5B.1 intentionally has no current/as-of selector.
- When a financial record is eventually created, its owning unit and unit-version references must be recorded according to the financial event's approved rules. A membership record alone should not be copied into financial ownership or treated as proof of authority.

## 6. Temporal and history safety

No safe validity interval can be defined from current repository evidence. Do not add `valid_from`, `valid_to`, `is_active`, `is_current`, time zone/cutoff, inclusive/exclusive boundary behavior, future-date behavior, or a current-membership function now.

If temporal fields are omitted, they can technically be added later without changing Phase 5B.1's three tables, but the current membership assertion would need an explicit migration/cutover and interpretation rule. Existing assertion rows could not be retroactively assigned effective meaning without an authoritative source and adjudication. Since this plan recommends no rows and no membership table, postponing avoids corrupting historical meaning and avoids a future consumer mistaking recorded time for effective time.

An eventual foundation should distinguish at minimum:

- **recorded time/provenance:** when SU-IFMS received/recorded an assertion and who/system recorded it;
- **institutional effective time:** when the University says the membership applies;
- **authorization evaluation time:** the rule used to determine whether the membership is valid for a request or historical event.

Those concepts may be represented differently once policy is known, but they must not be conflated.

## 7. Security posture

Because implementation is deferred, add no table, permission, RLS policy, grant, API, or UI in Phase 5B.2. Phase 5B.1 remains fail-closed: organization tables have forced RLS, no authenticated policies, and no authenticated grants.

When a membership model is later approved, minimum expectations are:

- No user self-assignment or self-edit of membership; no inference from `profiles`, roles, `user_roles`, auth metadata, email addresses, or job titles.
- No client read path by default. Determine if an administrator/system integration requires a tightly scoped access path and who may use it.
- Membership alone must not grant an action. Authorization must separately verify the requested capability and the policy-defined active membership/scope; hierarchy grants no descendant access unless separately approved.
- Any RLS helper must use the authenticated UID, avoid caller-controlled identities, and be tested against forced RLS and recursive-policy behavior.
- No real role/user assignment is part of the membership foundation. No permission should be added merely because a membership table exists.

## 8. Exact proposed implementation files

**None for this phase.** The recommendation is DEFER; do not add a migration, application code, tests, permission definitions, role mappings, seed data, or reports as implementation artifacts for Phase 5B.2.

After institutional decisions are approved, a future plan may propose a timestamped additive migration for the membership relation and its security model, plus only those validators/APIs/tests required by the approved maintenance/access process. It must not modify Phase 5B.1 historical migrations.

## 9. Tests and local database validation

No implementation tests or database validation are applicable because no schema or code change is recommended. If a later approved membership foundation is implemented, local-only validation should cover:

- Empty migration/backward compatibility and no real user/unit rows.
- Source/actor provenance, stable user and unit identity, multiple memberships if allowed, and approved effective-time boundary/correction cases.
- No client read/write path without specific authorization; no self-assignment; exact separation between capability and membership; no hierarchy inheritance by default.
- Membership ending/revocation, future-dated rows if permitted, historical access, and any structural-version provenance without using `recorded_at` as effective/current time.
- No role assignments, profiles changes, auth metadata interpretation, or production data.

## 10. Criteria before membership may drive authorization

All of the following must be decided by Soran University before membership is used in RLS, API access, or permission gating:

1. Authoritative membership source/custodian and controlled assignment/correction process.
2. Whether users may hold multiple simultaneous memberships and whether there are membership kinds.
3. Meaning of effective start/end, interval boundary/time-zone rules, future/retroactive membership behavior, and when access begins/ends.
4. How membership is revoked/corrected and how historical membership evidence is retained.
5. Whether a stable unit ID alone identifies the membership target and whether/when a structural version snapshot is captured.
6. Which record scopes membership covers (exact unit, own records, historical records) and how that scope combines with an independent action capability.
7. Explicit prohibition or approval for any hierarchy-derived access; default remains no inherited descendant access.
8. Who can maintain membership and the required audit/retention controls. No self-assignment by default.

Until then, membership must not be treated as current, active, or authorization-bearing. The 5B.1 tables remain inaccessible to application clients.

## 11. Criteria before Purchase Requisitions may proceed

PR implementation that claims unit ownership or unit-scoped access must wait until:

- Organizational unit and version data has been loaded from an approved source under a controlled process; public chart content is not sufficient.
- Membership source, effective semantics, administration, multiplicity, and access policy above are approved and implemented.
- The PR owning-unit rule is defined; requester membership is checked at the approved event; on-behalf creation/delegation is separately authorized or prohibited.
- Draft visibility is defined for creator, unit colleagues, and Procurement; a capability is required independently from membership.
- Historical access after membership/unit changes and the applicable unit-version reference for PR history are defined.
- PR-specific creation, fields/lines, draft editing, submission, audit, and later workflow rules are resolved as set out in the separate PR plan.

These prerequisites do not require PR code to use RBAC roles, profiles, email, or hierarchy as substitutes for membership.

## 12. Deliberately deferred functionality

- Any membership table or membership assertions, source integration, data import, or real user/unit assignments.
- Membership current/effective/as-of semantics, validity intervals, future dates, termination, correction, or history policy.
- Primary unit, manager, position/job title, delegation, approval authority, HR/employment lifecycle, and onboarding/offboarding.
- Membership permissions, RLS policies, APIs, UI, authenticated reads/writes, and role assignments.
- Hierarchy-derived access, membership-derived financial authorization, and cross-unit access.
- Purchase Requisitions, budget ownership, financial organizational ownership, and any PO/supplier/accounting/payment changes.

## 13. Stop condition

Recommendation: **DEFER**. Do not implement a non-temporal membership table that could be mistaken for a current authorization assertion. Revisit Phase 5B.2 only after Soran University approves the authoritative membership source, administrator, effective-time semantics, multiplicity, revocation/history, and access scope. Until then, do not expose membership data or proceed with unit-scoped PR authorization. This plan is the only deliverable for this planning task; no repository implementation or external system change is authorized.
