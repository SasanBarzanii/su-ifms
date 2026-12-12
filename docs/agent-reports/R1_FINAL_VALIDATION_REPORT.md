# R1 final validation report

**Branch / starting HEAD:** `dev/phase-6-inspection` / `360642c20714332a710cebe7dad3f9d96754e7ef`\
**Initial state:** pre-existing modified/untracked work preserved. PostgreSQL validation used only a newly generated `su-ifms-r1r2-*` project; no existing local or hosted database was targeted.

## Exact application/security checks

| Command | Result |
|---|---|
| `npm test` | PASS, 34 files / 329 tests |
| `npm run typecheck` | PASS (`tsc --noEmit`) |
| `npm run lint` | PASS |
| `npm audit` | PASS at execution time, 0 vulnerabilities |
| `npm run check:secrets -- --history` | PASS: 218 current files; one `.env*` file skipped unopened; history covered 74 commits and unique non-environment text blobs; zero environment-file revisions read |
| `node --check scripts/disposable-database-check.mjs && node --check scripts/r1-concurrency-check.mjs` | PASS |
| `npm run build -- --webpack` in an isolated `/tmp` source copy with synthetic `NEXT_PUBLIC_SUPABASE_URL=https://example.invalid` and synthetic publishable key | PASS, Next.js 16.4.6 compiled/typechecked and generated all 20 static pages. Runtime API logging against the deliberately invalid URL was non-fatal; build output stayed outside the repository. |

Relevant tool versions: Node.js v24.22.2, npm 11.19.1, TypeScript 5.9.3, Vitest 4.1.12, Next.js 16.4.6, Supabase CLI 3.0.0 (ephemeral package), PostgreSQL 17.11.

## Disposable PostgreSQL evidence

Command: `node scripts/disposable-database-check.mjs`.

The final run created project `su-ifms-r1r2-local-1-9f3b92a3` on port block beginning `48764`, verified the project-owned database identity `postgres|17.11|postgres`, applied the exact 13-migration chain from empty, checked the ordered migration ledger against all migration filenames, passed all seven SQL regressions, preserved and exercised the audit migration sentinel, and completed synthetic failed-migration/forward-repair checks. Output: `R1_CONCURRENCY_PASS same_key_waiters=2 different_key_waiters=2 close_post_waiters=2 same_id=8a051de6-089f-4eb4-bca9-18d03e2d2c64 unique_reversal_state=1|draft period_journal_state=posted|open reversal_audit_events=2`, then `SYNTHETIC_FAILURE_FORWARD_REPAIR_PASS` and `DISPOSABLE_DB_CLEANUP_PASS`. The close operation safely rejected while the posting transaction held the period row; after posting committed, the final period remained open with the journal posted. Cleanup completed for resources independently verified by the unique Docker ownership labels. The harness verified Supabase CLI 3.0.0 and resolved it through PATH or a pinned ephemeral `npm exec --package=supabase@3.0.0` child invocation. It retains its temporary evidence directory on failure or cleanup failure and removes it after successful owned-resource cleanup.

Existing SQL regressions passed: `audit_logs_privilege_hardening.sql`, `organizational_identity_foundation.sql`, `planned_budget_read_security.sql`, `procurement_creation_audit.sql`, `purchase_order_draft_status_hardening.sql`, `r1_accounting_privileges.sql`, and `r1_accounting_behavior.sql`.

### Concurrent cases

The new regression launches independent `psql` processes inside the disposable PostgreSQL container and holds a row lock in a separate session. Before releasing that barrier, the harness queries `pg_stat_activity` and requires the expected number of sessions to be waiting on PostgreSQL locks. This provides observed overlap rather than sequential simulation.

1. Same actor, same idempotency key, same payload: two contending requests return the same correction journal ID; one linked draft exists; a subsequent retry returns the same ID with `replayed=true`.
2. Same original, different keys: two contending requests produce one successful corrective draft and one rejection specifically reporting that the original already has a full reversal; exactly one relationship exists.
3. Posting races period close: two sessions contend on the period row. The final state must be `posted|closed` or `posted|open`; if close observes the pending journal first it must reject with the pending-journals guard, after which posting succeeds. Closing with an unposted journal is not accepted as a valid result.

The harness also verifies reversal audit events and that the independent contender sessions have exited after success/rejection. Exact final values are printed as `R1_CONCURRENCY_PASS ...` in the harness output and included in the completion report.

## Security and authority results

- SQL regressions verified database role denial of direct journal writes and authority-table mutation, unauthenticated reversal and reopen denial, role-separated workflow, exact balances, audit immutability and protected metadata. Function ACL regressions checked owner, `SECURITY DEFINER`, empty `search_path`, and client/service-role execute grants.
- Proxy regressions now reject malformed non-null claims without a non-empty `sub`; the valid test outcome is included in the 329 passing Vitest total. Expired/invalid claims are also denied, and liveness remains available without auth.
- `getClaims()` verifies the JWT signature and expiry, but Supabase documents that an unexpired token can remain valid after server-side session revocation. Immediate revocation across devices is not demonstrated or assumed to be a project requirement; if required, it needs an explicit session-check design and hosted integration evidence.
- Migration review confirmed `create_journal_reversal` remains `SECURITY DEFINER`, empty `search_path`, postgres-owned, not executable by `PUBLIC`/`anon`/`service_role`, and granted to `authenticated` only.
- `accounting.reverse` and `accounting.reopen_period` are defined, but no production role assignments exist in the migration chain. Only synthetic test mappings assign them. No institutional permission assignment was invented.
- Audit evidence covers tested records and triggers, not approved retention/privacy/records policy or centralized monitoring.

## Limitations

No hosted database/provider settings, hosted CI run, production backup, restore, alert delivery, Finance UAT, University accounting approval or independent external audit was performed. Branch-protection inspection was attempted through the GitHub API but returned 403, so its status remains unknown. The migration test proves a fresh disposable chain and synthetic forward repair, not an existing hosted-schema upgrade or provider backup restoration. See R10 for closure gates.
