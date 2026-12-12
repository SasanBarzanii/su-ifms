# Database migration workflow

## Repository rules

* Add schema changes as a new, timestamp-ordered SQL file under
  `supabase/migrations/`; do not rewrite released migration history to conceal
  drift. Include least-privilege ACLs, RLS/function review and regression SQL
  where relevant.
* Review the full migration and its forward-recovery implications before
  approval. Classify destructive operations and require a verified backup and
  explicit environment authorization before any non-disposable application.
* Validate a fresh chain and supported upgrade in a newly created disposable
  local database. Check the Supabase migration ledger; never mark a version
  applied merely to force agreement.
* On failure, preserve the database and logs, stop further migration attempts,
  compare the actual schema with migration files, and prepare a reviewed
  forward repair. Do not assume transactional rollback covers every operation.

## Current boundaries

The checked-in disposable-database runner provisions a new temporary Supabase
project identity, checks for resource collisions, chooses an available port
block, and verifies ownership before cleanup. It stages the historical audit
privilege migration so that a synthetic sentinel row is inserted before that
migration, then applies the remaining migrations and compares the complete
ledger with the ordered checked-in migration filenames. It runs Phase 5 and R1
SQL regressions and a synthetic failed-migration/forward-repair check. This
describes the runner; it does not mean GitHub-hosted CI has executed.

The runner does not establish an upgrade from a supported prior production
schema: no authoritative prior schema fixture has been approved. Manual Phase
5 `psql` application did not demonstrate migration-ledger tracking. The
Planned Budget migration remains a reconstruction, not recovered original
provenance, and a fresh successful chain cannot prove the state of a historical
hosted database.

CI evidence is not hosted database evidence. A migration failure must not be
repaired by changing provider state or rewriting historical migrations without
separate approval.

## Required release record

For any later authorized environment, retain source commit, ordered migration
IDs, target environment identity (without credentials), reviewer and approval
evidence, preflight result, ledger before/after, execution outcome, application
compatibility check, and recovery/forward-repair decision. Operator and
approver functions remain unresolved until institutional confirmation.
