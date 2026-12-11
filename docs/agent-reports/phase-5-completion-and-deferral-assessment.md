# SU-IFMS Phase 5 Completion and Deferral Assessment

## Overall status

**Phase 5 is not complete.** The current mission completes the immediately supportable PO draft-status security correction and B1 regression coverage, and validates them on a new isolated local Supabase project. The remaining procurement and financial lifecycle capabilities require institutional data, authority, or accounting rules that are not present in the repository. They remain deferred rather than being represented by guessed defaults.

This assessment uses the master plan as the roadmap and checks current source, migrations, tests, and plans. It does not treat public information, membership, a role name, or a configuration table as University policy.

## Capability assessment

| Capability | Classification | Current evidence and safe scope |
|---|---|---|
| Supplier register | **Implemented and validated** | Existing supplier schema, forced RLS, permission-aware API, allowlist validation, Procurement UI, and route/component tests remain intact. No supplier lifecycle beyond the current register is claimed. |
| PO register and draft creation | **Implemented and validated** | Existing PO schema/API/UI support permission-protected listing and draft creation. The route test rejects caller status; the API omits status and uses the database default. |
| PO initial-status database security | **Implemented and validated** | Additive migration revokes table-level and all column-level client INSERT grants, then grants only five authenticated business fields. Both permissive and restrictive INSERT policies require draft; creator and `procurement.create` checks remain. Actual local role-context tests pass. |
| PO currency field compatibility | **Implemented and validated** | The currency foundation's `currency_code` INSERT grant is preserved. A direct authorized USD PO insert passed; draft creation required no FX snapshot. |
| PO supplier/read authorization | **Implemented and validated** | Existing SELECT permission policy is unchanged; authorized view/create and view-only/no-create cases passed in authenticated contexts. The route/API tests pass. |
| PO lifecycle, lines, totals, and PR lineage | **Deferred pending institutional decisions** | No status transition authority, line/totals contract, award/contract workflow, or PR-to-PO cardinality has been established. The hardening protects initial status; it does not implement lifecycle actions. |
| Currency catalog and exchange-rate source registry | **Implemented and validated** | Existing `currencies` and append-only `exchange_rates`, validators, APIs/UI, audit behavior, and tests are preserved. This records rate sources; it does not designate rates as approved or operational. |
| Operational FX selection, snapshots, rounding, and FX posting | **Deferred pending institutional decisions** | Rate authority/source by event, effective-time/staleness, commitment point, rounding, corrections, and FX gain/loss/accounting treatment remain unresolved. No automatic latest-rate selector or historical recalculation is added. |
| Chart of accounts, journal workflow, periods, and GL | **Implemented but requires further validation** | Existing accounting schemas/routes/workflows and tests remain intact and apply in the local migration chain. No procurement-originated posting is implemented or claimed; production accounting controls were not inspected. |
| Existing budget-line input foundation | **Partially implemented** | `budget_lines` stores planned amount by financial year and COA account with existing authorization. It is not an organizational allocation, availability balance, reservation, commitment, expenditure, or payment ledger. |
| Budget owner/funder allocation, availability, and financial events | **Deferred pending institutional decisions** | Official allocation source, ownership/cardinality, fiscal-year rules, availability formula, reservation and commitment triggers, release/reversal, partial fulfillment, and year-end are unresolved. `planned_amount` remains unchanged. |
| Audit-log privilege hardening | **Implemented and validated** | Existing client privilege migration and trigger behavior were preserved; the existing local SQL regression passed with all fixtures rolled back. No new procurement event taxonomy or retention rule is assumed. |
| B1 organizational identity/type/version foundation | **Implemented and validated** | The three existing tables remain empty, forced-RLS, and inaccessible to application roles. The strengthened regression verifies privilege, RLS, empty-state, FK, immutability, hierarchy, and exact trigger behavior. |
| B2 employee/user/unit membership | **Deferred pending institutional decisions** | No authoritative source/crosswalk, assignment administrator, effective-time meaning, multiplicity/acting rules, correction history, or access scope exists. B2 explicitly recommends no membership table or authorization use until these are settled. |
| Purchase requisition draft and lines | **Deferred pending institutional decisions** | The PR plan describes candidate technical designs, but the master plan and B2 gates require supported owning-unit, requester eligibility/on-behalf, ownership/access/editing, unit-version, and required line semantics. The current organization catalog is empty and client-inaccessible. The mission specifically prohibits a creator-private substitute or arbitrary unit selection. No PR tables/API/UI were added. |
| PR submission, return, rejection, review, approval, and resubmission | **Deferred pending institutional decisions** | No agreed meaning of submission, reviewer identity/scope, return/correction semantics, approval authority, delegation, or audit contract exists. Submission is not treated as approval. |
| Sourcing, evaluation, award, contracts, procurement thresholds | **Deferred pending institutional decisions** | Sourcing methods, applicability, quotation/tender rules, thresholds, award authority, delegation, and evidence requirements are not defined for SU-IFMS. No KRG reference is treated as a Soran threshold. |
| Receiving and acceptance | **Deferred pending institutional decisions** | Receiving responsibility, evidence, partial quantities, rejected/returned handling, and acceptance criteria are not established. A PO does not represent receipt. |
| Supplier invoices and liability recognition | **Deferred pending institutional decisions** | Invoice duplicate keys, line matching, partial matching, tax treatment, recognition evidence, accounting basis, and corrections remain unresolved. A PO or draft invoice does not create a liability. |
| Payment authorization, execution, confirmation, settlement | **Deferred pending institutional decisions** | Authority, segregation, banking controls, execution evidence, settlement, and accounting posting are unspecified. A payment record cannot imply executed payment. |
| Procurement lifecycle audit/reporting | **Not implemented** | There are no lifecycle records or approved event/retention rules for truthful end-to-end procurement reports. Existing audit infrastructure is preserved; no misleading totals or placeholder financial reports were created. |
| Existing application APIs and UI | **Implemented and validated** | Supplier/PO and currency-rate surfaces retain server permission checks, session-bound Supabase access, validation, loading/empty/error states, and existing tests. No new UI/API was warranted for gated capabilities. |

No capability is classified as blocked by a technical dependency for database implementation: a new isolated local project was available, the full migration chain applied, and the security regressions passed. The default production build is independently blocked by an environment/Turbopack port-binding failure, with a successful webpack build as documented in the implementation report.

## Safe work that can proceed independently

- Continue reviewing additive migrations, effective grants, policies, and RLS with local-only tests.
- Maintain the existing supplier/PO register and append-only rate source registry under their current permissions.
- Extend regression coverage for current, explicitly defined database invariants without adding University records or role assignments.
- Preserve existing accounting and budget foundations and their current definitions while later capabilities remain gated.
- Document source, actor, and lifecycle requirements internally without contacting or requesting information from University personnel.

## Evidence or authority needed before deferred work

- For organizational membership and unit-owned requests: an approved organization/member source, mapping, stewardship, effective-time/correction behavior, multiplicity, and access rules.
- For requisitions and review: owner and on-behalf rule, creator/requester eligibility, own/unit/reviewer visibility, draft editing, required fields/line precision, submission and correction semantics, and audit expectations.
- For budgets: allocation ownership and cardinality, financial-year semantics, availability calculation, reservation/commitment events, releases/reversals, partial fulfillment, and year-end treatment.
- For procurement: applicable sourcing methods, authority/delegation, thresholds, award evidence, PO transitions and lines, and PR/PO split/aggregate lineage.
- For receipt, invoice, liability, and payment: acceptance/matching evidence, duplicate protection, recognition/posting criteria, payment authority, execution and settlement evidence, and correction/reversal rules.
- For FX/accounting: approved source and selection point per financial event, provenance, precision/rounding, transaction/functional currency basis, posting map, FX differences, and correction policy.

These items should not be replaced by arbitrary “configurable” values. Configuration is only safe once a source and authority for the configured values are known.

## Completion distinctions

- **Software development completion:** current PO hardening and B1 regression work is complete and validated; the full Phase 5 software scope is **not complete** because the tabled capabilities remain absent or gated.
- **Institutional policy approval:** no policy approval is claimed or inferred.
- **Hosted environment validation:** not performed; no hosted project was accessed.
- **Production readiness:** not established. It would require approved institutional rules, environment-specific migration/permission review, authorized role assignments, operational controls, and deployment approval.

## Final regression closure evidence update — 2026-12-10

The subsequent closure run strengthened only the existing audit-log SQL regression test. It verified effective column privileges for all audit columns, the immutable trigger's binding and actual rejection behavior, the exchange-rate audit insertion path, and every column of the pre-hardening sentinel. The PO, B1, and audit SQL tests all passed against a newly created local Supabase project with a separate project ID and port range; each test transaction rolled back its fixtures. The migration history contained all seven migrations. Synthetic fixture counts were zero after the tests, while the intentionally pre-seeded audit sentinel remained unchanged.

The focused procurement/accounting Vitest run passed 150 tests; the full suite passed 302 tests. Lint, Next route type generation, TypeScript validation, and `git diff --check` passed. The standard `npm run build` failed because Turbopack could not bind a worker port in the environment. The webpack build completed successfully, with non-fatal prerender-time `cookies()` warnings on three dynamic API routes. This demonstrates the source can compile through webpack; it does not erase the default build failure or establish production readiness.

No production grants or audit migration were changed. The local-only evidence does not establish hosted privileges or deployment behavior. The categories classified as deferred in the table above remain deferred: no institutional membership, approval, procurement, budget-event, receipt, invoice/liability, payment, or operational FX/accounting policies were inferred or implemented. Phase 5 is **not complete**; software validation, institutional approval, hosted validation, and production readiness remain distinct gates.
