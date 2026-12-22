# SU-IFMS owner acceptance checklist

Use a disposable rehearsal database or the owner-designated **development/test** environment with synthetic institutional configurations and records. This checklist is not a production release instruction. Keep approvals independent; never share keys or use real salary, student or supplier records in a test environment. The suite verifies capabilities, not the University's policies.

## Before the session

- Verify the candidate GitHub commit, passing application and disposable database jobs, migration ledger, and exact database target. Do not bulk-push, reset or repair the hosted historical ledger.
- Create separate synthetic operator, independent reviewer, payment confirmer, report exporter and limited-access accounts. Configure only test-approved values. Verify blank, draft, invalid and expired settings block dependent operations without creating ledger entries.
- Use a phone-width viewport and test English, Sorani Kurdish and Arabic. Confirm both right-to-left modes, sheets, filters, labels and readable printable documents. Check University branding on receipts, reports, payslips and About/login surfaces.

## Acceptance scenarios

| Area | Scenario to perform | Evidence to retain |
|---|---|---|
| Executive Dashboard, Financial Reports | Select a date range containing posted and unposted journals. Confirm posted income and expense totals against the relevant register, a blank range result, report pagination and an authorized CSV, Excel workbook and print view. Repeat with a dashboard-only account. | Exact totals and dates, excluded drafts, and a recorded export request; dashboard-only account sees no monetary figures. |
| Chart of Accounts, Journal Entries, Accounting Periods, General Ledger | Follow the Chart of Accounts navigation link, exercise a parent/child account, create a balanced draft, use a different poster, reverse with a linked entry, and close the applicable period. Reconcile statement movement and pending work. | Source and reversal references, no self-approval, effective period and balance tie-out. |
| Student Finance, Tuition, Student Grants | Register a synthetic student, apply approved fee/concession/award policy, issue a receipt after payment and exercise an independent correction. Reconcile approved source events to journal drafts and posted activity. | Receipts and policy versions, corrected outstanding balances, source-to-GL links. |
| Procurement, Expenses, Budget Management | Approve an allocation and requisition, reserve/commit funds, receive part of an order, match an invoice to accepted receipt lines, settle an expense and confirm a partial expense correction with a different actor. | Matching by quantity/value, independent variance approval when permitted, budget effects and posted journals. An order with previously approved invoices but no line evidence remains blocked pending reconciliation from original documents. |
| Fixed Assets | Capitalize an approved asset, transfer custody, post depreciation for a period and dispose using approved mappings. | Custody chain, historical cost, accumulated depreciation and disposal calculation, matched journal drafts/entries. |
| HR, Attendance & Scheduling | Register employees across roles, assign individual and group schedules, run an approved manual attendance period with no device, then verify automatic mode with authorized physical hardware if supplied. Test an unresolved schedule/mapping. | Date-effective assignment precedence; manual path independent of hardware; unknown evidence goes to review and cannot become an automatic deduction. |
| Payroll | Use approved compensation, process the approved Attendance handoff (including no-impact coverage), approve and settle independently, reconcile budget and journals, generate a payslip, and test a corrective run and a cross-unit refusal. | Exact decimals, immutable snapshots, once-only consumption/payment, audit trail and scoped export. |
| Audit & Compliance, Settings & Users | Confirm recorded events and date/actor filters, verify history cannot be edited by operators, review permitted role changes and exercise independent configuration approval. | Correct actor, immutable event linkage, least-privilege and negative tests. |

Record a case as **passed**, **failed**, or **blocked**, with the commit, environment, date, operator and exact expected/observed result. A screen opening, a synthetic API response, and a schema check are different kinds of evidence. Never mark hardware, historical imported records, or real university policy as verified from synthetic tests.

## Release boundaries

- Operational financial registers show recorded activity, not signed statutory statements. Formal statements that require opening balances, chart mappings, historical imports, or a named reporting policy must not be represented as verified until those sources are approved.
- Historical supplier invoice lines are reconciled by the documentary matching request and independent decision described in the [report acceptance follow-up](report-acceptance-closure.md). Original invoice, payment and journal evidence must be preserved. The verified development project had no unresolved legacy approved invoice lines at the release preflight; the safeguard is still required for future historical data.
- Production provisioning, secure Auth settings (including leaked-password protection where available), access review, actual institutional policy approval, operational load/recovery rehearsal, and a named release authorization require a separate owner and University decision. No production deployment is implied by a merge.
