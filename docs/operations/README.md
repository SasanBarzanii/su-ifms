# SU-IFMS operational safety

This folder contains repository-level procedures and decision templates. It does
not prove that a hosted environment exists or that provider controls are enabled.
Production operation remains blocked until an authorized University decision
records the hosting model, responsible functions, approval paths, recovery
objectives, retention requirements and release authority. Names, values and
contacts are intentionally omitted until approved.

## Local development

1. Install the exact dependencies using `npm ci` and use Node 24 or the version
   selected by the repository CI.
2. Copy `.env.example` to a local-only environment file and replace the
   placeholders using the local Supabase CLI output. Never copy privileged
   keys into `NEXT_PUBLIC_*` settings. Do not commit environment files.
3. Start only a newly created disposable local Supabase project when needed.
   Do not run reset/stop commands against an existing project. Verify the
   project identity and ports before any destructive database test.
4. Run `npm run check:secrets -- --history`, `npm audit`, `npm run lint`,
   `npm run typecheck`, and `npm test`. `npm run build` requires synthetic or
   approved public settings. The history scan checks only refs available in the
   local clone and skips `.env*` paths without opening them.

## Operating procedures

* [Environment and configuration](environment-and-secrets.md)
* [Migration governance](migrations.md)
* [Backup and restoration decision template](backup-and-restore.md)
* [Monitoring and incident response](monitoring-and-incidents.md)
* [Release and recovery controls](release-and-recovery.md)
* [Performance measurement](performance.md)

Provider-level production tasks require separate authorization. The project owner has
specifically designated the connected Soran University Supabase project as development/test
and authorized appropriate development testing and reviewed migrations after identity,
ledger/schema and compatibility checks. This authorization does not apply to any other
hosted project or production. CI and disposable local testing must never target an existing
hosted database. Do not deploy, rotate real credentials, or restore production data as
part of repository CI or local development. Keep the original operating Codespace untouched.
See the [working rules](../WORKING_RULES.md) and [current handoff](../CODEX_HANDOFF.md).
