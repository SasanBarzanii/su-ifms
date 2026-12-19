# Student Grants & Financial Assistance — Institutional Configuration Integration

**Branch:** `dev/student-grants-policy-configuration`

## What is configurable

Student Grants no longer fixes these institution-defined option lists in the application or database:

- Grant programme types
- Funding sources
- Programme administration modes
- Payment frequencies
- Supported currencies for grants
- Payer types
- Payment channels
- Which payer types are allowed for each administration-mode and funding-source combination
- Whether a payment frequency requires a covered period

These values are read from the approved, effective-dated institutional setting with key `student_grants.options`.

## Configure the options

In **Settings & Users → Institutional Configuration**, create a draft with:

- Setting key: `student_grants.options`
- Category: `Student Grants`
- Value type: `JSON`
- A display label and effective start date
- The JSON object below, populated with the University's own values

The draft creator and approver must be different users. The approved version must include an approval reference. No option values are inserted by this migration.

```json
{
  "grant_types": [],
  "funding_sources": [],
  "administration_modes": [],
  "payment_frequencies": [],
  "currencies": [],
  "payer_types": [],
  "payment_channels": [],
  "payer_compatibility": {}
}
```

Each option list contains objects using this shape:

```json
{
  "value": "",
  "label_en": "",
  "label_ku": "",
  "label_ar": ""
}
```

Each `payment_frequencies` option must also include `requires_period` as `true` or `false`. `payer_compatibility` maps `<administration_mode>|<funding_source>` to an array of allowed payer option values. The values in these mappings must match the configured option values exactly. Currency values use three-letter uppercase currency codes.

## Enforcement and historical behavior

- Programme creation validates its option values against the approved configuration effective on the programme start date.
- Award currency is checked against the policy effective on the award start date.
- Payment frequency behavior, payer compatibility, currency and payment channel are checked against the approved policy effective on each payment date. A later policy version can therefore govern future payment events for an existing programme without rewriting earlier payment records.
- Missing option lists, a missing `requires_period` flag, or a missing payer-compatibility mapping block the affected create/payment action; the application does not substitute an assumed rule.
- Existing grant programmes, awards and disbursement records are not rewritten.
- The grant register remains readable while configuration is incomplete.
- Grant entries remain records of approved awards and payment evidence; this integration does not execute payments or create accounting journals.

## Verification

The SQL regression suite uses synthetic test-only option values to verify that custom institution-defined values are accepted, values absent from configuration are rejected, effective dates are enforced, recurring-period behavior is configuration-driven, payer compatibility is enforced, and direct client table writes remain blocked.
