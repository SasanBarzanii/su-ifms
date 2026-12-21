# Budget Management — enforcement readiness assessment

**Repository baseline:** `main` at `103c23c03e824a456fcb403d8a4926130edd0bd3`  
**Assessment type:** Repository-backed implementation review; not a full acceptance test.  
**Scope:** Budget Management in the existing Budgets & Assets area and its dependencies on Institutional Configuration, organizational ownership, Procurement, Accounting and Audit.

## Executive finding

Budget Management currently provides a factual annual planned-allocation register, not a complete budget-control system. The current workflow creates or edits one planned amount per chart-of-accounts account and financial year. It does not calculate available funds, reserve funds, record commitments, recognize actual expenditure, or enforce approval thresholds.

The `budget.options` policy template contains blank structures for allocation dimensions, approval thresholds and levels, commitments, transfers, revisions, spending limits and currency rules. Those structures are versioned configuration data; they are not yet connected to operational budget controls.

This is an implementation gap, not a request for the University to provide values now. No institutional values are inferred or seeded.

## Verified current implementation

- `budget_lines` stores `financial_year`, `account_id`, `planned_amount numeric(20,2)`, creator and timestamps.
- Its unique key is `(financial_year, account_id)`; it therefore represents one account-level planned amount per year, not multiple unit/fund allocations.
- `BudgetManagementPanel` supports creating an annual allocation and editing its amount.
- The API requires `budget.edit`, validates year/account/decimal input, and stores the amount without an assumed currency.
- Account choices are restricted to active, postable chart-of-accounts records.
- Database triggers validate account eligibility and write audit events for insert/update.
- The register explicitly discloses that currency is not recorded and planned amounts are not actual expenditure, commitments, available balances or payments.
- No approval state, approval route, organizational owner, cost centre, project/fund dimension, budget transfer, commitment ledger, reservation/release event, or actual-spend integration is present in this workflow.

Primary evidence:
- `supabase/migrations/20261206113200_create_budget_lines.sql`
- `supabase/migrations/20261218130000_budget_management_controls.sql`
- `app/api/budget/lines/route.ts`
- `app/api/budget/planned/route.ts`
- `components/budget-management-panel.tsx`
- `components/budget-management-panel.test.tsx`

## Institutional policy configuration status

The `budget.options` template currently contains these unset structures:

- `allocation_dimensions`
- `approval_thresholds`
- `approval_levels`
- `commitment_controls`
- `transfer_rules`
- `revision_rules`
- `spending_limits`
- `currency_rules`

They are not yet a validated budget-policy contract or operational enforcement engine. Saving or approving a JSON policy version must not be described as enforcement until the relevant budget operation resolves and applies that version.

## Blocking architecture and institutional decisions

The decision register explicitly preserves the following as unresolved. These are not values to invent in code.

| Decision | What remains unresolved | What it blocks |
|---|---|---|
| ORG-18 / BUD-01 | Which organizational entity owns a budget allocation; whether budget holder differs from requester | Unit-owned budget model and availability checks |
| BUD-02 | Whether owner belongs on a budget line or a separate allocation relation; cardinality | Organizational allocation schema and migration |
| BUD-03 | First reservation/pre-commitment event | PR/PO availability control and reservation ledger |
| BUD-04 | Event that constitutes a financial commitment | Commitment records and immutable FX snapshot timing |
| BUD-05 | Authorized release/cancellation event and evidence | Safe reservation/commitment release |
| BUD-06 | Event and valuation used to convert partial fulfillment to actual expenditure | Receiving/invoice budget conversion |
| BUD-07 | Year-end lapse/carry-forward/reapproval behavior | Year-end automation |
| BUD-08 | Cross-unit/central funding permissions and authorization | Cross-unit funding and transfers |
| BUD-09 | Whether a transaction can draw on multiple allocations and at what level | Split-funded transaction schema and validation |
| PROC-01 | Monetary approval ceilings, basis, currency/fund/type scope and approval authority | Threshold-based approval routing |

The decision register's current direction is to keep requester, creator, budget holder and approver distinct; not infer ownership from a chart-of-accounts account; preserve historical organizational identity/version; and avoid adding ownership fields or a single `budget_line_id` until cardinality is resolved.

## Safe implementation boundaries

### Safe to improve without inventing institutional policy

- Continue presenting planned amounts as planned amounts only, preserving exact decimal strings.
- Improve filtering, pagination and audit/history visibility without implying availability or approval.
- Keep every budget policy value blank/unset until authorized configuration.
- Add structural validation and clear diagnostics for a future approved budget-policy contract, provided validation does not assign defaults or claim enforcement.
- Add policy-version provenance to future operations once their operational semantics and effective-date rules are defined.
- Keep operational capabilities explicitly unavailable when a required policy or architecture decision is unresolved.

### Must remain blocked until the relevant decision is approved

- Unit/fund/project-owned allocations and organizational availability checks.
- Threshold-based approval routing and named authority/delegation semantics.
- Reservations, pre-commitments, commitments, releases and reversals.
- Budget consumption by procurement, receiving, invoices or payments.
- Cross-unit transfers and multi-allocation funding.
- Actual-expenditure calculations and available-balance figures.
- Year-end lapse/carry-forward automation.
- Currency conversion or commitment valuation based on an assumed FX event.

A future ledger should be append-only and event-based: never rewrite prior budget history when a reservation, commitment, release, reversal or actual is recorded. The exact events and gates remain unresolved and must not be selected by implementation convenience.

## Recommended engineering sequence

1. Preserve the existing planned-allocation register and its explicit factual boundaries.
2. Define a typed, versioned budget-policy contract with strict validation only after the semantics of each configurable field are specified. Keep policy values empty; do not seed sample thresholds or limits as live configuration.
3. Resolve the budget owner and allocation cardinality architecture before changing `budget_lines` or creating an allocation relation.
4. Implement the budget approval workflow only against an approved, configurable authority/threshold model; retain maker/checker separation and immutable approval provenance.
5. Implement the reservation/commitment ledger only after BUD-03/BUD-04 and release behavior BUD-05 are settled.
6. Connect procurement, receiving, invoice and payment events only after their corresponding event and matching decisions are settled.
7. Implement year-end, cross-unit and multi-allocation behavior only after BUD-07/BUD-08/BUD-09 are settled.
8. Add SQL security regressions, API tests and focused UI tests for each slice. Do not begin comprehensive acceptance testing until implementation and improvements are complete.

## Release and deployment boundary

This assessment changes no application behavior, database schema, permissions, role assignments or production data. It does not authorize a production migration or deployment. Any future migration must be additive, reviewed, validated against a disposable database, and deployed only with separate explicit authorization.
