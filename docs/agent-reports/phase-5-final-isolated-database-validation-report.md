# SU-IFMS Phase 5 — Final Isolated Database Validation Report

**Date:** 2026-12-11
**Verdict:** **VALIDATION PASSED WITH LIMITATIONS**
**Branch:** `dev/phase-5-procurement-expenses`
**HEAD:** `90fdc96ea0720341a9242e4c0acf0561f337afdc`

## 1. Scope and result

This mission applied the repository’s nine migration files to a newly created local Supabase database in timestamp/dependency order, including the reconstructed Planned Budget read-support migration, then ran all five relevant SQL regression scripts. Each migration application and regression script exited successfully. Each regression script ended in `ROLLBACK`; post-test checks confirmed no synthetic fixtures remained and the pre-hardening audit sentinel was unchanged.

The application and database validation supports the tested Phase 5 safe-scope changes. It does not establish hosted Supabase behavior, institutional approval, production readiness, or completion of the broader Phase 5 roadmap. The migrations were applied directly with `psql` in order so that the audit sentinel could be inserted between the foundation migrations and audit hardening; the Supabase migration-history ledger was not used to track these manual applications.

## 2. Initial repository state and preservation

* Branch: `dev/phase-5-procurement-expenses`, tracking `origin/dev/phase-5-procurement-expenses`; HEAD was `90fdc96ea0720341a9242e4c0acf0561f337afdc`.
* There were no staged changes. The working tree already contained tracked application modifications, a pre-existing modification to `supabase/tests/audit_logs_privilege_hardening.sql`, and numerous untracked Phase 5 migrations, tests, reports, and `supabase/.temp/` artifacts.
* The reconstructed migration and other pre-existing Phase 5 files were preserved. No application code, migration, or SQL regression test was modified in this mission. The only repository file created by this mission is this report.
* Final branch, HEAD, and pre-existing working-tree changes remain unchanged; this report is an additional untracked file. No file was staged, committed, pushed, merged, or deployed.

The reconstructed migration’s SHA-256 during validation was `2e8c5f8336d156f9e482f684d35da201e9e4765b2d32c4d22e88d2b4f04d628d`. The procurement creation-audit migration’s SHA-256 was `2124bc5d191a30594e25b38c1b96fb2ce000034f3b7f0b7a7e82189892b127a4`.

## 3. CLI, runtime, and isolation

The Supabase CLI was not installed on `PATH`. It was installed outside the repository with:

```sh
npm install --prefix /tmp/su-ifms-phase5-validation-cli-20261211 supabase
```

The CLI reported version **3.6.0**. Docker server version was **29.9.2-2**. The existing local project inventory was inspected before startup. The project `su-ifms-po-privcheck-20261210` was running on ports 54321–54324; its database container ID began `4792a45f6d88`. Its containers were left running and unchanged. The retained volumes for `su-ifms-phase5-audit-evidence-20261210` were present and were not used or modified.

A fresh temporary project was configured outside the repository at `/tmp/su-ifms-phase5-final-validation-20261211-x7k2`, with requested project ID `su-ifms-phase5-final-validation-20261211-x7k2`. The CLI’s effective Docker resource prefix was `su-ifms-phase5-final-validation-20261211` (the CLI normalized/truncated the configured suffix). This prefix did not exist in the container or volume inventory before startup.

Ports were checked free before startup and assigned as follows: API/Kong 55721, database 55722, Studio 55723, Mailpit 55724, analytics 55727, shadow database 55720, edge inspector 55728, and disabled pooler 55729. The database container ID was `c57ac76c38c9e1899b6cc80df151f4df9d9764785ea900de47ef7684c884bc47`; its dedicated data volume was `supabase_db_su-ifms-phase5-final-validation-20261211`. Edge-runtime and storage volumes also used this unique project prefix. The database was PostgreSQL 17.12. Initial inspection confirmed zero Phase 5 application tables before applying migrations.

The temporary config disabled automatic migration execution to permit the audit sentinel to be inserted at the required point. `supabase start --workdir /tmp/su-ifms-phase5-final-validation-20261211-x7k2` exited 0. Its non-fatal initialization message noted that the configured optional `supabase/seed.sql` file did not exist; there was no seed file requirement in this repository. Generated local keys and connection strings were not displayed or included in this report.

## 4. Migration application

The nine current migration files were applied in their timestamp/dependency order using the equivalent command for each file:

```sh
docker exec supabase_db_su-ifms-phase5-final-validation-20261211 \
  psql -X -v ON_ERROR_STOP=1 -q -U postgres -d postgres \
  -f /tmp/phase5-migrations/<migration-filename>
```

Every command exited **0**:

1. `20261206113100_phase_1_3_schema_baseline.sql`
2. `20261206113200_create_budget_lines.sql`
3. `20261207120000_phase_5a_suppliers_procurement.sql`
4. `20261208120000_phase_5_currency_exchange_foundation.sql`
5. `20261208130000_phase_5b1_organizational_identity_foundation.sql`
6. `20261209120000_audit_logs_client_privilege_hardening.sql`
7. `20261210100000_phase_5a_purchase_order_draft_status_hardening.sql`
8. `20261210150000_phase_5a_procurement_creation_audit.sql`
9. `20261210160000_phase_5_budget_planned_read_support.sql`

Before migration 6, the test’s documented synthetic audit sentinel was inserted into the new database. The PO hardening migration emitted its expected notice that `purchase_orders_insert_draft_only` did not exist before its guarded drop; application continued and exited 0. The reconstructed Planned Budget migration applied successfully as migration 9; no duplicate function or trigger error occurred.

Migration SQL was applied directly through `psql`, not recorded using the Supabase CLI migration ledger. This approach applied the exact repository files in order and allowed the sentinel-before-hardening condition required by the audit regression. No reset or migration was run against either existing local project.

## 5. SQL regression results

Each script was executed as follows, with `ON_ERROR_STOP=1`:

```sh
docker exec supabase_db_su-ifms-phase5-final-validation-20261211 \
  psql -X -v ON_ERROR_STOP=1 -U postgres -d postgres \
  -f /tmp/phase5-tests/<test-filename>
```

| Regression file | Exit | Final transaction result |
|---|---:|---|
| `supabase/tests/audit_logs_privilege_hardening.sql` | 0 | `ROLLBACK` |
| `supabase/tests/procurement_creation_audit.sql` | 0 | `ROLLBACK` |
| `supabase/tests/purchase_order_draft_status_hardening.sql` | 0 | `ROLLBACK` |
| `supabase/tests/organizational_identity_foundation.sql` | 0 | `ROLLBACK` |
| `supabase/tests/planned_budget_read_security.sql` | 0 | `ROLLBACK` |

The prompt referred to `po_draft_status_hardening.sql`; the actual repository filename executed was `purchase_order_draft_status_hardening.sql`.

### Assertions exercised

* **Audit hardening:** anon has no effective audit privileges; authenticated retains only SELECT plus `audit.view` filtering; service role retains the explicit table and column privileges. The test inspected the immutable trigger’s binding and enabled state, the `postgres`-owned SECURITY DEFINER accounting and exchange-rate audit writers, empty search paths, and privileged UPDATE/DELETE rejection by the immutable trigger with the expected error. It exercised the exchange-rate audit insertion path and compared the full sentinel row.
* **Procurement creation audit:** exact one-event-per-row supplier/PO insertion, authenticated actor, action/module/table/record/timestamp, minimal payload and PII exclusions, no event from rejected or rolled-back inserts, no client audit forgery, and trigger/function owner/security/grants. The separate insert path produced no duplicate event for a row.
* **PO draft hardening:** authorized omission of status yielded `draft`; explicit non-draft and creator spoofing were rejected under database role context; a user lacking `procurement.create` could not insert; existing read behavior remained; only permitted authenticated insert columns remained; service-role table-level and 40 effective column-level privilege assertions passed; all pre-existing PO columns in the snapshot comparison were unchanged.
* **B1 identity:** all three tables remained empty before synthetic fixtures, forced-RLS and inaccessible to anon/authenticated/service role with no policies or organizational permissions. Synthetic generic type definitions, stable identities and multiple immutable versions, multi-level parent-version links, referential constraints, cycle prevention, and trigger-specific immutable-history assertions passed.
* **Planned Budget:** effective table/column privileges and existing RLS/policies remained as expected. A user with `budget.view` but not `accounting.view` could query permitted budget rows but not directly query COA; the helper returned only the referenced account label, not an unreferenced account. The helper’s ownership, SECURITY DEFINER, empty search path and execute grants passed. A user without `budget.view` was denied.

### Post-test rollback and preservation checks

The following read-only queries ran against the same isolated database after all test scripts. All counts were zero except the sentinel, which matched exactly:

| Post-test check | Result |
|---|---:|
| `purchase_orders` where `po_number LIKE 'LOCAL-PO-%'` | 0 |
| Supplier codes `LOCAL-AUDIT-%` | 0 |
| PO numbers `LOCAL-AUDIT-%` | 0 |
| B1 types `SYNTH-%` | 0 |
| B1 organizational units | 0 |
| B1 organizational versions | 0 |
| Budget lines for synthetic year 2099 | 0 |
| COA accounts `LOCAL-BUDGET-PLAN-%` | 0 |
| Exact complete pre-hardening audit sentinel row | 1 |

The label function metadata query returned owner `postgres`, `prosecdef=true`, and `search_path=""`. Effective execution privileges were authenticated `true`, anon `false`, service role `false`.

An initial attempt to submit these read-only residual SQL statements omitted `docker exec -i`, so it returned no query result and was not counted. The checks were rerun with `docker exec -i`; the table above records only the successful query output.

## 6. Application validation

The full current Vitest suite was rerun after database validation:

| Command | Result |
|---|---|
| `npm test` | Passed: 26 files, 313 tests |
| `npm run lint` | Exit 0 |
| `npx tsc --noEmit` | Exit 0 |
| `git diff --check` | Exit 0 |

No application code changed during this database-validation mission. `npx next typegen` and production build were not rerun. The earlier safe-scope report records successful type generation and Webpack build, along with a default Turbopack build failure caused by `Operation not permitted` while binding a worker port. That build failure is not claimed to be resolved here.

## 7. Cleanup and preservation

`supabase stop --workdir /tmp/su-ifms-phase5-final-validation-20261211-x7k2` exited 0 and reported `backup=true`. The CLI removed this project’s containers and network; no containers remain with the validation-project prefix. The project’s three dedicated Docker volumes remain stopped/retained. Its temporary config and validation logs remain outside the repository under `/tmp`. This keeps the validation state recoverable while avoiding any changes to existing projects.

After stop, the pre-existing `su-ifms-po-privcheck-20261210` database container remained running with the same observed ID prefix `4792a45f6d88`; its data was not queried or changed. The prior `su-ifms-phase5-audit-evidence-20261210` volumes remain present. No hosted Supabase access occurred.

## 8. Failures, skipped checks, and limitations

* No migration application or SQL regression failed. No SQL regression was skipped.
* Manual `psql` application did not populate/verify Supabase CLI migration-history metadata.
* The current run did not repeat Next type generation or the production build because no application code changed; earlier results are reported as historical evidence, not current-run passes.
* The local-only evidence does not verify hosted grants, schema state, or behavior.
* Institutional policy approval and production readiness remain outside the evidence. Phase 5 capabilities gated on authoritative organizational, procurement, budget, accounting, currency, or payment rules remain gated.

## 9. Verdict

**VALIDATION PASSED WITH LIMITATIONS.** The reconstructed Planned Budget migration applied successfully in a newly created isolated local database; all five required SQL regression scripts passed and rolled back; the full Vitest suite, lint, TypeScript, and diff checks passed. The manual migration-history limitation, non-rerun build/type-generation checks, and absence of hosted validation are recorded above. This report does not declare Phase 5 complete or production-ready; a separate independent review remains required for final scope closure.
