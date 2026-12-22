# Report and money-workflow acceptance

The original 63 titles, translated names, number assignments and historical feasibility metadata were recovered from the owner's pre-existing SU-IFMS handover archive. The application's **Original report catalogue** distinguishes the approved request from the current operational source. An operational preview does not certify the title of a statutory statement. The supplemental Tuition views retain their own existing identifiers and audit history.

## Available paths

- The current register service connects 55 original entries to actual sources, some intentionally narrower than the original requested titles. Three more entries point to the existing authorized Tuition workflow. It does not duplicate or rename the nine existing Tuition views.
- Posted-account balances distinguish recorded opening movement, in-period debits/credits and closing movement; absence of certified historical imports is not proof of completeness. Tuition cash views group receipts and effective reversals/refunds by recorded classifications and currency, not by guessed enrollment history or accrual income.
- Approved budget snapshots use the authorized allocation/counter records. Supplier settlement reports distinguish gross confirmed settlements from confirmed returns. The open supplier invoice report treats a confirmed reissue as reopened and never treats a pending payment as settled. Foreign currency amounts are not added across currencies.
- Payroll reports require an explicitly authorized organizational unit. Benefits and overtime select only codes explicitly classified in the independently approved, applied compensation policy. Asset reports distinguish recorded acquisitions, depreciation, carrying amounts, and disposal facts from independent valuations.
- Other Income requires independently approved, effective-dated `reports.other_income` mappings in Settings. The blank template supplies no account decisions. Missing effective coverage blocks the report; only posted activity on mapped revenue accounts is included.
- Complete, bounded report outputs can be downloaded as CSV or native XLSX, or printed/saved as PDF. Exports require the relevant permission, are audit-recorded and do not silently truncate. XLSX preserves numbers beyond Excel's precision as exact text and never evaluates imported values as formulas.

## Historical supplier invoice fixture

The acceptance scenario reproduces a posted-history blocker: an older approved invoice without a receipt allocation prevents another invoice against that purchase order. An authorized operator submits the original document reference and factual receipt allocations. A different authorized operator approves or rejects the evidence. Approval locks the purchase order, rechecks quantities and gross amounts, records the decision, and releases the block when all historical invoices on the order have evidence. The original invoice approval, payment and journal records are unchanged. Missing or conflicting original evidence is not editable into a historical fact.

## Staff setup for the five dated reports

The [staff financial report setup](staff-financial-report-setup.md) now provides draft entry or import, independent approval, versioned snapshots, audit and complete authorized exports. The table below lists the **University inputs** intentionally left unset, not missing staff configuration functionality.

| Original report | Required before it can be represented as available |
|---|---|
| #2 Balance Sheet / Statement of Financial Position | Certified opening balances, approved statement mapping and fund/closing treatment, and historical completeness. |
| #3 Cash Flow Statement | Approved cash-equivalent definitions, reconciled accounts and an approved cash-flow method and activity classification. |
| #60 Departmental Financial Performance | An approved, effective-dated mapping between university departments, posted accounting dimensions and the relevant source attribution. Department-specific budgets and settled Payroll are available separately. |
| #62 Outstanding Obligations | Approved scope across liabilities, commitments and other obligations, and reconciliation to avoid double-counting. Recorded supplier invoices and budget commitments are available separately. |
| #63 Financial Risk Indicators | Defined and independently approved indicators, thresholds, owners, and response rules. No system-generated severity or threshold is assumed. |

Authorized institutional users must supply official values and sign off evidence. Phone-width checks and disposable database results do not verify physical biometric hardware, historical imports, production performance or the University's acceptance. Keep production deployment separate.
