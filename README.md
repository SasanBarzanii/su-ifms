# Soran University Integrated Financial Management System (SU-IFMS)

SU-IFMS is a Next.js application with Supabase authentication and PostgreSQL
database migrations. The repository contains accounting, finance, procurement, assets, student finance,
HR, attendance, policy and audit implementation work at different maturity levels. The working tree and roadmap do
not establish a hosted production environment or institutional acceptance.

## Project continuity (start here)

For Codex or any new development session, start with [AGENTS.md](AGENTS.md) and the
[SU-IFMS handoff](docs/CODEX_HANDOFF.md). Read the [owner-agreed working rules](docs/WORKING_RULES.md),
[module requirements](docs/REQUIREMENTS.md), [current project status](docs/PROJECT_STATUS.md)
and [remaining roadmap](docs/ROADMAP.md). These living documents capture the project-owner
agreement; older phase reports are preserved as historical evidence.

## Local development

Use Node.js 24 and npm. Install dependencies with:

```sh
npm ci
```

Configure only the public Supabase URL and publishable key in a local-only
`.env.local` file using the placeholders in `.env.example`. Use a newly created
local Supabase project and its publishable values. Never put a service-role key,
database password, or other privileged credential in a `NEXT_PUBLIC_*` value.
Do not read, copy, or commit an existing environment file. Hosted environments
and provider settings are not configured by this repository.

Start the development server with:

```sh
npm run dev
```

## Validation

```sh
npm test
npm run typecheck
npm run lint
npm audit
npm run check:secrets -- --history
```

Run the migration, SQL regression, concurrency, and synthetic forward-repair
checks only through the isolated disposable harness. Docker and the Supabase
CLI are required; the command below supplies the pinned CLI ephemerally if it
is not already installed:

```sh
npm exec --yes --package=supabase@3.0.0 -- node scripts/disposable-database-check.mjs
```

The harness creates a uniquely identified temporary project, verifies its
database identity and migration ledger, and removes only resources whose
ownership it verifies. It does not target existing projects. Do not run
`supabase db reset`, `supabase stop`, or other destructive commands against an
existing local or hosted project.

The production build is run by CI with synthetic public configuration. A local
build needs valid public configuration; it does not establish provider
connectivity or production readiness.

## Operational documentation

See [`docs/operations/README.md`](docs/operations/README.md) for environment
and secret handling, migration governance, backup and restoration, monitoring
and incidents, performance sampling, and release/recovery procedures. These
documents distinguish repository controls from provider configuration and
institutional decisions that have not been evidenced here.

For the separate original operating Codespace, see the [Phase 6 handoff](docs/agent-reports/PHASE_6_ORIGINAL_ENVIRONMENT_HANDOFF.md). It distinguishes application transfer from hosted migration and provides read-only Super Admin smoke checks.

## Scope and release status

The connected Soran University Supabase project is designated development/testing only.
Verify its identity and reconcile ledger/schema before development writes. Keep the
original operating Codespace untouched. Budget Management active development is paused
until the owner authorizes it. Production deployment, migrations and data changes require
separate explicit authorization after whole-system readiness checks.

The current module scope, evidence and next task are recorded in the
[status](docs/PROJECT_STATUS.md) and [roadmap](docs/ROADMAP.md). The earlier
[R0 requirements baseline](docs/agent-reports/su-ifms-r0-roadmap-authority-and-requirements-baseline.md)
and R1/R2 reports remain valuable historical references; they are not assertions of
current completion. Neither a green CI run nor a merged PR establishes production
readiness, institutional approval or provider deployment authorization.
