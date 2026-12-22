# Payroll and remaining financial workflows (development)

Payroll is a separate owner-authorized module. Its data is confidential even to
users who can view HR or general accounting. Continue from the Payroll feature
branch and its reviewed migration history; do not replace the existing HR,
Attendance, budget, journal, procurement or expense implementations.

## Configure before using

1. In Settings & Users, assign the required Payroll capabilities to authorized
   operators. In Payroll, independently approve each operator's organizational
   scope and map the HR structure to the organizational units used for budgets
   and accounting. Capabilities do not by themselves grant access to salary data.
2. Draft or import effective-dated payroll policies, scales and compensation
   assignments, then have another authorized operator approve them. Enter
   approved university types, employment and contract eligibility, calendars,
   currency, component rules, rates, proration and rounding. Nothing in the
   migrations supplies institutional values, salary data, or access assignments.
3. Configure organizational/currency-specific payroll finance mappings and
   eligible budget allocations. A ready payroll run is not a posted journal:
   make an authorized journal draft from its finance event and route it through
   independent Accounting posting. Check settlement and budget reconciliation
   in Payroll.
4. Keep the manual and automatic biometric Attendance modes separately
   configurable. Manual attendance does not require a device. Export approved
   Attendance periods through the existing versioned handoff and link them to
   the relevant payroll period; never recreate unapproved absence as a Payroll
   deduction. Missing evidence must be reviewed rather than guessed.
5. For an already confirmed Expense payment, use its payment-history correction
   workflow. Preserve the original payment; request independent approval,
   document settlement or recovery, and reconcile the affected budget and
   journals. Reissues must reference their confirmed correction.
6. For invoices tied to Procurement orders, enter supplier lines and allocate
   them to accepted receipt lines. Matching requires an approved policy;
   discrepancies require independent approval within that policy. An order
   with older approved invoices that have no recorded line allocations requires
   reconciliation rather than guessed quantities.

## Verification boundaries

The hosted Soran University project is development/test only. Reconcile exact
migration contents, prior ledger names and table/function definitions before
running a compatible change; never reset it, modify the original Codespace,
seed approved policies or replay a previous Tuition migration. Use disposable
databases for test fixtures. Catalog checks show schema and privilege state,
not successful transactions on the hosted database. A synthetic browser check
does not verify hardware, live data or deployment readiness.

Prompt 3 is for comprehensive system verification and preparation for the
owner's acceptance testing. Production data, migration, deployment and
institutional acceptance require separate authorization.
