# Attendance → Payroll handoff contract (v1.0)

## Boundary
This is an export contract only. It does not implement Payroll, connect to a Payroll service, read salary records, update salary/payroll data, post accounting journals, or apply deductions. Attendance remains the source of the approved attendance event and proposed financial impact. A later Payroll implementation and any live connector require separate authorization.

## Export eligibility
A batch can contain only Attendance financial-impact records that:
- Have `impact_status = calculated`.
- Have a non-null, non-negative proposed amount and a configured currency.
- Have an independent `approved` row in `attendance_financial_impact_decisions`.
- Have not previously appeared in any Payroll handoff item.

Unconfigured, ambiguous, awaiting-Payroll-base, review-required, rejected, or pending impacts cannot be exported.

## Contract
- Schema identifier: `su-ifms.attendance.payroll-handoff`
- Contract version: `1.0`
- Consumer label: `PAYROLL`
- Batch reference: `SU-IFMS-ATT-YYYYMMDD-<unique token>`
- Each item carries its source impact ID, calculation run ID, employee ID/employee number, attendance date, event type, quantity/unit, proposed amount/currency, classification and policy-version IDs, approval reference, and the recorded rule/calculation snapshot.
- A batch-level checksum is included for transport consistency: MD5 over the canonical PostgreSQL JSONB representation of each item, ordered by source impact UUID and joined with a newline separator. Consumers must canonicalize object keys and preserve that item order when verifying it. It is not a cryptographic signature or authentication credential.
- Salary/base amounts are not included in the exported snapshot. A policy's base reference may be retained as an explanatory identifier, but no salary value is exported.

## Idempotency and duplicate prevention
The prepare operation requires a caller-supplied UUID idempotency key. Retrying the same key with the same ordered-independent impact set returns the original batch. Reusing the key for a different set is rejected. A unique constraint on `attendance_payroll_handoff_items.impact_id` prevents one approved impact from entering more than one batch, including concurrent export attempts.

## Acknowledgement
The future consumer can return an `accepted` or `rejected` acknowledgement with an external reference and bounded JSON response. One immutable acknowledgement is allowed per batch. An identical retry returns the original acknowledgement; a conflicting second acknowledgement is rejected. The current application exposes an explicitly permissioned acknowledgement action for controlled testing/operations; it is not a live Payroll connection.

## Permissions and controls
- `attendance.export_financial_impacts`: prepare export batches.
- `attendance.acknowledge_financial_handoff`: record a downstream acknowledgement.
- Both operations also require Attendance view and HR view.
- Handoff tables use forced RLS, no direct client writes, append-only history and audit triggers.
- Only authenticated users with the dedicated permissions can invoke the RPC functions. Anonymous and service-role execution is revoked; a future machine-to-machine connector must be designed and authorized separately.

## API
- `GET /api/attendance/financial-handoffs`: eligible approved impacts, batches, immutable items, acknowledgements and authorized employee labels.
- `POST /api/attendance/financial-handoffs` with `action: prepare`, `impact_ids`, and `idempotency_key`: creates or returns a batch.
- The same endpoint with `action: acknowledge`, `batch_id`, `outcome`, `external_reference`, and optional `response_payload`: records the immutable acknowledgement.

## Operational safeguards
No production migration has been applied. The migration is validated through the repository's isolated database CI workflow. The batch checksum is a checksum only, not a signature. Any live Payroll transport, service identity, credential rotation, retry queue, Payroll-side deduplication, reconciliation, or salary posting remains out of scope until Payroll is separately authorized.
