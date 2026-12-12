# 1. Executive Recommendation

**Recommendation: defer both organizational membership and user-facing, unit-owned Purchase Requisitions for now.** Do not add a membership table or an authenticated PR creation path yet.

A membership record without approved source and effective-time rules could be mistaken for current authorization. A PR that lets a user name an owning unit without a verified assignment or on-behalf rule would create the same security problem in a different place. A creator-private draft avoids unit access questions, but it does not establish the unit-owned PR model the project is working toward and could require a risky ownership retrofit.

For the next implementation task, I recommend a **repeatable local-only regression check for the existing empty Phase 5B.1 organizational foundation**. That makes independent technical progress without adding operational semantics, membership, or financial behavior. It is not a prerequisite that unblocks PRs by itself.

**Review boundaries:** the branch is `dev/phase-5-procurement-expenses`, at `90fdc96ea0720341a9242e4c0acf0561f337afdc`. The working tree was clean. I inspected repository sources only; I did not run tests or SQL, access a database, or change files.

# 2. Verified Existing Architecture

### Organizational identity

The migration `supabase/migrations/20261208130000_phase_5b1_organizational_identity_foundation.sql` creates:

- `organizational_unit_types`, a data-driven type reference table.
- `organizational_units`, with stable UUID identity.
- `organizational_unit_versions`, with immutable structural snapshots, a generic parent-version relationship, `recorded_at`, and optional `recorded_by`.

The migration creates no unit types or units. It has no membership, effective dates, current/as-of selector, financial owner, or finance-transaction reference. Snapshot and type records are protected from updates and deletion, and parent chains are checked to prevent cycles. All three tables have forced RLS, no policies, and no client grants. They are intentionally inaccessible to application clients.

The plan and report agree with the migration: [Phase 5B.1 plan](docs/implementation-plans/phase-5b1-organizational-identity-foundation.md) and [implementation report](docs/agent-reports/phase-5b1-organizational-identity-foundation-implementation.md). The report records a successful disposable local migration-chain validation; I did not repeat it here.

### Existing procurement records

`supabase/migrations/20261207120000_phase_5a_suppliers_procurement.sql` creates `suppliers` and `purchase_orders`. A PO has a supplier, PO number, order date, status, description, creator, and timestamps. It has no line items, totals, requesting unit, funding unit, or PR link. The migration explicitly excludes totals, updates/deletes, supplier invoices, and audit triggers.

The routes `app/api/procurement/suppliers/route.ts` and `app/api/procurement/purchase-orders/route.ts`, plus `components/procurement-panel.tsx`, support the supplier and draft-PO register. They do not implement PRs. Searches of application routes and migrations found no requisition, request, membership, or employee-to-unit implementation.

The PO and supplier tables use forced RLS and `procurement.view` / `procurement.create`. These permissions do not establish PR eligibility or unit-level visibility.

### Currency, accounting, and budget

`supabase/migrations/20261208120000_phase_5_currency_exchange_foundation.sql` establishes IQD as base/reporting currency and IQD/USD as initial transaction currencies. It provides an append-only exchange-rate source registry, but no operational rate-selection policy. It adds an IQD default to POs; it does not make draft USD POs require an FX snapshot.

The schema baseline `supabase/migrations/20261206113100_phase_1_3_schema_baseline.sql` contains:

- `chart_of_accounts`, an accounting classification hierarchy.
- `accounting_periods`, `journal_entries`, and `journal_entry_lines`.
- A `create_journal_entry(...)` function and accounting-period controls.
- `profiles`, `roles`, `user_roles`, `permissions`, and `role_permissions`.

The existing accounting journal capability is not a procurement commitment or payment workflow.

`supabase/migrations/20261206113200_create_budget_lines.sql` defines `budget_lines` with financial year, chart-of-accounts account, `planned_amount numeric(20,2)`, creator, and timestamps. It has `budget.view` and `budget.edit` controls but no organizational owner, PR allocation, available balance, reservation, commitment, release, or payment model. Its numeric scale does not establish PR estimate precision or rounding policy.

### Membership plan

[The Phase 5B.2 plan](docs/implementation-plans/phase-5b2-organizational-membership-foundation.md) recommends **DEFER** and is not an implementation. It identifies the unresolved membership source, stewardship, multiplicity, temporal semantics, correction, and access rules. It warns that a non-temporal user/unit row could be misused as proof of current membership.

# 3. Organizational Membership Dependencies

`profiles` contains user identity, display name, language, and timestamps. It has no employee identifier, unit, department, title, or assignment. Profile data is self-updatable; it is not a sound source for organizational membership.

`roles`, `user_roles`, `role_permissions`, and `permissions` represent capabilities. They do not represent employee identity, unit membership, temporary assignment, or authority to act for a unit. Neither membership nor organizational hierarchy should imply a procurement permission or approval authority.

A safe future membership model needs institutional decisions about:

- The authoritative source and custodian for staff-to-unit assignment.
- How an assignment begins, ends, and is corrected, including effective-time meaning.
- Whether simultaneous, acting, temporary, or multiple-unit assignments are valid.
- How a verified employee identity maps to an authenticated SU-IFMS user.
- Who may maintain assignment records and what provenance is required.
- Whether and how membership affects access to current and historical records.

Until those are established, an empty membership table offers little operational value and invites consumers to interpret a recorded assertion as active authorization. The B2 plan’s deferral remains appropriate.

# 4. Funding Ownership Dependencies

Requesting unit and funding unit are different business concepts and must remain independently represented if both apply. The existing schema does not identify either on `budget_lines`, POs, or accounting journal lines.

The `budget_lines` unique key `(financial_year, account_id)` may not support multiple unit allocations, but that alone does not justify changing it. The university’s budget ownership model might use direct ownership, multiple allocations, central funding, or another arrangement. The repository does not resolve that question.

Do not add a budget owner to `budget_lines`, connect PRs directly to budget lines, or treat a PR’s requesting unit as its funding unit until the allocation model is decided.

# 5. Purchase Requisition Dependencies

The PR foundation plan describes a distinct internal request, not a supplier PO: [Purchase Requisitions foundation plan](docs/implementation-plans/phase-5-purchase-requisitions-foundation.md). It identifies a possible eventual progression from draft through review and approval to PO creation, but that target does not authorize implementing those transitions now.

A PR can technically be stored without employee-to-unit membership. It cannot safely be presented as a **unit-owned** request unless the system knows which unit owns it and who is entitled to create or view it. Allowing a creator to select any unit would invent on-behalf authority. Omitting the unit and making the draft creator-owned instead would establish a different model and could require retrofitting ownership, visibility, history, and RLS later.

The plan’s smallest candidate descriptive draft includes a requester, title/justification, currency, and descriptive lines. It intentionally omits prices and budget allocation while their rules remain unresolved. Even those fields need confirmation before implementation: required header fields, when a line is required, quantity precision, UOM handling, draft access/editing, and submission boundary.

# 6. Accounting and Budget Integration Risks

The repository has accounting journal entry creation and accounting-period controls, but no verified procurement commitment or payment lifecycle. The schema and application searches found no implemented budget availability, reservation, commitment, invoice, receiving, or payment workflow.

Do not infer that a draft PR estimate:

- Represents an approved budget amount.
- Reserves or consumes funds.
- Creates a financial commitment.
- Is an accounting journal entry.

Those events must remain separate in the eventual design. In particular, a draft estimate must not mutate `budget_lines`, create a journal entry, or trigger an FX selection.

# 7. Authorization, RLS, and Audit Considerations

The server authorization helper in `src/lib/authorization.ts` resolves exact RBAC capability strings through `user_roles` and role-permission mappings. It has no organizational scope or membership check. Existing procurement APIs use session-bound Supabase clients and explicit permission checks, while database RLS supplies a second control.

Any future PR design should keep these conditions separate:

1. **Identity:** which authenticated user is acting.
2. **Membership/ownership:** which unit, if any, owns the request and whether the actor may act for it.
3. **Capability:** whether the actor has the action permission.
4. **Approval authority:** a distinct policy-defined authority, not implied by membership, title, or role name.

Do not reuse `procurement.view/create` as PR permissions by assumption. Do not give parent units descendant access. Do not grant client access to B1 organizational tables merely to make a PR form work.

The audit privilege hardening migration is present at `supabase/migrations/20261209120000_audit_logs_client_privilege_hardening.sql`, with its validation script at `supabase/tests/audit_logs_privilege_hardening.sql`. It narrows client privileges on `audit_logs`; it does not create procurement audit coverage. `record_accounting_audit()` in the baseline is accounting-specific, and the budget migration explicitly defers budget audit integration. Future PR audit events should not reuse that function as if it defined procurement audit policy.

# 8. Options Compared

| Option | Architectural value | Policy dependency and retrofit risk | Security risk | Duplicate model risk | Progress toward operational Phase 5 |
|---|---|---|---|---|---|
| Implement membership first | Could eventually support unit-scoped access | High until source, effective time, multiplicity, and correction rules are known; non-temporal rows create retrofit risk | High if interpreted as current authorization | Low if it reuses B1 identities, but unsafe if it duplicates profiles/RBAC | Low before rules; B2 plan recommends defer |
| Start unit-owned PRs first | Advances request capture | High without verified unit owner, requester eligibility, draft visibility, and on-behalf rules | High if users can claim units or access is inferred from roles | Medium if PR is conflated with supplier POs | Superficial progress; may create costly ownership retrofit |
| Creator-private PR drafts without unit ownership | Could test descriptive draft and line mechanics | Medium-high; it postpones the defining unit ownership and may lock in a different ownership model | Lower than unit-claiming, but still requires PR capability and access rules | Low if distinct from POs | Limited prototype value; not operationally unit-owned PR |
| Another prerequisite: repeatable local B1 validation | Preserves confidence in the already-approved generic foundation | Low; no institutional rule needed | Low if local/synthetic only | None | Indirect progress; protects the base for later work |
| Defer membership and PR; gather/organize internal evidence | Avoids encoding unknown rules | No schema retrofit | Lowest | None | No immediate workflow capability |

# 9. Recommended Next Implementation Stage

**Implement only a repeatable, disposable-local regression check for the existing Phase 5B.1 organizational identity foundation; defer membership and PR application functionality.**

This is the smallest independent technical task with repository-grounded value. The B1 implementation report records local validation, but the current `supabase/tests/` listing contains the audit-privilege validation script and no corresponding organizational identity regression script. A reproducible check can protect the generic types, stable IDs, immutable snapshots, hierarchy-cycle protection, forced RLS, empty initial state, and lack of client grants without inventing university data or policy.

This does not unblock operational PR creation. PR and membership should resume only when their authorization and ownership semantics are supportable from approved rules or a deliberately policy-neutral design that does not claim those semantics.

# 10. Explicitly Deferred Decisions

Keep unresolved and do not encode:

- Organizational source of truth, identifiers, data loading, and unit-type governance.
- Membership source, staff/user crosswalk, temporal meaning, simultaneous or temporary assignments, correction, and access scope.
- Whether a PR creator must belong to its owning unit and whether on-behalf creation is allowed.
- PR creator eligibility, draft visibility among colleagues and Procurement, edit/delete/correction behavior, and submission meaning.
- Required header and line fields, quantity precision, UOM governance, and whether estimated prices belong in drafts.
- PR numbering and procurement audit/retention requirements.
- Funding ownership, cross-unit funding, allocation model, and multi-allocation behavior.
- Budget availability, reservation/pre-commitment, commitment, release, and payment events.
- Approval thresholds, approver/delegation hierarchy, sourcing thresholds, and procurement applicability.
- FX rate source/selection, commitment-stage snapshot, rounding, tax/withholding, accounting basis, posting, and payment behavior.

The IQD 1,000,000,000 reference in KRG Instruction No. 1/2024 must not be used as a Soran University threshold.

# 11. Proposed Implementation Sequence

1. Add a local-only B1 regression check using synthetic organizational data; verify empty post-migration state and fail-closed privileges before inserting test fixtures.
2. Keep the organizational tables inaccessible to application clients and do not add types, units, or memberships.
3. Prepare a PR implementation gate that requires an explicit decision for unit ownership, creator/on-behalf eligibility, draft visibility, fields/lines, and submission.
4. Once those semantics are established, design the PR header/line model with requesting-unit ownership separate from any future funding allocation.
5. Add PR-specific capabilities and RLS only after scope is clear; no real role assignments until authorized.
6. Implement later workflow stages separately from draft capture. Keep budget reservation, commitment, PO lineage, receiving, invoices, journal posting, and payments out of the draft foundation.

# 12. Files and Migrations That Would Be Affected by the Recommended Stage

For the recommended **local regression-check stage**, the only proposed new file is:

- `supabase/tests/organizational_identity_foundation.sql` — a local validation script following the repository’s existing SQL validation approach.

It should not alter migrations, application routes, permissions, roles, data, or current runtime behavior. The existing Phase 5B.1 migration and report are the reference sources, not files to edit. This is a proposed target only; nothing has been created.

If PR work is later approved, the existing PR foundation plan lists candidate additions: a new timestamped migration, `src/lib/purchase-requisition-validation.ts` and its tests, a session-bound route and route tests, and an optional panel. Those are **not** part of the recommended next stage.

# 13. Tests and Validation Required Before Approval

For the proposed B1 regression check, use only a disposable local PostgreSQL/Supabase instance and synthetic fixtures. Verify:

- Full migration chain applies and B1 tables are empty immediately after migration.
- Unknown organizational types can be represented as data; no fixed type enum/check list is introduced.
- Stable unit identity can have multiple immutable snapshots, including synthetic rename/re-parent examples, without rewriting earlier snapshots.
- Generic hierarchy supports multiple levels and rejects invalid ancestry cycles.
- Foreign keys and delete protections behave as intended.
- RLS is both enabled and forced; anon/authenticated have no read or write access; no new permission or role assignment exists.
- No effective-date, current, or as-of selection behavior is introduced.
- Existing Phase 5 supplier/PO/currency/accounting/budget objects remain intact.

For any eventual PR implementation, add application and local DB coverage for creator spoofing, unauthorized unit selection, own-draft isolation, parent/line cross-request access, atomic header/line creation, prohibited status transitions, and proof that draft operations do not mutate budgets, journals, rates, POs, or suppliers. Validate permissions at both application and RLS layers. No such tests were run for this read-only review.

**Next Phase 5 task:** add the synthetic-only local regression check for the existing B1 foundation, then keep unit-owned PR and membership implementation deferred until authorization and ownership can be represented without guesswork.
