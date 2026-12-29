# Final independent review remediation candidate

Baseline: merged PR #94, 5dfcf9c38de5e3d04d7385b666f38839991ba57e (tree 6661521ed14883244d8d9c0df6442cf962548b80). The existing protected development demonstration remains unchanged until a separately verified successor is ready. No institutional values, schema migrations, production settings or shared demonstration transactions are changed.

## Confirmed Codex review findings

- FIN-01: journal entry form totals, eligibility, display and request payload use the shared exact decimal/cents contract rather than floating-point accumulation.
- AI-01: explicit Gregorian date normalization is consistent between the request, audit, authorized policy retrieval and answer; unresolved or ambiguous dates request clarification.
- AI-02: explicit purchasing/receipt intent retains the purchasing context and does not select unrelated Tuition data; explicit cross-module questions and existing permissions remain supported.
- COA-01: authorized parent options use bounded search and pagination independently of the account register; exact parent ancestry preflight avoids rejecting a real parent because it is outside the first API page.
- REP-01: payroll unit lookup distinguishes pending, empty, failure and ready, with retry and no execution/export for an unavailable scope.
- LOC-01/02: journal balance and detail feedback and HR leave-balance errors are localized in English, Sorani and Arabic.
- Attendance lint and timestamp display: hook cleanup and explicit time-zone formatting with ISO fallback preserve reliable display.

## Additional source review corrections

During the renewed defensive static review, the candidate also addresses date-scoped Attendance choices and evidence acknowledgement, stale operational selector results, financial register export context and limit messaging, Payroll run-specific form isolation, Tuition decimal input and policy-context conflicts, Student Grants optional enrollment selection, ordinary invalid Workforce JSON shape handling, statement certification invalidation and invoice/payment correction refresh state. Additional checks and supported coverage are recorded separately in the review ledger. Where institutional semantics are unclear, report the question instead of inventing a rule.

## Verification and limits

Run typecheck, lint with zero warnings, application tests, secret-pattern checks, build, native disposable migration/SQL/concurrency CI and authenticated browser acceptance on the exact candidate. Browser scenarios use synthetic data and are not hosted production operations. Static file-by-file review records inspected and outstanding ranges; inventory or test execution alone is not a claim of exhaustive manual review. This candidate does not certify physical biometric devices, institutional production approval, real data, backup/recovery or every physical device.
