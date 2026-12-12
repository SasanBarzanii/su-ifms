# Backup and restoration decision template

No production backup setup, provider subscription, configured schedule, tested
restore, or institutional recovery acceptance is asserted by this repository.
Supabase availability alone is not evidence that backups are enabled.

Before production release, the authorized institution must record:

| Decision | Approved value/evidence |
|---|---|
| System/data inventory, including object storage | UNRESOLVED — institutional confirmation required |
| Infrastructure and backup owner | UNRESOLVED — institutional confirmation required |
| Backup mechanism and encryption/storage boundary | UNRESOLVED — institutional confirmation required |
| Frequency, retention and deletion rules | UNRESOLVED — institutional confirmation required |
| RPO and RTO | UNRESOLVED — institutional confirmation required |
| Restore authorization and isolated target | UNRESOLVED — institutional confirmation required |

## Controlled restore evidence template

For each future approved exercise record the source backup ID (not a secret),
source and isolated target identities, authorization, date/time, application
and migration versions, database and storage components included, integrity
checks, application smoke checks, elapsed measurements, deviations, cleanup
confirmation and independent reviewer. Never restore over production as a
test. A local dump/import exercise cannot establish provider backup coverage or
institutional recovery readiness.
