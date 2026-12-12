# Release and recovery controls

Repository CI runs application checks and a disposable local migration job. It
does not deploy. There is no automatic production deployment, production
credential, release approver, environment inventory or provider rollback
mechanism established here.

Before any future deployment, the authorized release procedure must identify
the target environment, source commit, build artifact, migration set, CI
evidence, approved operator and approver, preflight, backup/recovery evidence,
health check, post-release verification and rollback or forward-repair plan.
Database and application changes require a compatibility review and migration
ledger check. Never use local CI credentials or a developer project for
production operations.

Production deployment remains blocked pending institutional ownership,
hosting, access, recovery objective, maintenance and release-authority
decisions plus the R10 integrated release gate. CI success is not deployment
authorization.
