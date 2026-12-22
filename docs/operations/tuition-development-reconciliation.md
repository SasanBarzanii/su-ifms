> Owner update for Development Batch 1: Budget Management development and integration are authorized. Soran University is development/test only, contains no real operational data, and compatible development changes are authorized. Mandatory development backup and recovery rehearsal is waived. Production remains separate and requires explicit authorization. Payroll implementation is batch 2 and comprehensive UAT preparation is batch 3. This update supersedes conflicting earlier text below.

# Tuition development migration reconciliation

Reviewed source `2c56519a82619fd27d00db6cd5c3f52b467f6685` against the Soran University development catalog on 22 December 2026. The source has 74 migrations and the hosted ledger has 43 records. The application and disposable database jobs passed on the merged source. [Main CI](https://github.com/SasanBarzanii/su-ifms/actions/runs/51094638596)

## Hosted ledger comparison

Compared fingerprints of recorded SQL with current files and historical migration blobs. Thirty-four records match 33 current source files byte for byte. Two match historical Git blobs. Seven have no identical source located in the migration history. The two effective-date records contain identical SQL and both map to the single source file. The table records SQL identity, which by itself does not establish the full resulting schema.

| Hosted version | Hosted name | Source SQL match |
|---|---|---|
| `20261206113100` | `phase_1_3_schema_baseline` | No identical source located |
| `20261206113200` | `create_budget_lines` | No identical source located |
| `20261218111722` | `phase_5a_suppliers_procurement` | `20261207120000_phase_5a_suppliers_procurement.sql` |
| `20261218112302` | `phase_5_currency_exchange_foundation` | `20261208120000_phase_5_currency_exchange_foundation.sql` |
| `20261218112309` | `phase_5b1_organizational_identity_foundation` | `20261208130000_phase_5b1_organizational_identity_foundation.sql` |
| `20261218112315` | `audit_logs_client_privilege_hardening` | `20261209120000_audit_logs_client_privilege_hardening.sql` |
| `20261218112321` | `phase_5a_purchase_order_draft_status_hardening` | `20261210100000_phase_5a_purchase_order_draft_status_hardening.sql` |
| `20261218112328` | `phase_5a_procurement_creation_audit` | `20261210150000_phase_5a_procurement_creation_audit.sql` |
| `20261218112334` | `phase_5_budget_planned_read_support` | `20261210160000_phase_5_budget_planned_read_support.sql` |
| `20261218112341` | `r1_accounting_authorization_closure` | `20261211100000_r1_accounting_authorization_closure.sql` |
| `20261218112348` | `r1_bounded_general_ledger` | `20261212100000_r1_bounded_general_ledger.sql` |
| `20261218112404` | `phase_6_correction_and_period_controls` | `20261213100000_phase_6_correction_and_period_controls.sql` |
| `20261218112410` | `r1_reversal_idempotency_concurrency` | `20261213110000_r1_reversal_idempotency_concurrency.sql` |
| `20261218112417` | `financial_reports_foundation` | `20261214100000_financial_reports_foundation.sql` |
| `20261218112424` | `chart_of_accounts_hierarchy_rls_fix` | `20261218100000_chart_of_accounts_hierarchy_rls_fix.sql` |
| `20261218112430` | `general_ledger_rpc_bounds_fix` | `20261218110000_general_ledger_rpc_bounds_fix.sql` |
| `20261218112437` | `expenses_supplier_workflow` | `20261218120000_expenses_supplier_workflow.sql` |
| `20261218143339` | `budget_management_controls` | `20261218130000_budget_management_controls.sql` |
| `20261218143345` | `fixed_assets_register` | `20261218140000_fixed_assets_register.sql` |
| `20261218150511` | `student_finance_register` | `20261218150000_student_finance_register.sql` |
| `20261218162209` | `tuition_installments` | `20261218160000_tuition_installments.sql` at Git blob `6b93892ee674` |
| `20261218162215` | `tuition_receipt_register` | `20261218170000_tuition_receipt_register.sql` |
| `20261218162629` | `tuition_foreign_key_indexes` | `20261218180000_tuition_foreign_key_indexes.sql` |
| `20261218162725` | `tuition_adjustment_effective_dates` | `20261218190000_tuition_adjustment_effective_dates.sql` |
| `20261218162741` | `tuition_adjustment_effective_dates` | `20261218190000_tuition_adjustment_effective_dates.sql` |
| `20261222103356` | `settings_users_admin_foundation` | `20261219000000_settings_users_admin_foundation.sql` |
| `20261222103401` | `tuition_fee_schedule_approval` | `20261219200000_tuition_fee_schedule_approval.sql` |
| `20261222103407` | `institutional_policy_configuration` | `20261220100000_institutional_policy_configuration.sql` |
| `20261222103413` | `institutional_policy_bulk_import` | `20261222220001_institutional_policy_bulk_import.sql` |
| `20261222103419` | `tuition_plan_approval_controls` | `20261222240000_tuition_plan_approval_controls.sql` |
| `20261222103425` | `tuition_configurable_currencies_and_payment_methods` | `20261222250000_tuition_configurable_currencies_and_payment_methods.sql` |
| `20261222103651` | `tuition_adjustment_approval_workflow` | No identical source located |
| `20261222104843` | `tuition_adjustment_policy_options` | No identical source located |
| `20261222105036` | `tuition_adjustment_currency_policy_index` | No identical source located |
| `20261222105744` | `tuition_adjustment_maker_checker_alignment` | No identical source located |
| `20261222105859` | `tuition_adjustment_policy_provenance_alignment` | `20261222290000_tuition_adjustment_policy_provenance.sql` at Git blob `7f3ee1334614` |
| `20261222110329` | `tuition_adjustment_legacy_mutation_endpoint_closure` | No identical source located |
| `20261222110724` | `tuition_adjustment_installment_due_date_alignment` | `20261222310000_tuition_adjustment_installment_due_date.sql` |
| `20261222112521` | `tuition_payment_correction_workflow` | `20261222112521_tuition_payment_correction_workflow.sql` |
| `20261222112638` | `tuition_payment_correction_amount_precision` | `20261222112638_tuition_payment_correction_amount_precision.sql` |
| `20261222115927` | `tuition_payment_correction_alignment` | `20261222330000_tuition_payment_correction_alignment.sql` |
| `20261222120046` | `tuition_receipt_status_qualification` | `20261222340000_tuition_receipt_status_qualification.sql` |
| `20261222120638` | `tuition_installment_plan_versioning` | `20261222320000_tuition_installment_plan_versioning.sql` |

## Effects present in development

- The initial Tuition installment file differs from its historical match in the legacy direct-adjustment date rule. The current approval endpoint matches the later source due-date migration. The legacy direct adjustment, approval and rejection RPCs are absent.
- The intermediate adjustment approval workflow introduced a decision table and pending and provenance indexes. Those legacy objects are absent. The live schema has the newer request table, request provenance columns, currency policy index, and enabled adjustment policy validation trigger.
- The historical provenance blob lacks the final source's additional indexes, request visibility changes and legacy endpoint closure. The three extra indexes exist, the request listing routine body matches current source, and the legacy mutation RPCs are absent.
- Ten live routine bodies matched source after whitespace normalization, covering request creation and listing, approvals, rejection, cancellation, policy options and validation, payment recording and the Tuition register. The prerelease correction routines were compared separately in the project status. Older baseline and budget records still lack byte-level equivalence evidence.
- The settlement table is absent. At inspection time there were no pending monetary correction requests and no currently effective active policy that enabled refunds or reversals with a missing stage. Recheck both conditions immediately before applying the settlement migration.

## Development rollout and recovery

1. Verify a recent recoverable snapshot of the Soran University development database through the provider's backup controls and rehearse recovery to a separate authorized target. The connected Supabase tools returned project metadata and an empty branch list, but expose no backup inventory. Record the backup timestamp and restore evidence in the private operations record. [Supabase backup procedures](https://supabase.com/docs/guides/platform/backups)
2. Compare the recovered schema with the source prerequisites. Confirm the correction event and request tables, guard triggers, immutable history, policy helper signatures, RLS and write grants. Capture the ledger and a balance and receipt baseline in the authorized target. Apply only `20261222350000_tuition_payment_correction_settlement.sql` followed by `20261222360000_tuition_payment_correction_effective_stage_policy.sql` in the rehearsal. Those migrations change the balance calculation and enforce stages on new monetary requests and approvals. Keep Tuition writes paused during the two-file rollout.
3. Verify the exact SQL and applied-version recording method before applying the same two files to hosted development. Preserve all historical ledger entries, including the duplicate. The global ledger has unresolved drift, so a bulk migration push or version repair would exceed the evidence.
4. Compare pre-existing receipt totals and installment balances with the baseline. Verify historical corrections retain their balance effect, receipt voids never settle, and synthetic execution and confirmation respect role separation and reject replays. Record both applied versions, verification results and any policy gaps before reopening Tuition writes.
5. If either file fails or any balance or receipt comparison changes unexpectedly, keep Tuition writes paused. Capture the actual schema and ledger before choosing reviewed forward repair or the rehearsed recovery path. A successful first file changes the running database even if the second file fails later.

Hosted development preflight was read-only. Applying the two settlement SQL files remains gated by provider recovery evidence and a rehearsal against the development baseline.

## Development rollout update — 22 December 2026

Owner clarified that the connected project is disposable development/test only, contains no real university data, and a separate clean production database will be created after development. A backup/recovery rehearsal is not a mandatory gate for this development rollout; production recovery requirements remain unchanged. Preflight found zero payments, installments, correction events, pending monetary requests and incompatible active correction policies. Applied the two repository settlement migrations in order via the provider migration tool. Both succeeded; hosted versions are `20261222155815` (source `20261222350000`) and `20261222155831` (source `20261222360000`). Ledger count increased from 43 to 45. Settlement table exists with enabled and forced RLS, two enabled noninternal triggers, no anonymous SELECT or authenticated INSERT privilege. Payment, installment and correction counts remain zero. Historical ledger drift remains unresolved; no reset or bulk replay performed. Full synthetic workflow and application integration tests remain pending; zero-row counts do not prove historical balance preservation. No production deployment or policy values authorized.

## Isolated regression verification — 22 December 2026

Owner approved existing isolated GitHub Actions CI as the standard comprehensive regression environment. Verified main run [51103012316](https://github.com/SasanBarzanii/su-ifms/actions/runs/51103012316), commit `c59a903b7fd545da2586627119709cbc57246e5b`: both application and database jobs succeeded. Database job 157802942324 logs confirm PostgreSQL 17.11 disposable instance, exact 74-version ledger, all 26 SQL suites including tuition installments, fee schedule approval, payment corrections and migration alignment, synthetic failure forward repair and owned resource cleanup. Hosted regression attempt encountered an existing open accounting period overlap; adjusted execution was blocked by platform security. No bypass attempted. Hosted integration and historical ledger reconciliation remain pending; isolated CI success is not evidence of hosted end-to-end behavior. No production changes.

## Hosted endpoint and index verification

Read-only catalog inspection confirmed 17 correction-related functions (7 public authenticated RPCs and 10 private helpers). Anonymous EXECUTE denied for all 17; authenticated EXECUTE denied for all 10 private helpers. Settlement table has five indexes, including unique execution reference per correction, one decision per parent execution and one confirmation per correction. These checks establish deployed structure and privileges, not actual hosted workflow behavior. No hosted data or policies changed. Hosted end-to-end testing and historical migration reconciliation remain open.

## Historical adjustment reconciliation findings

Hosted ledger: 45 rows versus 74 repository files; 4 exact version/name matches, 34 name-only hosted rows (including duplicate effective-date name), 7 unmatched hosted rows, 37 repository names absent from hosted ledger. Historical due-date alignment 20261222110724 is byte-identical to repository 20261222310000. Maker-checker 20261222105744 differs from 20261222260000 (legacy function removal versus privilege revocation); hosted catalog confirms add_tuition_adjustment, approve_tuition_adjustment and reject_tuition_adjustment absent, current request/approval endpoints authenticated-only among checked client roles. Provenance 20261222105859 differs from 20261222290000; all seven repository provenance indexes are present on hosted adjustment tables. These are targeted catalog checks, not full semantic equivalence. Four remaining historical records and remaining SQL differences require review. No migration replay, ledger repair, schema or data mutation performed.

## Hosted function body equivalence

Compared pg_proc.prosrc directly with canonical migration dollar-quoted bodies. Exact matches: approve_tuition_adjustment_request (20261222310000), request_tuition_adjustment, get_tuition_adjustment_requests, tuition_adjustment_policy_option_allowed, tuition_adjustment_policy_requires_reference, tuition_adjustment_policy_setting_id, validate_tuition_adjustment_policy_activation (20261222290000). Approval function has empty search_path, explicit authentication/permission checks, self-approval rejection, row locks, paid-installment rejection, effective date and provenance checks, discount bounds and audit logging. Seven exact body matches, not full schema or runtime equivalence. Earlier catalog checks: legacy decisions table absent, current request table present, policy options helper retains adjustment options and adds correction options, currency index present, legacy endpoints absent. Both adjustment tables forced RLS, authenticated direct writes denied, request linkage unique, independent approver and review metadata constraints present. No hosted mutations. Hosted end-to-end testing remains open.

## Payment correction and settlement function equivalence

Compared all 17 hosted correction-related pg_proc.prosrc bodies against the latest definitions in repository migrations 20261222112521, 20261222112638, 20261222330000, 20261222350000 and 20261222360000. All 17 matched exactly, including seven public RPCs and ten private helpers. Together with seven earlier adjustment function body matches, 24 exact comparisons are verified. No hosted changes required. This does not establish complete schema equivalence or hosted end-to-end behavior; application integration remains pending.


### Application configuration and form isolation verification

- CI run 51109274878 passed after adding 17 API contract tests (36 total in the Tuition route test file).
- Removed the assumed adjustment rate and automatic adjustment option selection; CI run 51110374069 passed.
- Isolated payment, adjustment, correction and approval form values across records; CI run 51111250057 passed at commit 47a6a62828099299f2b8a70bedcf1604444062cc.
- Inspected Settings and Users templates for tuition.options, tuition.adjustments and tuition.payment_corrections: institutional option arrays are empty and undecided flags null. Draft creation/import and independent activation are available in source.
- Inspected repository migrations 20261222250000, 20261222290000 and 20261222360000 for effective approved policy checks, explicit flags, provenance and fail-closed validation. This is source inspection, not complete hosted schema equivalence or browser acceptance.
- No institutional values were established and no hosted database changes were made in this stage. Owner manual acceptance is reserved for the completed system; development verification remains the development team's responsibility.
