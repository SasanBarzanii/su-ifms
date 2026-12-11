# Phase 5 Migration File Mismatch Investigation

**Date:** 2026-12-10<br>
**Mode:** Read-only source inspection. No SQL or database commands were run.

## Files compared

1. `supabase/migrations/20261210150000_phase_5a_procurement_creation_audit.sql`
2. `supabase/migrations/20261210160000_phase_5_budget_planned_read_support.sql`

Both files are 68 lines and 1,809 bytes. `cmp -s` reported equality, and both have SHA-256:

`2124bc5d191a30594e25b38c1b96fb2ce000034f3b7f0b7a7e82189892b127a4`

The second filename describes Planned Budget support, but its complete contents are an exact duplicate of the supplier/PO creation-audit migration. It defines `record_procurement_creation_audit()`, revokes direct execution, and creates `suppliers_audit_insert` and `purchase_orders_audit_insert` triggers. It contains no budget function, budget policy, grant, or other Planned Budget SQL.

## Planned Budget SQL search

Repository-wide source searches found references to `list_planned_budget_account_labels()` in:

* `app/api/budget/planned/route.ts` (RPC call)
* `app/api/budget/planned/route.test.ts` (mock expectation)
* `supabase/tests/planned_budget_read_security.sql` (privilege, function metadata, result, and denial assertions)

However, no migration in `supabase/migrations/` defines that function. The planned-budget SQL regression expects the function to exist, and the API calls it, but the implementation SQL is absent from the migration directory. The migrations present for the two relevant timestamps are only the two identical files above; no alternate Planned Budget migration filename was found in the repository file listing or source search.

## Finding

The intended Planned Budget migration was not found under another repository filename. Its SQL definition appears to have been omitted or overwritten by a duplicate copy of the procurement audit migration. Read-only inspection cannot establish whether an earlier transient copy existed outside the current repository; there is no current source evidence for such a copy.

The migration chain as currently stored is inconsistent: applying `20261210150000...` creates `public.record_procurement_creation_audit()`, then applying the byte-identical `20261210160000...` attempts another plain `CREATE FUNCTION` with the same signature. PostgreSQL would reject the second definition as an existing function before it reached the duplicate trigger definitions. This conclusion follows from the SQL text; the migration was not executed in this investigation.

## Report accuracy

`docs/agent-reports/phase-5-safe-scope-implementation-report.md` states that `20261210160000_phase_5_budget_planned_read_support.sql` adds `list_planned_budget_account_labels()`, and that the complete migration chain and Planned Budget SQL regression passed. Those statements do not match the current migration file contents. The report also lists the migration as a newly created Planned Budget migration, but the file currently contains only the procurement audit SQL.

The current source therefore does not support the report’s claim that the Planned Budget label helper is installed by the migration chain. The API and SQL regression reference a function for which no migration definition exists. The report’s stated successful application of both migration files and the Planned Budget SQL test is in direct tension with the current identical migration files. This inspection did not rerun the migration or tests and cannot determine what exact file contents were present in the earlier test environment.

## Evidence and limits

Commands used were read-only: `wc`, `diff`, `cmp`, `sha256sum`, `cat`, `nl`, `rg`, `git status`, and `rg --files`. The inspected working tree reports both migration files as untracked. No files were edited or created except this requested investigation report. No migration was run, no database was accessed, and no hosted Supabase project was accessed.

**Conclusion:** confirmed migration-file mismatch. The second migration duplicates the first byte-for-byte; the Planned Budget SQL function definition is missing from the repository migrations; and the implementation report’s description of that migration and its validation is not supported by the current files.
