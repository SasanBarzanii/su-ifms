# Soran University Integrated Financial Management System (SU-IFMS)

SU-IFMS is a Next.js application with Supabase authentication and PostgreSQL
database migrations. The repository currently contains accounting controls,
Chart of Accounts, journal and period workflows, a bounded General Ledger, and
additional conditional finance foundations. The working tree and roadmap do
not establish a hosted production environment or institutional acceptance.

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

The approved working roadmap is recorded in
[`docs/agent-reports/su-ifms-r0-roadmap-authority-and-requirements-baseline.md`](docs/agent-reports/su-ifms-r0-roadmap-authority-and-requirements-baseline.md).
R1 and R2 repository work is assessed in the final reports under
`docs/agent-reports/`. R3–R9 remain conditional future workstreams. Hosted
backups/restoration, centralized monitoring and alerting, hosted CI and release
controls, institutional policy approval, Finance UAT, independent review, and
production release authorization are not established by local tests.
