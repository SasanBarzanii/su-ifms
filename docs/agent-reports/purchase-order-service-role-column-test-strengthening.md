# PO Service-Role Column-Privilege Test Strengthening

## Summary

Added test-only coverage in `supabase/tests/purchase_order_draft_status_hardening.sql` to assert that `service_role` has no effective column-level privileges on `public.purchase_orders`. The existing table-level service-role privilege checks remain unchanged. The strengthened SQL regression passed on a newly created, isolated local Supabase project.

## Exact change

The test's existing `$assert_grants_and_policies$` block now declares `v_column text` alongside `v_privilege text` and adds a nested `FOREACH` loop. It checks all ten columns (`id`, `po_number`, `supplier_id`, `order_date`, `status`, `description`, `created_by`, `created_at`, `updated_at`, and `currency_code`) for each of the four PostgreSQL column privilege types (`SELECT`, `INSERT`, `UPDATE`, and `REFERENCES`). Each check uses `has_column_privilege('service_role', 'public.purchase_orders', v_column, v_privilege)` and raises an exception naming the privilege and column if it returns true. This exercises 40 effective privilege combinations.

The pre-existing table-level loop for all eight relation privileges remains in place: `INSERT`, `SELECT`, `UPDATE`, `DELETE`, `TRUNCATE`, `REFERENCES`, `TRIGGER`, and `MAINTAIN`. No migration, application code, permission, grant, or security behavior was changed.

## Validation performed

- Read `AGENTS.md`, the complete PO SQL regression, and the three referenced supplier/PO, currency, and draft-hardening migrations. Next.js guidance was not needed because no application code was changed.
- Created a fresh Supabase work directory under `/tmp` with a unique project ID (`su-ifms-po-privcheck-20261210`), copied the repository config and migration chain, and started only that isolated local project. The seven checked-in migrations were present in the local migration history, through `20261210100000`.
- `docker exec -i supabase_db_su-ifms-po-privcheck-20261210 psql -v ON_ERROR_STOP=1 -U postgres -d postgres < supabase/tests/purchase_order_draft_status_hardening.sql` — **passed**. The complete test ran to `ROLLBACK`. Passing the script confirms execution of both retained table-level checks and the new nested 10-column × 4-privilege checks in the disposable database.
- Post-test local catalog count query — **passed**: zero POs, zero synthetic auth users, zero synthetic roles, and zero synthetic suppliers remained after rollback.
- `docker exec -i supabase_db_su-ifms-po-privcheck-20261210 psql -v ON_ERROR_STOP=1 -U postgres -d postgres < supabase/tests/organizational_identity_foundation.sql` — **passed**, as an additional database regression on the same fresh isolated project; the test ended with rollback.
- `npm test -- app/api/procurement/purchase-orders/route.test.ts` — **passed**, 1 file and 7 tests.
- `npx supabase --workdir /tmp/su-ifms-po-service-role.GeREZI migration list` — **passed**, confirmed all seven migration versions on the local stack.
- `npx supabase --workdir /tmp/su-ifms-po-service-role.GeREZI stop` — **passed**; the isolated stack stopped with its volume retained. No existing database was reset.
- `git diff --check` — **passed**. An explicit trailing-whitespace scan of the edited SQL test and this report also passed.

## Scope and limitations

The implementation change is limited to the requested test file. This report is the other file created as the requested documentation deliverable. Pre-existing untracked repository files were preserved. Final Git status shows the existing untracked files plus the test and this report; no tracked files are modified, and nothing is staged.

The database checks were run only against the fresh disposable local Supabase project. No hosted database was accessed, and no hosted or production privileges were verified. No commit, push, or deployment occurred. This test improvement does not claim that Phase 5 as a whole is complete or that the system is production-ready.
