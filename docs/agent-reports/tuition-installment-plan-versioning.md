# Tuition & Installments — installment-plan versioning

## Status

Implementation is in progress on `feat/tuition-installment-plan-versioning`. This report describes the proposed code and database changes; it is not a claim that the PR has passed CI or been merged.

## Version model

- Each plan belongs to a `series_id` and has a monotonically increasing `version_no`.
- A revision is a new draft row linked to its predecessor by `supersedes_plan_id`; it never edits the predecessor's name, academic year, source reference, effective dates, or installment lines.
- New plan versions require an explicitly entered `effective_from`; `effective_to` is optional and must not precede the start date.
- Existing plan rows receive distinct version-1 series IDs. Their effective dates are left unset; no date is inferred or backfilled.
- A revision can only be created from the latest independently approved active version. Its name and academic year remain the same as the series.
- Approving a revision independently activates it and changes only the predecessor's status to `superseded`. The predecessor's plan data and installment lines remain intact.
- Withdrawn draft version numbers are not reused; a later revision takes the next available version number.

## Assessment behavior

- New assessments select a plan version by the student's enrollment start date and academic year.
- A superseded version remains eligible only before its approved successor's effective start date.
- A future version cannot be used early; an older version cannot be used after a successor becomes effective.
- If no approved version is effective for the enrollment date, assessment is blocked rather than silently falling back to an older or undated plan.
- Existing student tuition accounts retain their original `plan_id`; this migration does not rewrite historical accounts or installment rows.

## Integrity and authorization

- Plan creators still require `tuition.manage_schedules`; a different authorized user must approve through `tuition.approve_plans`.
- The legacy plan-creation RPC is revoked. The API uses the new effective-dated version RPC.
- Approved and superseded plan metadata is immutable. Installment lines cannot be inserted, updated, or deleted after approval.
- The API filters plan choices to versions effective for the selected student's current enrollment; the database remains authoritative and repeats the validation.
- Academic year, plan effective dates, schedule dates, and installment due dates are left blank until an authorized user supplies them. No institutional values or installment percentages are seeded.

## Validation added

- Both Tuition SQL regression suites now use effective-dated plan creation.
- The fee-schedule approval regression covers missing effective dates, independent approval of a revision, predecessor preservation, effective-version selection for earlier and later enrollment dates, and rejection of future/obsolete plan selections.
- The general Tuition regression checks that the legacy plan-creation RPC is no longer executable.
- Application and database CI, followed by the connected test-database regression runs, remain required before merge.

## Remaining Student Finance work

- Refund, reversal, and void workflows with independent authorization, evidence, and audit history.
- General Ledger integration for tuition assessments, adjustments, receipts, refunds, and reversals.
- Review other Tuition category fields and options to ensure no institution-specific values are silently assumed.
