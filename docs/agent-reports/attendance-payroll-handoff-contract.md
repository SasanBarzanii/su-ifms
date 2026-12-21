# Attendance → Payroll handoff contract (v1.0)

## Boundary
This is an export contract only. It does not implement Payroll, connect to a Payroll service, read salary records, update salary/payroll data, post accounting journals, or apply deductions. Attendance remains the source of approved attendance events and proposed financial impacts. A later Payroll implementation and any live connector require separate authorization.

## Export eligibility
A batch contains one or more complete Attendance pay-period summaries. Each selected period must:
- Be the latest version for that employee and exact date range.
- Have `period_status = calculated`.
- Have an independent approval in `attendance_financial_impact_period_decisions`.
- Contain only fully calculated, non-negative financial impacts with configured currencies and independent impact approvals.
- Not have any impact already included in a previous handoff.

The complete impact set for each selected period is exported. Partial-period exports are rejected. Older period versions, pending/rejected summaries, no-impact periods, unresolved periods and incomplete daily impacts cannot be exported.

## Contract
- Schema identifier: `su-ifms.attendance.payroll-handoff`
- Contract version: `1.0`
- Consumer label: `PAYROLL`
- Batch reference: `SU-IFMS-ATT-YYYYMMDD-<unique token>`
- Each item carries its approved period ID/version/date range and period-approval reference, the period's authoritative rounded total/currency/impact count/calculation breakdown, source impact ID, calculation run ID, employee ID/employee number, attendance date, event type, quantity/unit, proposed amount/currency, classification and policy-version IDs, impact approval decision/reference and immutable calculation snapshot. Payroll must apply the approved period total once; per-impact amounts are supporting audit detail and must not be added again on top of the period total.
- Source references preserve manual Attendance Register record IDs, biometric event IDs, source mode, schedule ID, schedule assignment ID and operating-mode assignment ID.
- The batch stores the exact canonical JSONB payload, including period-level summaries and event items, and an MD5 checksum over that stored payload. The UI copies the stored payload together with its checksum, avoiding a reconstructed or altered export. It is a transport checksum only, not a digital signature or authentication credential.
- Items retain their own currency; a batch never sums or converts amounts across currencies. Salary/base amounts are not included. A policy base reference may be retained as an explanatory identifier, but no salary value is exported.

## Idempotency and duplicate prevention
The prepare operation requires a caller-supplied UUID idempotency key. Retrying the same key with the same sorted period set returns the original batch. Preparation serializes against Attendance period-version creation for each employee, preventing an export from racing a newer period version. Reusing the key for a different set is rejected. A transaction-scoped advisory lock serializes concurrent retries with the same key. A unique constraint on `attendance_payroll_handoff_items.impact_id` prevents one financial impact from entering more than one batch, including concurrent exports with different keys. A batch cannot export only part of a selected period.

## Superseding a previously exported period
A period version is registered to at most one handoff batch. A corrected period may reuse source impact IDs only in a replacement batch that explicitly supersedes the prior period batches; the same source impact cannot be exported as an additional adjustment. The replacement payload carries a period-level summary as well as its event items. If a previously exported period is corrected to `no_impact`, an independently approved no-impact summary can be sent as a zero-item replacement so the consumer clears the earlier period result rather than retaining a stale deduction. A no-impact period that was never previously exported is not sent to Payroll.

If a newer approved version supersedes a period that was already handed off, the new batch is explicitly marked `replacement` and identifies the prior batch (and its accepted/rejected acknowledgement) for that exact employee/date range. If the earlier batch has no acknowledgement, a replacement export is blocked until it is reconciled. The Payroll consumer must interpret a replacement as replacing the earlier period result, never as an additional deduction. The source periods and batches remain immutable and linked for audit.

## Acknowledgement
The future consumer can return an `accepted` or `rejected` acknowledgement with a unique external reference and bounded JSON response. One immutable acknowledgement is allowed per batch, the person who prepared the batch cannot acknowledge it, and an external reference cannot acknowledge multiple batches. An identical retry returns the original acknowledgement; a conflicting second acknowledgement is rejected. The current application exposes an explicitly permissioned acknowledgement action for controlled operations; it is not a live Payroll connection.

## Permissions and controls
- `attendance.export_financial_impacts`: prepare export batches.
- `attendance.acknowledge_financial_handoff`: record a downstream acknowledgement.
- Both operations also require Attendance view and HR view.
- Handoff tables use forced RLS, no direct client writes, append-only history and Attendance audit triggers.
- Only authenticated users with the dedicated permissions can invoke the RPC functions. Anonymous and service-role execution is revoked; a future machine-to-machine connector must be designed and authorized separately.

## API
- `GET /api/attendance/financial-handoffs`: latest approved eligible pay periods, the ten most recent batch headers and item details, acknowledgements and employee labels. `GET /api/attendance/financial-handoffs?batch_id=<uuid>` retrieves one batch's canonical stored payload on demand and requires `attendance.export_financial_impacts`.
- `POST /api/attendance/financial-handoffs` with `action: prepare`, `period_ids`, and `idempotency_key`: creates or returns a batch containing the complete impact sets for those periods.
- The same endpoint with `action: acknowledge`, `batch_id`, `outcome`, `external_reference`, and optional `response_payload`: records the immutable acknowledgement.

## Operational safeguards
No production migration has been applied. The migration is validated through the repository's isolated database CI workflow. Any live Payroll transport, service identity, credential rotation, retry queue, Payroll-side reconciliation, or salary posting remains out of scope until Payroll is separately authorized.
