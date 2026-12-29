# Final independent review remediation candidate

Baseline: merged PR #94, 5dfcf9c38de5e3d04d7385b666f38839991ba57e (tree 6661521ed14883244d8d9c0df6442cf962548b80). The existing protected development demonstration remains unchanged until a separately verified successor is ready. No institutional values, production settings or shared demonstration transactions are changed. Forward-only development database migrations require separate verified rollout.

## Confirmed Codex review findings

- FIN-01: journal entry form totals, eligibility, display and request payload use the shared exact decimal/cents contract rather than floating-point accumulation.
- AI-01: explicit Gregorian date normalization is consistent between the request, audit, authorized policy retrieval and answer; unresolved or ambiguous dates request clarification.
- AI-02: explicit purchasing/receipt intent retains the purchasing context and does not select unrelated Tuition data; explicit cross-module questions and existing permissions remain supported.
- COA-01: authorized parent options use bounded search and pagination independently of the account register; exact parent ancestry preflight avoids rejecting a real parent because it is outside the first API page.
- REP-01: payroll unit lookup distinguishes pending, empty, failure and ready, with retry and no execution/export for an unavailable scope.
- LOC-01/02: journal balance and detail feedback and HR leave-balance errors are localized in English, Sorani and Arabic.
- Attendance lint and timestamp display: hook cleanup and explicit time-zone formatting with ISO fallback preserve reliable display.

## Additional source review corrections

During the renewed defensive static review, the candidate also addresses date-scoped Attendance choices and evidence acknowledgement, stale operational selector results, financial register export context and limit messaging, Payroll run-specific form isolation, Tuition decimal input and policy-context conflicts, Student Grants optional enrollment selection, ordinary invalid Workforce JSON shape handling, statement certification invalidation and invoice/payment correction refresh state. Further fixes cover exchange-rate save recovery, journal option retrieval, role selection refresh, Accounting Periods pagination, attendance financial policy and manual record context, purchase order dirty drafts, fixed asset audit retrieval, institutional configuration refresh/import, financial reference width, attendance mode successor history, rejected leave accrual/group membership resubmission tuition correction event chronology, independently approved permanent/temporary individual and shared schedule changes, and controlled end/rejoin of an open-ended group membership. The existing operating-mode panel also rejects stale approval context.

## Static source coverage closure

All 687 authored source, configuration and test files in the immutable baseline were read, covering 88,569 physical lines. The coverage ledger records exact paths and ranges; of the 832 tracked files, 145 are documentation, generated artifacts or static assets (12 relevant documents also inspected). This is evidence of complete static coverage of the classified authored sources, not a guarantee that all possible defects have been identified. New candidate changes require separate review and tests. Where institutional semantics are unclear, report the question instead of inventing a rule.

## Verification and limits

Run typecheck, lint with zero warnings, application tests, secret-pattern checks, build, native disposable migration/SQL/concurrency CI and authenticated browser acceptance on the exact candidate. Browser scenarios use synthetic data and are not hosted production operations. Static file-by-file review records inspected and outstanding ranges; inventory or test execution alone is not a claim of exhaustive manual review. This candidate does not certify physical biometric devices, institutional production approval, real data, backup/recovery or every physical device.

## Hosted acceptance follow-up, 30 December

On the protected PR #95 development preview the authorized read-only walkthrough covered the main navigation, all 60 general and nine Tuition report choices (64 populated, five valid empty), and all 13 source reconciliation event types. The December 1–23 ledger balanced at IQD 513,356,010.00 per side. Payroll register and downloaded CSV matched twelve demo employees and IQD 14,226,000 net; posted accrual, settlement and budget entries reconciled. English, Sorani and Arabic login/UI direction were observed. Two transient presentation issues were reproduced: Tuition initially showed zero counts and a missing-policy message while the register was pending, and the Payroll finance details showed an empty result during pending retrieval. This follow-up distinguishes loading, failed, genuinely empty and valid populated results in all three languages. No institutional values or database migrations changed. New transactional actions remain covered by isolated authenticated CI, not performed on the shared board data. AI visibility was checked without consuming provider quota.
