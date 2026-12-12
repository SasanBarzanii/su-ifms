# SU-IFMS R2 — Operational Safety Foundations

**Document type:** Comprehensive master implementation plan; planning and inspection only\
**Inspection baseline:** `/home/codespace/su-ifms`, branch `dev/phase-6-inspection`, HEAD `360642c20714332a710cebe7dad3f9d96754e7ef`\
**Governance:** R2 is an owner-approved *working roadmap workstream* under R0–R10. This plan does not approve institutional operating policy, implementation, production hosting, or release.

## 1. Executive summary and proposed R2 completion boundary

R2 — Operational Safety Foundations is intended to establish early operational safeguards for environment/configuration separation, migration governance, backup and recovery, monitoring, incident response, security operations, controlled delivery, performance evidence, and operational documentation. R0 calls for R2 planning alongside R1 and requires operational readiness to be addressed early; production release remains blocked until applicable R2 controls and R10 evidence are verified.

The current repository is a small Next.js App Router and Supabase application with a local Supabase CLI configuration, nine ordered SQL migration files, five SQL regression scripts, Vitest tests, and a generic package script set. This is useful local development infrastructure. It is not evidence of distinct institutional development, test, staging, and production environments, an enabled production backup, a successful restoration, a deployment pipeline, centralized observability, incident ownership, or operational acceptance.

Key current findings:

* `supabase/config.jsonc` describes a local project (`project_id: su-ifms`) and local service ports/configuration. It is not a production deployment manifest. It includes permissive local development settings (for example local auth signup and network-restriction defaults); no hosted environment was inspected and these settings must not be assumed to describe one.
* Source references only `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. These are public browser configuration by naming and usage; no server-only service-role key is referenced by current source. `.env.local` exists but was not opened; its values are unknown and are not reported. `.gitignore` excludes `.env*` but ignore rules do not prove secrets are absent from Git history, build output, deployment settings, or other channels.
* Supabase migrations are timestamp-named and CLI migration support is enabled in local config. There is no checked-in deployment/CI workflow or repository migration command. The Phase 5 final local validation report states migrations were applied manually using `psql`; it explicitly did not demonstrate Supabase migration-ledger tracking. This creates a material reproducibility and drift risk that R2 must close in isolated environments before any release path is considered.
* Phase 5’s Planned Budget migration is a reconstruction from available API/schema/test contracts, not recovered original provenance. Historical isolated SQL tests do not prove hosted database state.
* The app uses `console.error` in server handlers and browser code, but no centralized error-reporting, metrics, tracing, alert-routing, health/readiness endpoint, or operational log retention/access procedure was found in checked-in source/docs.
* No production backup configuration, ownership, restore runbook, or witnessed restore exercise was found. Provider capability, if available, would not prove it is enabled or recoverable.
* `README.md` remains the generic Next.js starter guide. No repository runbooks for environment separation, deployment, recovery, monitoring, incident response, or production operations were found. Reports and test notes are not a maintained operating procedure.
* No CI workflow or checked-in deployment provider configuration was found. The historical production build issue remains unresolved: default Turbopack encountered a worker-port permission failure; an earlier Webpack fallback passed with warnings; the final Phase 5 isolated mission did not rerun the production build.

**Proposed R2 completion boundary:** a reviewed, reproducible, environment-safe and auditable operating model exists for the project’s approved intended deployment; migration application and ledger state are controlled; backup configuration is evidenced and restoration is successfully exercised in an isolated controlled environment against approved recovery objectives; application/database/security monitoring and incident response have defined owners, access, redaction, alerting and exercises; release controls bind deployed artifacts and migrations to reviewed source commits; security/dependency operations and performance validation are evidenced; and maintainers have accurate runbooks. No numerical backup, recovery, retention, availability, performance or incident-response targets may be selected in this plan. Such controls remain blocked until the responsible University/operations authority approves them.

R2 does not implement R1 accounting authorization/invariants. R1 owns accounting controls, accounting authorization and accounting data integrity; R2 owns operational safety foundations and operational readiness. R10 consumes evidence from both. R10 depends on R1 regardless of optional downstream workstreams; R4 evidence must also feed into R10 whenever R4 is included in approved production scope. R2 does not authorize deployment by itself.

## 2. Repository baseline and Git status

### 2.1 Baseline

| Item | Inspected result |
|---|---|
| Working directory | `/home/codespace/su-ifms` |
| Branch | `dev/phase-6-inspection` |
| HEAD | `360642c20714332a710cebe7dad3f9d96754e7ef` (`feat(phase-5): complete audited procurement and planned budget surfaces`) |
| Local Phase 5 branch | `dev/phase-5-procurement-expenses` at the same commit; local tracking ref `origin/dev/phase-5-procurement-expenses` also points there. No fetch was performed. |
| Local main | `main` at `c558328`, tracking local `origin/main`; no claim about live remote state. |
| Initial tracked changes | None reported by `git status --short`. |
| Initial untracked work | Preserved list below. |
| R2 target | Did not exist before this mission. |

Initial `git status --short` contained:

```text
?? docs/agent-reports/local-login-failure-investigation.md
?? docs/agent-reports/local-test-user-setup-guide.md
?? docs/agent-reports/phase-5-final-staged-diff-review.md
?? docs/agent-reports/phase-5-selective-staging-verification.md
?? docs/agent-reports/phase-6-comprehensive-master-plan-and-scope-reconciliation.md
?? docs/agent-reports/phase-6-original-roadmap-and-project-history-reconciliation.md
?? docs/agent-reports/su-ifms-r0-roadmap-authority-and-requirements-baseline.md
?? docs/agent-reports/su-ifms-r1-accounting-controls-and-authorization-closure-master-plan.md
?? docs/agent-reports/su-ifms-revised-master-roadmap-and-development-strategy.md
?? supabase/.temp/
```

No existing user file was modified, staged, discarded or cleaned. `supabase/.temp/` and ignored `.next/` build artifacts were left untouched. `.env.local` was identified by pathname only; it was not read and no environment variables were printed.

### 2.2 Repository structure and tools

* `app/`: App Router pages and API route handlers, including accounting, COA, procurement, exchange-rate and Planned Budget routes.
* `components/`: client-facing panels, forms and workflow components with selected component tests.
* `src/lib/`: Supabase browser/server clients, authorization, validation and ledger/register helpers.
* `supabase/config.jsonc`: local Supabase CLI configuration.
* `supabase/migrations/`: nine SQL migration files with timestamp prefixes from `20261206113100` through `20261210160000`.
* `supabase/tests/`: five SQL regression scripts, primarily Phase 5 audit, B1, procurement and planned-budget controls.
* `docs/agent-reports/`, `docs/implementation-plans/`, `docs/business-specs/`: extensive planning, audit, handover and business-evidence records.
* `package.json`: `dev`, `build`, `start`, `lint`, `test`; no dedicated typecheck, migration, release, deploy, health-check or operations script.
* `vitest.config.mts`: Node test environment and TypeScript path plugin. `next.config.ts` includes app/runtime options but no deployment provider setup.
* Read-only PATH inspection found `node`, `npm`, `git`, and `docker` available; `supabase` CLI and `psql` are not available on PATH in this Codespace. No tool was executed beyond path lookup. The historical Phase 5 validation installed a Supabase CLI outside the repository for that separate run; it does not establish current tooling or an approved future install procedure.

`README.md` is a create-next-app starter and links generically to Vercel deployment docs; it does not specify a project deployment. No `.github/workflows`, GitLab/CircleCI/Buildkite workflow, Dockerfile, Compose file, `vercel.json`, Netlify, Fly, Render or other checked-in provider release definition was found in tracked files. No repository CI configuration was found. This means deployment and CI are **not evidenced here**, not proof that no external dashboard or organization-level automation exists.

`AGENTS.md` contains a Next.js instruction for code-writing sessions; R2 is planning-only and no code was written. No additional repository-root operational instruction was present.

## 3. Documents and historical records inspected

### 3.1 Governance and roadmap baseline

* `docs/agent-reports/su-ifms-r0-roadmap-authority-and-requirements-baseline.md` — owner-approved working roadmap/status, OPS-01/02 Appendix B evidence, R2 and R10 boundaries, institutional authority and known Phase 5 limitations.
* `docs/agent-reports/su-ifms-revised-master-roadmap-and-development-strategy.md` — R0–R10 direction and cross-module sequence.
* `docs/agent-reports/su-ifms-r1-accounting-controls-and-authorization-closure-master-plan.md` — R1/R2 responsibility split and R1 operational coordination evidence requirements. R1 implementation is not authorized or represented as complete.
* `docs/agent-reports/phase-6-original-roadmap-and-project-history-reconciliation.md` — five-phase advisory original roadmap and limitations of original source access.

### 3.2 Phase 5 and security records

Inspected required Phase 5 records:

* `phase-5-final-scope-reconciliation-and-implementation-plan.md`
* `phase-5-safe-scope-implementation-report.md`
* `phase-5-final-independent-scope-closure-audit.md`
* `phase-5-final-isolated-database-validation-report.md`
* `phase-5-planned-budget-migration-reconstruction-report.md`

Also inspected or inventoried relevant security and operational-readiness records under `docs/agent-reports/`, including:

* `audit-logs-privilege-remediation-plan.md`
* `audit-logs-privilege-hardening-implementation.md`
* `audit-implementation-independent-review.md`
* Phase 5 build, migration mismatch, current repository, status, and local database validation reports.

The complete original `SU-IFMS_Comprehensive_Project_Report.docx` is not present in the checkout and was not directly accessed. The Phase 6 reconciliation explicitly records that it did not receive the DOCX; earlier owner-supplied excerpts and section summaries are preserved there. Consequently, this report does not invent exact original Section 13/14 wording. It uses R0’s OPS-01/02 traceability, R0/R1/roadmap records, and the owner-provided R2 scope in this mission. Original operational-readiness/testing recommendations remain proposals unless separately approved.

### 3.3 Evidence labels

* **Current source fact:** directly inspected tracked source/config/migration/test/document.
* **Historical report claim:** recorded by a prior report; not rerun or independently re-created in this mission.
* **Static configuration evidence:** intended local or build-time behavior only; not proof of effective remote configuration.
* **Institutional decision:** approved evidence not found; marked unresolved.
* **Technical recommendation:** proposed engineering safeguard; not a University rule.
* **Unverified:** insufficient repository and authorized environment evidence.

## 4. Current operational architecture

```mermaid
flowchart LR
  Dev[Developer / Codespace] --> App[Next.js App Router]
  App --> Supa[Supabase SSR / JS clients]
  Supa --> DB[(Postgres via Supabase Data API)]
  DB --> Mig[Timestamped SQL migrations]
  Tests[Vitest + SQL scripts] -. manual/local execution .-> Dev
  CI[CI / release pipeline] -. not found in repository .-> App
  Backup[Backup / restore operations] -. no repository evidence .-> DB
  Monitor[Centralized monitoring / alerting] -. no repository evidence .-> App
```

Current app architecture: Next.js 16.4.6, React 19.3, TypeScript 5, Supabase SSR/JS, Tailwind 4 and Vitest. Application routes use Supabase clients initialized from `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY` in `proxy.ts`, `src/lib/supabase-server.ts`, and `src/lib/supabase-client.ts`/`supabase.ts`. Those public settings are available to client-side code by design; their values were not printed. Server-side business access uses request/session-bound Supabase clients in inspected routes. No service-role env reference was found in current source search.

Supabase local config declares project ID `su-ifms`, API port 54321, database port 54322, shadow port 54320, Studio 54323, local auth site URL `127.0.0.1:3000`, migrations enabled, seed disabled, storage enabled, and local database major version 17. Network restrictions are disabled in the checked-in *local config* with all IPv4/IPv6 CIDRs shown as allowed defaults. Local auth configuration enables signup, disables email confirmation, and specifies a minimum password length of 6. These are configuration values in a local development file; they are not evidence of hosted configuration and must not be copied as production policy. No remote project identifiers or production environment separation were evidenced.

No object storage bucket is configured in the inspected local config. Database backup evidence does not cover uploaded files or other storage systems; no application attachment workflow was found in current feature surfaces, but R2 must clarify system data scope before recovery acceptance.

## 5. Environment and secret-management assessment

### Findings

1. Only one local Supabase project configuration is checked in. No distinct dev/test/staging/prod project names, URL mapping, target-guard script, deployment environment declarations or environment-specific config schemas were found.
2. The two referenced variables are `NEXT_PUBLIC_SUPABASE_URL` and `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. They are intentionally public/publishable, not privileged secrets. No service-role/admin credential is referenced in tracked app code found by the safe variable-name scan.
3. `proxy.ts` and server client use non-null assertions for public config; `src/lib/supabase.ts` checks presence but no shared strict URL/environment validation or fail-closed environment identity is evident. Missing or incorrect runtime config may fail during request/client initialization.
4. `.gitignore` ignores `.env*`; `.env.local` exists in the workspace and was not read. Ignore status is not a secret-scanning control, and no secret scanning configuration or CI was found. No claim is made about its values or Git history contents.
5. No server-only secret handling, key rotation procedure, secret manager, deployment setting inventory, build-time/runtime config policy, or no-secret build artifact verification is documented.
6. Supabase local config contains local convenience settings that would be unsafe to treat as production settings without review. No evidence shows any production environment exists.
7. The local `supabase/.temp/` artifacts are untracked and preserved. They are not evidence of a production project or migration state. No CLI command was run.

### R2 requirement ENV — Environment separation and configuration safety

Define approved environment inventory and ownership; separate credentials, databases and deployments; validate required public settings and server-only secrets without exposing values; identify target environment at operational approval points; prevent destructive operations against non-local targets in test tooling; establish build-vs-runtime configuration contract; document local developer setup; and provide tests that build artifacts contain no privileged secrets. Production/staging existence is unknown. Environment list/hosting is blocked by institutional decisions.

## 6. Database migration governance assessment

### Current evidence

* Nine SQL files use timestamped migration names in `supabase/migrations/` and are ordered lexically by timestamp.
* `supabase/config.jsonc` enables migrations, configures local Supabase/Postgres version and disables seeds. No `[db.seed]` data file or schema snapshot was found.
* No npm script wraps `supabase db reset`, `migration up`, `db push`, `psql`, or migration validation. No documented migration operator workflow, migration review checklist, deployment gate, rollback protocol, or ledger reconciliation procedure was found in a maintained project README/runbook.
* Five SQL scripts under `supabase/tests/` document execution against local disposable Supabase and commonly use transactions/rollback. They are manually invoked SQL regression artifacts, not a CI-integrated migration validation suite by repository evidence.
* Phase 5 final isolated validation report states it applied all nine migrations by timestamp/dependency order with manual `psql`, not via Supabase migration tracking. It explicitly says migration-ledger entries were not demonstrated. The run was reported against a newly created isolated local project; this R2 mission did not reproduce it.
* `20261210160000_phase_5_budget_planned_read_support.sql` is reconstructed, not recovered from original provenance. Reconstruction report says it was derived from current app/API/schema/test contracts. Reported local application and SQL test success validate that reconstructed artifact in the described historical local setup only.
* Historical validation reports indicate migration contents were applied and SQL regressions passed with rollback. Those results do not show a current local database, hosted schema, migration ledger, backup or production state.
* Git history includes a baseline and successive Phase 5 SQL commits; migration files are currently all present in branch history. No destructive migration specifically documented as such was identified in the current set, but absence of a runbook and upgrade rehearsal remains a risk.

### R2 requirement MIG — Reproducible and governed migrations

Define an authoritative migration tool and workflow that keeps file history and Supabase migration ledger consistent; safely reconcile any environment with manual-psql history; demonstrate both clean install and supported upgrade; run SQL tests and schema/ACL assertions in an isolated database; require peer review and deployment approval; classify destructive changes and require backup/forward-repair plans; provide failure handling, forward repair and documented recovery; and prevent accidental remote/production targeting by default. Never edit historical migrations to make ledger appear consistent. Resolve drift through documented, reviewed reconciliation based on evidence.

Migration policy specifics (who approves, who executes, maintenance timing) depend on institutional ownership and deployment decisions; technical local testing and migration manifest work can proceed before those choices.

## 7. Backup and recovery assessment

### Evidence distinction

| Evidence layer | Repository finding | Conclusion |
|---|---|---|
| Backup product/provider capability | Supabase is used; no provider console or subscribed plan inspected. | **Unverified.** A provider feature is not configuration evidence. |
| Enabled backup configuration | No backup setting, provider-export config, scheduled job, backup destination or infrastructure-as-code found. | **Missing/unverified.** |
| Ownership and objectives | No approved operator, backup frequency, retention, encryption, off-site/storage policy, RPO or RTO. | **UNRESOLVED — institutional confirmation required.** |
| Procedure | No database/storage backup or restore runbook in repository. | **Missing.** |
| Tested restoration | No restore exercise report or evidence identifying target environment/date/result found. | **Missing.** |
| Application compatibility | No documented migration/schema compatibility checks after restore. | **Missing.** |
| File/object recovery | No configured app storage bucket or evidence of an app file workflow in current code; infrastructure storage scope remains unknown. | **Unverified; decide whether system-of-record files exist outside this repo.** |

R0 identifies OPS-01 (“Back up production data and test restoration”) as unverified, with backup schedule, retention, RPO/RTO and recovery policy unresolved. The original Appendix C recovery criterion requires a documented backup restored in a controlled test environment; this is not satisfied by static config, a provider feature, or SQL test rollback.

### R2 requirement REC — Approved backup and recovery capability

Inventory data and dependencies; identify approved environment and infrastructure owner; obtain recovery objectives; verify provider backup configuration directly only under later explicit authorization; implement protections, encryption and retention per approved policy; document database and relevant storage recovery; restore into isolated environment; validate row counts/schema/constraints, migration state and application compatibility; record timing and integrity results against approved objectives; conduct independent review and schedule future drills per approved operating policy. No values or service owners are invented here.

Until decisions and evidence exist, production data operations and release must remain blocked; R2 can prepare a provider-neutral runbook template, test datasets, integrity checks and safe isolated restore plan, but cannot claim enabled backups or recovery readiness.

## 8. Monitoring, logging and alerting assessment

### Current evidence

* App code has `console.error` calls in API handlers and some browser components. No structured logging contract, centralized collector, error-reporting SDK, tracing/metrics service, alert destination, uptime probe or operational dashboard is configured in tracked files.
* No health/readiness endpoint was found in `app/api/`; no database availability health probe or deployment health check is configured in repository.
* `audit_logs` and accounting triggers record transactional business data, actor and before/after values for covered accounting changes. Phase 5 hardens client write privileges and adds minimal supplier/PO creation events. These are business audit records, not infrastructure/application health telemetry, failed-authentication monitoring, alerting, or incident workflow.
* Some route logs include caught error objects while other routes log generic messages. No redaction policy or log viewer/access/retention/review process exists in docs. Current data exposure in actual runtime logs is **unverified**.
* Supabase config enables local services such as Studio, Auth, Storage and Realtime; this is local setup, not monitoring or hosted health evidence.
* No mechanism was found for monitoring migration failures, backup job failures, restore results, dependency vulnerabilities or security events.

### R2 requirement MON — Operational observability and response signals

Define minimal operational event taxonomy; safely capture exceptions, availability, database/service health, auth/security failures and deployment/migration/backup outcomes; redact secrets and unnecessary financial/identity data; restrict log access; establish alert route and escalation; define log review/retention after approval; provide health/readiness semantics and synthetic monitoring only where approved; test alert delivery and fail-safe behavior. Select no vendor or subscription without owner/institutional approval.

## 9. Incident response and operational ownership

No checked-in incident response, outage, credential exposure, unauthorized access, data corruption/deletion, deployment failure, migration failure, backup/restore failure, data-integrity incident, escalation, evidence-preservation or post-incident review procedure was found. No named operational owner or contact is inferred. R0 `INST-OPS-02` calls out hosting/environment owner, incident response, monitoring/retention, release authority, security review and performance targets as unresolved operating-model decisions.

### R2 requirement IR — Incident response and accountable ownership

Define incident categories, triage/containment/evidence preservation, credential revoke/rotate, service isolation, data recovery, reporting/escalation, communication, remediation, post-incident review and incident evidence retention; assign accountable institutional functions through approval; run tabletop exercises for material scenarios; ensure contact information is maintained outside source control where appropriate. No personnel, office, response deadline or notification obligation may be invented.

Without approved owner/escalation channels, a technical runbook cannot be operationally accepted. Restrict production credentials and release activity until there is an accountable response path.

## 10. Deployment and release safety assessment

### Current evidence

* No CI workflow or deployment provider configuration is tracked. `README.md` offers only generic Next.js/Vercel links.
* Package commands provide local dev/build/start/lint/test only; no enforced pre-release sequence, migration command, release manifest, approval gate or rollback runbook is present.
* No checked-in environment-per-deployment inventory, release artifact provenance/signature, source commit-to-deployed-version endpoint, migration manifest, deployment audit or production preflight appears in repository.
* No deployment was performed and no remote deployment or provider dashboard was accessed. Whether an external deployment exists is **unverified**.
* Historical build evidence: prior default Turbopack build encountered worker-port permission failure; a Webpack fallback reportedly passed earlier with warnings; the final Phase 5 isolated database mission did not rerun production build. No current build was run here.
* No explicit build/typecheck CI result applies to current checkout beyond prior reports. Git history includes application/documentation commits but no evidence of a controlled release record.

### R2 requirement REL — Controlled, traceable delivery

After environment and ownership decisions, define protected branch/review requirements, CI required checks, immutable artifact/source commit association, build reproducibility, environment-scoped config/secrets, migration preflight and ordered execution, explicit approver, deploy authorization, smoke/health checks, post-deploy verification, rollback or forward recovery, and release evidence retention. Keep database migration and application release coupled through a reviewed compatibility plan. Ensure an unreviewed branch or unchecked commit cannot reach production. Avoid automatic deployment until the approval and policy gate is approved.

The default build issue is a technical blocker to a verified release path and must be resolved or supported build alternative documented and independently reviewed. Do not silently treat historical Webpack pass as resolution.

## 11. Security operations and access hygiene assessment

### Current evidence

* App clients use public Supabase URL and publishable key; no service-role key reference found in tracked source scan. `.env.local` was not read; no credential values are disclosed.
* Supabase Auth is used with session cookies; current repository source is not an operational account lifecycle or periodic access review procedure.
* R1 plan reports static privilege concerns in the baseline authorization tables and requires effective grants/RLS and actual-role validation. R2 must supply isolated, secret-safe environments and independent security-review process; it must not duplicate or claim completion of R1 authorization changes.
* No credential inventory, rotation schedule/runbook, privileged admin access procedure, key revocation process, security review cadence, vulnerability disclosure/patch process, vulnerability scanning automation, dependency update automation, SBOM, or security incident log was found in tracked config/docs.
* `package-lock.json` is present and dependency versions are pinned/resolved there. This alone does not establish ongoing vulnerability review. No `npm audit`/scanner execution occurred in this mission.
* `.gitignore` excludes env files, but no secret scanning workflow was found. Git history inspection did not include a secret scan; absence of a source reference is not proof that historic secrets were never committed.
* `audit_logs` stores transactional accounting/business events and has append-only controls; it is not a security monitoring mechanism or operational review schedule.

### R2 requirement SEC — Security operations

Define credential classes/owners, safe local secret provisioning, least-privilege admin access, access grant/revoke and periodic review, rotation and exposure response, dependency vulnerability intake and patch review, secure database administration, environment isolation, security review checklist and evidence retention. Include secret scanning of current source and history only via an approved safe process that does not print matched values. Any discovered secret must be handled as a security incident, not reproduced in a report.

Key rotation schedules, personnel, admin delegation, review frequency, vulnerability response timelines, data classification, and incident escalation require institutional/operational approval. Technical scanning and documentation templates can be prepared without selecting those values.

## 12. Performance and capacity assessment

### Evidence

* Supabase local config sets Data API `max_rows` to 1000, database version 17 and local pooler disabled; default local resource sizing is not production capacity evidence.
* Several app routes use limits or pagination (e.g. GL pages journal entries in 500-row batches; COA listing caps at 500). No database performance benchmark, query plan artifact, load test, soak test, capacity model, production telemetry, connection-pool budget or SLO exists in repository docs.
* Baseline migration includes database indexes; no index usage/performance analysis against representative data exists in this repository evidence. No current DB was queried.
* Historical test results concern correctness, not performance or availability. The Turbopack worker-port failure is a build environment limitation, not a workload benchmark.

### R2 requirement PERF — Measured capacity and reliability evidence

Inventory critical app/database operations and data growth assumptions; review indexes/queries and page/resource limits; define representative synthetic load/volume tests; measure application latency, DB connection use, errors and resource behavior in isolated approved test environment; document bottlenecks and remediation; define capacity monitoring and operational trigger thresholds only after owner approves targets. Do not invent numeric thresholds or claim capacity from current small local fixtures.

## 13. Operational documentation assessment

`README.md` contains boilerplate Next.js onboarding and generic Vercel links. `package.json` exposes commands but no project-specific setup or operating instructions. `supabase/config.jsonc` documents local Supabase configuration in comments but not a complete clean setup/validation/migration-ledger procedure. `docs/agent-reports/` contains extensive historical plans and test reports, including Phase 5 validation and R0/R1 plans; these are evidence and governance artifacts, not live recovery/deployment runbooks. No separate operations handbook or maintained docs for staging/production, backup/restore, monitoring, incident handling, deployment, privileged access, vulnerability response, maintenance, or troubleshooting was found.

Documentation must distinguish verified local instructions from approved hosted procedures, name responsibilities only when approved, use placeholders for external contacts, include safe/unsafe command warnings, and require a tested review cadence. The Phase 5 business decisions and procurement evidence requests do not authorize R2 operation policies.

## 14. Complete R2 requirements traceability register

IDs below are this plan’s traceability labels, not historical Appendix B identifiers or University policy. They decompose R0’s approved R2 purpose (environment/migration/recovery/security/monitoring) and owner-provided R2 mission scope into separately verifiable capabilities. Original project material’s operational-readiness, testing, governance and risk recommendations are historical proposals; source excerpts are summarized in R0 and `phase-6-original-roadmap-and-project-history-reconciliation.md`, whose author did not directly inspect the original DOCX. They are not asserted to be formally approved requirements.

Status terms: **missing** means no implementation artifact found; **unverified** means potential external/provider state cannot be inspected; **partial** means a local technical foundation exists but the operational control is incomplete; **policy-blocked** means technical work can be prepared but safe acceptance depends on an institutional decision.

| ID / requirement | Source | Current evidence and status | Required work and likely areas | Dependencies / decisions | Risks | Required verification and acceptance evidence | Independent of unresolved decisions? |
|---|---|---|---|---|---|---|---|
| **R2-ENV-01 Environment separation:** establish explicitly isolated development, test, staging and production environments as approved. | R0 §4 R2/§9; R0 `INST-OPS-02`; owner R2 A; original report Section 5/14 summaries (proposal). | One local Supabase config only; no production/staging declarations. **Missing locally; external state unverified.** | Approved environment inventory, separate project identities/credentials, safe target guards, data flow and setup docs; app/env deployment settings. | Hosting and approved environment decisions. | Wrong-project access, data leakage or accidental production writes. | Static mapping plus provider evidence under authorization; synthetic test proves local command refuses non-local targets absent explicit release context. | **No** for institutional environment inventory; local safe tooling can proceed. |
| **R2-ENV-02 Configuration and secret safety:** validate config at the right build/runtime boundary and keep privileged secrets server-side. | R0 §4/§8 and `INST-OPS-02`; owner R2 A; original Section 5/7/14 summaries (proposal). | Two public Supabase variables; non-null assertions; `.env*` ignored; `.env.local` uninspected; no secret scanner. **Partial.** | Config schema/presence validation, public/server separation, secret manager interface once chosen, leak scanning and build artifact checks; `proxy.ts`, `src/lib/supabase-*`, docs/CI. | Environment and hosting decisions; no values may be invented or disclosed. | Secret disclosure, misrouted build or fail-open config. | Missing/malformed config fails safely; source/history and build secret scan without value output; browser bundle contains only approved public values. | **Technical prep yes; provider secret handling policy requires decision.** |
| **R2-MIG-01 Migration ordering and reproducibility:** clean install and upgrade apply a defined migration set in order. | R0 §3/§4; R2 intended; Phase 5 migration reports; original Section 14 recommendation summary. | Nine timestamped SQL files; CLI local migration enabled; no seed; historical manual `psql`. **Partial.** | Establish authoritative CLI-based flow, migration manifest, clean/upgrade rehearsal, no historical file rewriting; `supabase/config.jsonc`, migrations, docs/scripts/tests. | R2 isolated environment; approval of operator workflow. | Missing or duplicate schema, drift, data loss. | Fresh database and supported prior-schema upgrade produce identical expected schema and migration list in disposable local projects. | **Yes** for local reproducibility design. |
| **R2-MIG-02 Migration ledger integrity and drift reconciliation:** ensure ledger reflects applied migration history. | R0 Phase 5 limitation; R2 migration governance; Phase 5 final isolated report §4/§8. | Historical manual `psql` did not demonstrate ledger tracking. Current hosted/local ledger not queried. **Unverified; historical risk known.** | Inventory each authorized target later; define non-destructive ledger reconciliation protocol and evidence; never mark a migration applied without checking actual schema/evidence; document drift resolution. | Explicit authorized access to each non-production/production project; owner/institutional approval. | False ledger, skip/replay of DDL, destructive remediation. | Isolated rehearsal of drift cases; later authorized environment catalog+ledger comparison with signed evidence; no production change under this plan. | **No** for real existing environment state; protocol can be planned. |
| **R2-MIG-03 Migration review/failure/recovery:** review migration impact, destructive operations, failure handling and forward repair. | R0 §8, `INST-OPS-02`; original Section 11/14 proposal summaries. | No CI/review checklist or rollback/forward-repair runbook. Migrations are tracked SQL. **Missing.** | Review template, compatibility and lock/transaction review, data backup gate, destructive classification, forward-fix/restore choices; per-migration evidence. | Release authority, data owner and maintenance procedure. | Irreversible data loss, downtime, partial deployment. | Simulate failing migration in isolated DB; show no unsafe half-state or execute documented forward-repair/restore; peer-reviewed migration record. | **Partially.** Technical checklist yes; production approval and recovery policy no. |
| **R2-BKP-01 Backup enablement and protection:** configure approved backup coverage for production data. | R0 Appendix B OPS-01 and §8 `INST-OPS-01`; owner R2 C; original Sections 4/14 proposal summaries. | No provider settings, job, destination, frequency, encryption or ownership evidence. **Missing/unverified.** | Determine database and storage scope; verify configured backups, encryption/access protection and failures; evidence settings in approved provider environment. | Hosting/provider, owner, schedule/retention/encryption decisions. | Silent absence/inaccessible backup; exposure of backup. | Provider configuration evidence and controlled access test under authorization; alert on failure. | **No.** Technical design can proceed; enablement waits for approval/ownership. |
| **R2-BKP-02 Restore procedure and tested recovery:** restore a documented backup in controlled environment and validate application/migration compatibility. | R0 Appendix C recovery criterion / OPS-01; owner R2 C; original Section 14 proposal summary. | No runbook or restore report. **Missing.** | Database and relevant object-storage restore; integrity checks; migration ledger/app compatibility; record source/target/date/duration/outcome; drill and independent review. | `R2-BKP-01`, approved RPO/RTO, data access, recovery owner and environment. | Data loss, invalid restored ledger, unsafe overwrite of production. | Isolated restoration from approved backup, integrity and app smoke checks, measured result against approved objectives, no production overwrite. | **No.** Objective/authority gate required. |
| **R2-MON-01 Application and database health/error monitoring:** detect service failures and operational degradation. | R0 OPS-02; original Sections 3/11/13/14 summary (proposal); owner R2 D. | `console.error` only; no central collector, metrics, health/readiness route or DB probe. **Missing.** | Approved service signals, structured and redacted logs, health semantics, database availability, failed migrations/backups, deployment and security signals. | Monitoring service/hosting, access, event policy and availability goals. | Outages unobserved; logs leak information. | Inject known synthetic error/health failure in test; verify collection, redaction, alert and no sensitive leakage. | **No** for final service/alert; neutral design/test harness can proceed. |
| **R2-MON-02 Security events, audit distinction and log governance:** operationally review authentication/security events with protected access and approved retention. | R0 OPS-02 and `INST-AUD-01`, `INST-OPS-02`; R1 plan §§11/19; original Section 7/11 proposal summary. | Business audit rows and console logs exist; no centralized security monitoring/access/retention. **Partial for business audit; missing operational monitoring.** | Define separate operational event taxonomy; role-based log access, redaction, retention and review process; correlate security incidents without turning R1 audit into observability. | R1 event evidence; audit/data classification, retention and access decisions. | Confusing audit with monitoring; unauthorized access to logs; excessive PII. | Access tests, redaction tests, retention enforcement evidence after approval, alert/review tabletop. | **No** for policy/access/retention; taxonomy proposal can proceed. |
| **R2-IR-01 Incident response and operational ownership:** approved procedures and owners for security, outage, data, migration and recovery incidents. | R0 `INST-OPS-02`, risk/governance §8; owner R2 E; original Sections 11/14 proposal summaries. | No procedures, named owners or escalation channels. **Missing/policy-blocked.** | Procedures for credentials, unauthorized access, corruption/deletion, outage, failed deploy/migration/backup/restore, integrity issue; evidence and post-incident review. | Institutional owners, notification/escalation, records policy. | No timely response or authority to contain/restore; unauthorized disclosure. | Tabletop exercises with approved participants; incident records/runbooks; corrective actions tracked. | **No.** Procedure skeleton can be prepared but not accepted operationally. |
| **R2-REL-01 Build and release pipeline:** require reviewed, repeatable checks before a release artifact can be promoted. | R0 R2/R10; owner R2 F; original Sections 13/14 proposal summaries. | No CI workflows; package scripts local only; build has known historical blocker. **Missing/unverified.** | CI required tests/lint/type/build/migration checks; branch review; artifact provenance and promotion; address build toolchain issue. | Approved Git host/release process, environments, gate authority. | Unreviewed/broken artifact deployed; local-only behavior. | Exercise pipeline on synthetic commit; required checks block release on failure; artifact ties to commit and dependency lock. | **No** for institutional release approvals; technical pipeline preparation possible. |
| **R2-REL-02 Deployment and migration controls:** controlled preflight, migration order, approval, smoke test, recovery/rollback/forward fix and evidence. | R0 G5/`INST-OPS-02`; owner R2 F; original Section 14 recommendation summary. | No project deployment procedure, configured target or audit trail. **Missing; external provider state unverified.** | Safe preflight, target confirmation, artifact/commit+migration IDs, approvals, migration plan, health check, post-deploy verification, recovery procedure. | Hosting/environment, operator and release authority, maintenance rules. | Production data/schema change without authorization or recoverability. | Non-production deployment exercise, fail/recovery exercise, release manifest and approval record; no production deployment in R2 planning. | **No** until authority and hosting model approved. |
| **R2-SEC-01 Credential lifecycle and privileged access hygiene:** govern issuance, storage, rotation, revoke and administrative access. | R0 `INST-OPS-02`; owner R2 G; original Section 7/14 summaries (proposal). | Public keys only referenced in source; no rotation/admin policy. `.env.local` unopened. **Missing/unverified.** | Credential inventory without values, approved storage, least privilege, rotation/revocation, admin access logs, emergency response. | Hosting, identity and institutional operators. | Credential persistence or privilege misuse. | Synthetic credential lifecycle tabletop; scanner confirms no secrets in repo/artifacts; approved access review record. | **No** for institutional ownership/frequency; technical leak checks yes. |
| **R2-SEC-02 Dependency and vulnerability operations:** detect and respond to vulnerable dependencies and application security findings. | Original Sections 7/11/13 recommendations summarized in source reconciliation; owner R2 G. | Lockfile exists; no scanner/automation or patch policy found. **Missing.** | Automated/manual dependency review, severity triage, update/test process, vulnerability response and evidence. | Choose acceptable advisory sources, patch responsibility and response expectations. | Exposed vulnerable component, unsafe updates. | Controlled scanner report, documented triage and remediation rehearsal in non-production; no upgrades in this planning mission. | **Technical scan design yes; response SLA/ownership requires approval.** |
| **R2-PERF-01 Capacity and performance readiness:** measure key app/database behavior using representative synthetic workload. | R0 R2 (performance checks); original Sections 11/13 proposal summaries; owner R2 H. | No benchmark/load test/targets/resource monitoring; local max_rows config only. **Missing.** | Data volume assumptions, query/index review, load/soak/resource measurement, capacity dashboard and remediation. | Owner/institution defines service expectations and data volume; hosting limits. | Degradation or outage at actual load; arbitrary target. | Repeatable isolated benchmark and report; compare only against approved acceptance thresholds. | **No** for pass/fail targets; test harness prep can proceed. |
| **R2-DOC-01 Operational documentation:** accurate setup, migration, deploy, recovery, monitoring, incident, access and maintenance runbooks. | R0 R2 and R10; owner R2 I; original Section 14 proposal summary. | Starter README and config comments; agent reports only; no operations manual. **Missing/partial local setup.** | Maintained docs with tested steps, ownership placeholders resolved, versioning, safe command warnings and review process. | Decisions and actual implemented controls. | Operators follow stale/unsupported instructions. | Fresh maintainer walkthrough; runbook steps executed in disposable environment; docs-to-config consistency review. | **Some developer docs yes; approved operations docs no.** |
| **R2-COORD-01 R1 coordination:** provide R1 with isolated, secret-safe migration/security evidence and receive R1 accounting control evidence. | R0 sequence; approved R1 plan §§3/18/19; owner R2 §6. | R1 report calls for isolated database, migration chain/ledger, ACL/RLS and security evidence; no R1 implementation authorized. **Planning requirement; not yet delivered.** | Agree joint test environment contract, evidence format, ownership of audit vs ops events, recovery/migration scenarios, track R1 known limitations. | Separate plan approvals; R1 decisions and implementation outcomes later. | Confused ownership; duplicate tests or false claim R1 done. | Joint R1/R2 dependency review and evidence inventory; R1 implementation evidence only when actually produced. | **Yes** as coordination planning. |
| **R2-R10-01 Release gate evidence:** produce operational evidence and unresolved risk disposition consumed by final R10 gate. | R0 §§4/8/G5; revised roadmap; owner R2 §11. | R10 not started; no operational evidence. **Outstanding by design.** | Environment, migration, recovery, monitoring, incident, security, release, performance and docs package; approval records; limitations. | R1 always; R4 whenever included in approved production scope; other included approved workstreams; R2 decisions. | Release with untested operations or missing authority. | R10 independent integrated review; evidence meets approved criteria; separate deployment authorization. | **No** for final production acceptance; evidence framework can be designed. |

## 15. Institutional decision register

All decisions below are **UNRESOLVED — institutional confirmation required**, unless and until an approved source/authority is recorded. Responsible owner remains unknown where repository documents provide no verified designation.

| ID | Decision needed | Why it matters / blocked R2 requirements | Safe preparation before decision | Must remain disabled/restricted | Approval evidence; responsible owner |
|---|---|---|---|---|---|
| **R2-D01 Hosting and production infrastructure** | Does production exist or will it be pursued; approved host, region, database service, storage, identity integration and system owner? | ENV, BKP, MON, REL, SEC. | Provider-neutral environment and threat model; local test tooling. | No production connectivity, deployment or configuration changes. | Written approved architecture and named accountable function; owner unknown. |
| **R2-D02 Environment inventory** | Which environments are approved, what data may exist in each, and how are they separated? | ENV-01/02, MIG, BKP, REL, PERF. | Draft environment inventory with unknowns; synthetic fixtures. | Do not create or access environments. | Approved environment/data classification matrix; owner unknown. |
| **R2-D03 Operations/DB ownership** | Who provisions, administers, monitors and supports app/database/storage and grants privileged access? | MIG, BKP, MON, IR, REL, SEC. | Role-neutral responsibility model. | No administrative account provisioning or access. | Approved responsibility/RACI record; owner unknown. |
| **R2-D04 Backup/recovery policy** | Required data coverage, backup frequency, retention, encryption, storage/region, restore test cadence, RPO/RTO and continuity responsibility? | BKP-01/02, MIG-03, R10. | Identify data objects/dependencies; draft controlled drill plan. | No backup schedule, target, retention or recovery claim. | Approved policy and objectives with accountable owner; owner unknown. |
| **R2-D05 Recovery execution authority** | Who may request, authorize and execute a restore; how is restored data validated and production cutover approved? | BKP-02, IR-01, REL-02, R10. | Isolated restoration exercise design. | No production restore or overwrite. | Approved recovery procedure and authorization matrix; owner unknown. |
| **R2-D06 Monitoring/logging** | Which events are collected, who may access them, where are they stored, how long retained, who reviews/alerts, and what redaction/data classification applies? | MON-01/02, SEC, IR, R10. | Taxonomy, vendor-neutral interface, synthetic tests. | Do not select a service, transmit data or set retention. | Approved event/access/retention/alert policy; owner unknown. |
| **R2-D07 Incident response authority** | Which function coordinates security, outage, privacy, data integrity, migration and recovery incidents; who must be notified and how? | IR-01, SEC, BKP, MON, REL, R10. | Scenario/runbook templates without names or response times. | No invented contact, legal reporting deadline or escalation SLA. | Approved incident policy, participants and escalation tree; owner unknown. |
| **R2-D08 Release/deployment authority** | Who approves releases and migrations, what review/separation is required, and which environments/deployment windows are authorized? | REL-01/02, MIG-03, R10. | Build pipeline and release manifest design. | No production deploy, remote setting or automatic promotion. | Approved release/delegation policy and evidence retention; owner unknown. |
| **R2-D09 Security review and access hygiene** | Which security review is required and how are admin access, credential rotation, revocation, audit and vulnerability response governed? | SEC-01/02, MON-02, REL, R10. | Threat model/checklist, safe secret scan methodology. | No real credentials or staff-role assumptions. | Approved security/access procedure and accountable owner; owner unknown. |
| **R2-D10 Performance/availability expectations** | What workload, availability, maintenance, latency/capacity and failure objectives should tests meet? | PERF-01, MON, REL, R10. | Workload model and neutral benchmark harness. | No invented numeric SLO/threshold or production capacity claim. | Approved measurable acceptance targets and workload assumptions; owner unknown. |
| **R2-D11 Data classification and storage scope** | Which financial/identity/operational data and file/object stores are production records, and what confidentiality/integrity handling applies? | ENV, BKP, MON, SEC, IR. | Inventory current schema/data classes without real data. | No unapproved copies or synthetic data that resembles personal data. | Approved classification and system-of-record/data inventory; owner unknown. |
| **R2-D12 UAT and operational acceptance** | Who has authority to accept operations, recovery, security and release criteria? | R10 and all R2 acceptance. | Evidence templates and synthetic exercises. | Automated test result is not institutional acceptance. | Signed acceptance record from authorized function; owner unknown. |

R0 already identifies `INST-OPS-01` (recovery objectives) and `INST-OPS-02` (operations/security, hosting, incident response, monitoring, release authority and performance targets). These identifiers remain authoritative and are mapped to the expanded R2-D register; the detailed questions above do not imply new policy approval.

## 16. R1/R2 responsibility and dependency matrix

| Topic | R1 owns | R2 owns | Joint evidence / R10 use |
|---|---|---|---|
| Accounting permissions and actions | Accounting action-role matrix, accounting route/RLS/ACL closure, authorization behavior. | Safe test environment, credential hygiene, security-review process and operational access control. | R1 actual-role and effective ACL/RLS evidence produced in isolated R2-governed environment. |
| Accounting schema and invariants | COA, journal, period, audit and GL data integrity. | Migration workflow, ledger reconciliation, environment safety, backup/recovery process. | Reproducible migration chain and integration security evidence; R1 outcomes cannot be assumed from R2 setup. |
| Audit and monitoring | R1 accounting event completeness, actor/time and before/after under approved policy. | Operational exceptions, auth/security events, health, alerts, log access/redaction/retention operations. | Distinct data paths, access policies and evidence; business audit table alone is insufficient monitoring. |
| Testing | Accounting unit/API/database/concurrency and ledger reconciliation cases. | CI, clean database provisioning, secrets-safe test execution, operational/restore/deploy/security exercises. | Regression and evidence matrix; no hosted access absent separate authorization. |
| Release | R1 requirement-level completion evidence. | Environment/migration/recovery/monitoring/security/deployment operational evidence. | R10 depends on R1 always, R4 when included in approved production scope, all other in-scope workstreams, applicable R2 controls and separate deployment authorization. |

R1 plan is a planning baseline only; R1 implementation remains unauthorized until its own plan is explicitly approved. R2 must not duplicate accounting policy or claim R1 complete. Work may be coordinated in isolated synthetic environments once separate implementation approvals exist.

## 17. Dependency-ordered implementation work packages

All items below are proposed future work. Decisions can block final configuration or operational acceptance. Implement only after this R2 plan is reviewed and approved and relevant decision owners authorize the applicable slice.

### WP0 — R2 governance, environment inventory and evidence baseline

* **Objective/scope:** confirm R2 acceptance boundary, reconcile requirements and decisions, classify evidence, identify environments/systems/data classes and responsibility boundaries without assuming they exist.
* **Likely areas:** `docs/agent-reports/`, new maintained operations docs, `docs/business-specs/` decision records; no app code required.
* **Dependencies/decisions:** owner approves R2 plan; D01–D03, D11. Owner can approve technical plan; University/operations authority approves environments and ownership.
* **Tests/acceptance:** traceability audit, documentation review; no external system access. Accepted only when every system/environment is either verified or explicitly unresolved and owner approves disposition.
* **Risk/safeguard:** do not turn placeholders into environment claims; keep production identifiers and contacts out of public code.
* **Evidence/rollback:** approved environment inventory and decision log; documentation-only changes are reversible through later reviewed edits.

### WP1 — Local/test configuration validation and secret-safety foundation

* **Objective/scope:** make local and isolated test configuration explicit; fail safely on missing/malformed config; distinguish public publishable values from server-only credentials; ensure scripts can identify and refuse unintended targets.
* **Likely areas:** `src/lib/supabase-client.ts`, `src/lib/supabase-server.ts`, `src/lib/supabase.ts`, `proxy.ts`, `supabase/config.jsonc`, `.gitignore`, package scripts and docs.
* **DB/migration:** no schema changes; test target guard must never reach remote/hosted DB by default.
* **Security:** no secrets in client bundle/logs/reports; `.env.local` values never printed; use approved secret store once chosen; scan outputs redacted.
* **Dependencies/decisions:** WP0 and D01/D02; technical local validation may proceed with synthetic config, hosted setup blocked.
* **Tests:** missing/invalid URL/key fail closed; build/runtime variable behavior; browser bundle check; wrong project/environment target refusal; secret scanning sentinel test with output suppression.
* **Acceptance/evidence:** documented local setup and environment table; automated config validation; evidence no privileged values in client bundle or logs.
* **Rollback:** retain previous local setup docs; no destructive command runs from validation harness.

### WP2 — Authoritative migration workflow, ledger governance and isolated database harness

* **Objective/scope:** make fresh install and upgrade repeatable; standardize Supabase CLI migration application and verify ledger; reconcile historical manual psql uncertainty safely; define peer review/destructive change/forward repair.
* **Likely areas:** `supabase/migrations/`, `supabase/tests/`, `supabase/config.jsonc`, package scripts, `docs/` migration runbook and CI definition.
* **DB/migration:** preserve existing migration file bytes/history; inspect ledger only in authorized isolated environments; never mark/repair history from assumption; build fresh and documented upgrade path; test all SQL regression scripts.
* **Security:** default local only, unique disposable project/ports, synthetic fixtures, no credentials/hosted URLs; verify effective role grants and owner behavior as appropriate to R1.
* **Dependencies/decisions:** WP1, R2-D01–03/08; technical reproducibility independent; remote ledger reconciliation and production procedures require authorization.
* **Tests:** reset/apply from zero; upgrade over supported prior state; ledger rows equal expected migrations; failure injection; no replay/skip; database target guard; all SQL tests rollback and fixture checks.
* **Acceptance/evidence:** recorded command sequence and tool versions; schema and migration ledger manifest; isolated run logs redacted; migration review checklist; recovery/forward-fix decision for each destructive operation.
* **Risks/rollback:** no schema reset outside a newly created isolated project; do not alter `supabase/.temp/`; rollback rehearsal uses disposable copies only.

### WP3 — Security review, credential lifecycle and dependency operations

* **Objective/scope:** establish review process for secret exposure, privileged access, admin database operations, key rotation/revocation and dependency vulnerabilities.
* **Likely areas:** app/Supabase clients and grants (R1 boundary), lockfile, CI, security operations docs. No dependency installation in planning; actual updates later require explicit scope.
* **Dependencies/decisions:** WP1/WP2; D03/D07/D09/D11. R1 owns accounting authorization changes; R2 tests the operational security process and evidence custody.
* **Tests:** secret scan current tracked source and permitted history without rendering matches; dependency scanner pipeline with synthetic advisory fixture; privilege-access tabletop; rotate/revoke synthetic credential in non-prod only; build artifact inspection.
* **Acceptance/evidence:** documented credential inventory classes without values, accountable review/rotation process, scanner results, security review checklist and remediation tracking. No secret values stored in report.
* **Risks/rollback:** suspected live secret triggers incident procedure; rotation can interrupt services, so no real key action without owner approval and recovery plan.

### WP4 — Backup configuration verification and controlled restore capability

* **Objective/scope:** define/verify backup data coverage, protection, storage and failure signals, then perform isolated restoration with integrity and compatibility checks.
* **Likely areas:** approved provider operations (not currently identified), DB/storage config, migration ledger, R2 runbooks, integrity queries/tests.
* **DB/migration:** restore database plus any approved storage objects; confirm schema/migration ledger and app compatibility; ensure backup point is not overwritten; restore target isolated.
* **Dependencies/decisions:** D01–06, D11; approved backup/retention/RPO/RTO and owners; WP2 reproducible migrations; R1 integrity evidence as available.
* **Tests:** backup configuration evidence, access/encryption verification, forced failure alert; restore to isolated target; row/schema/constraint/ledger checks; application smoke/integrity test; measure results against approved target only.
* **Acceptance/evidence:** dated restore report identifies source environment class, backup point metadata without secrets, isolated target, steps, integrity checks, elapsed results, deviations and independent reviewer. No production data restore is performed in R2 planning.
* **Risk/rollback:** restore must never overwrite source; isolated account/project, explicit target confirmation and cleanup approved before exercise; preserve source backup.

### WP5 — Monitoring, logging, health and alerting

* **Objective/scope:** implement approved operational telemetry for app/runtime/database, migration/deploy/backup outcomes and security events; separate operational records from accounting audit.
* **Likely areas:** Next.js error handling and health API, Supabase/service monitoring, approved provider integration, logging config, alert routing, runbooks.
* **Dependencies/decisions:** D01, D06, D07, D11; R1 audit event definitions. Vendor/service selection and retention require approval.
* **Tests:** synthetic exception/DB unavailability, auth-denial signal, migration/backup failure, redaction, access-control, alert delivery/acknowledgment; verify no credentials or unnecessary financial data captured.
* **Acceptance/evidence:** event coverage map; access and redaction tests; alert delivery proof; health/readiness checks distinguish liveness from dependency readiness; documented dashboards/review ownership.
* **Risks/rollback:** telemetry may leak sensitive data or overload services; rate-limit/allowlist events and provide safe fallback; disable only via controlled rollback retaining incident evidence.

### WP6 — Incident response and operational access procedures

* **Objective/scope:** create approved procedures for security, credential, outage, data corruption/deletion, deploy/migration, backup/restore and integrity incidents.
* **Likely areas:** operations/security docs and contact systems outside source control; access review artifacts; audit evidence systems.
* **Dependencies/decisions:** D03, D05–09, D11; cannot name owners or escalation values absent approval.
* **Tests:** tabletop scenarios; revoke synthetic credential; failed release and failed migration response; restore/ integrity incident; capture lessons and actions.
* **Acceptance/evidence:** approved incident procedure, owner/escalation matrix, exercise record and corrective actions; access review run documented without real secret disclosure.
* **Risks/rollback:** unapproved policy or wrong notification; institutional signoff before treating procedure as live.

### WP7 — CI, build, deployment and release controls

* **Objective/scope:** establish review-required checks, reproducible build, artifact provenance, environment promotion, migration preflight, deployment approval, smoke test and rollback/forward-recovery controls.
* **Likely areas:** new `.github/workflows/` or approved CI system, `package.json`, Next config/build docs, Supabase migration command wrapper, release manifests and runbooks.
* **DB/migration:** deploy app/schema compatible versions; migration order recorded; require backup/recovery gate for destructive/data-affecting changes; ledger checked before and after.
* **Dependencies/decisions:** WP1–WP6; D01–10. R2 plans, but cannot deploy to production or choose provider absent authorization.
* **Tests:** pipeline required checks; known failure blocks promotion; synthetic nonproduction deploy; artifact tied to exact source SHA and dependency lock; migration and smoke checks; rollback or forward-fix exercise.
* **Acceptance/evidence:** approved pipeline policy; reviewed commit, check suite, artifact ID/digest, migration list, environment, approver, health check and recovery result recorded.
* **Risks/rollback:** build pipeline can be bypassed or use wrong credentials; protected approvals, short-lived environment-specific credentials and no unreviewed branch promotion.

### WP8 — Performance and capacity verification

* **Objective/scope:** define representative workload and measure app/database behavior before production expectations are approved.
* **Likely areas:** query/index review, GL and register endpoints, benchmark harness, synthetic database, monitoring dashboard.
* **Dependencies/decisions:** D01/D02/D10/D11; data volumes and targets; R1/R3 implementation state. No arbitrary performance threshold.
* **Tests:** representative synthetic data volumes; pagination and worst-case query; concurrent load; resource/connection/error/latency measurement; soak/failure behavior in isolated environment.
* **Acceptance/evidence:** reproducible performance report and bottleneck actions compared to approved acceptance levels; until levels approved, report measured facts only, not pass/fail production readiness.
* **Risks/rollback:** avoid load tests against shared or hosted environments; isolate, bound, and clean only test resources created for exercise with approval.

### WP9 — Operational documentation and maintainer handoff

* **Objective/scope:** replace starter-only onboarding with tested developer and operator documentation covering local setup, environments, migration, release, monitoring, recovery, security, incidents, troubleshooting and maintenance.
* **Likely areas:** `README.md`, `docs/operations/` (proposed location), migration/release templates, incident and restore runbooks.
* **Dependencies/decisions:** WPs 0–8 and decisions; documentation must describe actual built controls rather than planned future work.
* **Tests:** new maintainer walkthrough; execute local setup and disposable migration; tabletop runbook steps; docs/config consistency and secret scan.
* **Acceptance/evidence:** all runbooks have tested version/date, owner/backup roles only when approved, preconditions, safe commands, recovery paths and limitations; stale instructions removed/reconciled through reviewed documentation change.
* **Risks/rollback:** false instructions can be more dangerous than missing docs; independent operator reviews steps.

### WP10 — Integrated R2 validation and independent operational-readiness audit

* **Objective/scope:** reconcile all requirements, decision status, R1 integration, test evidence and limitations; independently assess whether R2 operational controls meet the approved acceptance boundary.
* **Dependencies:** all unblocked WPs; R1 evidence when produced; institutional approvals; R10 consumes outputs later.
* **Tests:** run full safe verification matrix in §18, regression suites, restore/deploy/incident exercises, vulnerability and performance evidence, documentation walkthrough.
* **Acceptance/evidence:** signed independent audit report distinguishes static/local/provider/institutional evidence; each requirement either accepted or individually blocked; no R2 work package is treated as release authorization.
* **Risks/rollback:** evidence assembled from mismatched environments invalidates conclusions; bind every artifact to environment class, date, commit, migration set and reviewer.

## 18. Comprehensive verification and evidence matrix

The later implementation mission must classify each result as **static source/config**, **isolated local test**, **authorized provider configuration**, or **institutionally accepted operational evidence**. These levels are not interchangeable.

| Test / review | Environment and prerequisites | Expected result | Evidence retained | Safety restrictions |
|---|---|---|---|---|
| Environment/config separation | Static repo review plus each approved nonproduction config | Distinct approved identifiers/config; fail closed on missing values; no cross-environment credentials | Variable-name inventory, redacted validation outputs, environment map | Never print values; `.env.local` unopened; no hosted access without separate authorization. |
| Secret exposure scan | Tracked source/current artifacts; history scan only under approved safe procedure | No privileged secrets; matches suppressed/redacted and handled as incidents | Scanner/version, scope, redacted summary and incident reference if needed | Never copy matched secret into logs/report; avoid broad shell dumps. |
| Build/runtime exposure | Isolated build after implementation | Browser artifact has only approved public config; server-only values absent from client | Artifact scan and build SHA | Build may create `.next`; later mission must establish safe output handling. |
| Fresh database setup | Newly created disposable local Supabase project | Full migration chain applies in declared order; expected schema/policies/functions exist | CLI/version, migration list, schema/catalog assertions | Unique project/ports; never reset an existing project; no remote URL. |
| Migration ledger | Same disposable DB and supported upgrade fixture | Ledger matches exact applied files; no silent manual SQL drift | Ledger query output and expected manifest | No ledger repair on hosted or pre-existing DB without explicit authorization. |
| Upgrade path | Disposable prior-version snapshot | Ordered upgrade reaches expected schema/data; no missing/duplicate migration | Before/after schema, ledger and fixture checks | Snapshot created only for isolated test; no user data. |
| Migration failure/recovery | Disposable DB with synthetic failure point | Failure is detected; partial state understood; documented forward repair or restore succeeds | Failing migration test log, recovery steps, resulting schema | Never deliberately break shared/hosted DB. |
| Backup configuration | Authorized provider review after D01/D04 | Approved data covered; access/encryption/retention settings match signed policy | Timestamped redacted settings evidence and reviewer | Read-only provider inspection only when separately authorized. |
| Controlled restore | Isolated recovery account/project | Restore succeeds; integrity and app compatibility match approved objectives | Source class, recovery point metadata, target, timestamps, integrity report | Must not overwrite source/production; synthetic or specifically approved protected data only. |
| Health/error signals | Nonproduction app and disposable DB | Synthetic app and DB failures detected; readiness truthful; recovery clears alert | Alert IDs, timestamps, health output and redaction test | No real incident or external alert without test destination approval. |
| Alert delivery | Approved test channel and operators | Correct recipient/route, acknowledgment and escalation exercise | Redacted delivery receipts and tabletop record | No invented contacts or spam; use authorized test channel. |
| Logs/access/redaction | Synthetic events with test identities | Least-privilege visibility, sensitive fields removed, retention behavior conforms to policy | Access tests, redaction cases, approved retention proof | No sensitive production logs copied to report or local workspace. |
| Incident tabletop | Approved participants and scenarios | Roles, containment, evidence preservation and decisions work; gaps tracked | Scenario, participants by approved role, outcomes/actions | No personal names/details unless approved; no real credential exposure. |
| Release preflight | Nonproduction protected pipeline | Unreviewed commit, failed checks, unknown target or migration mismatch blocks | Pipeline run bound to SHA/artifact/environment | No production deploy during R2 test. |
| Artifact/release traceability | Nonproduction release | Deployed artifact and DB migration set map to reviewed source SHA | Artifact digest, commit, lockfile and migration manifest | Keep secrets out of metadata. |
| Rollback/forward recovery | Disposable deployment and DB | Supported recovery restores service/data integrity; limitations documented | Exercise record and before/after state | Do not run against hosted/production without separate authorization. |
| Dependency vulnerability review | Isolated scanner on lockfile | Findings triaged using approved severity/ownership; updates tested in later authorized mission | Scanner output with safe redaction, disposition and test result | This mission ran no scanner/update; no dependency installed. |
| Performance/capacity | Isolated synthetic workload | Measured latency/resource/error facts repeat; acceptance evaluated against approved target | Workload/version, environment, plots/metrics, bottlenecks | No shared/hosted load testing; target values not invented. |
| App/database regression | Disposable local environment | Existing application and SQL tests pass; R1 and Phase 5 regressions remain intact | Exact commands/results, commit and migration set | Planning mission did not run tests; later run only after approval. |
| R1/R2 coordination | Shared approved evidence matrix | R1 ownership of accounting invariants and R2 operational control clear; all dependencies represented | Joint matrix, test setup and reviewed evidence links | R1 implementation not assumed complete or authorized. |
| Documentation walkthrough | Fresh maintainer/operator exercise | Steps succeed safely and match current code/config; unresolved procedures conspicuous | Reviewed docs version and walkthrough checklist | Do not execute real production procedures in training. |
| Independent readiness audit | Evidence repository and approved test environment | Every requirement has acceptable evidence or explicit block; no production readiness claim from partial evidence | Independent audit, findings, limitations and disposition | Reviewer must not rely solely on implementing agent’s summary. |

## 19. R10 production-release dependencies

R10 is the integrated acceptance and production-release gate if production release is pursued. Per R0 and the revised roadmap:

* **R10 depends on R1 regardless of whether optional downstream workstreams are included.** R1 must supply accounting authorization, integrity, posting, period, audit and journal-to-GL evidence for the approved release boundary.
* **R4 must also feed into R10 whenever R4 is included in the approved production scope.** Its organizational identity/access-governance evidence cannot be omitted from an in-scope release.
* R10 consumes evidence for every other approved in-scope workstream, plus applicable R2 controls. R2 cannot declare those other product requirements complete.
* R2 must provide approved environment separation, reproducible migration/ledger evidence, verified backup configuration, controlled tested restoration against approved objectives, monitoring/log access/redaction/alert exercises, approved incident ownership/runbooks, security review, dependency/vulnerability handling, deployment and migration controls, recovery procedures, performance evidence against approved targets, and tested operational documentation.
* External provider configuration must be verified only under separate explicit authorization; repository config or local tests do not prove a hosted setting.
* Unresolved owners, recovery objectives, retention, deployment authority, security policy, service targets or operating procedures block the applicable production decision. R10 records them; it does not invent substitutes.
* Production remains blocked until applicable R2 controls and R10 acceptance evidence pass and a separate authorized deployment decision is recorded. R2 completion alone is not production authorization.

```mermaid
flowchart LR
  R1[R1 accounting controls and evidence] --> R10[R10 integrated acceptance and release gate]
  R2[R2 operational safety and evidence] --> R10
  R3[R3 reporting if included] --> R10
  R4[R4 if included in approved scope] -. conditional input .-> R10
  R5[R5-R9 only if included] -. in-scope evidence .-> R10
  AUTH[Separate authorized deployment decision] --> PROD[Production release]
  R10 --> PROD
```

## 20. Risks, assumptions, exclusions and unresolved matters

### Major risks and controls

| Risk | Why it matters | Planned control |
|---|---|---|
| Local settings mistaken for deployed reality | A checked-in config cannot establish provider settings. | Classify local/static evidence; later read-only provider verification requires explicit authorization and recorded environment. |
| Manual migration drift | `psql` history without demonstrated migration ledger may produce schema/history divergence. | Isolated ledger rehearsal and documented non-destructive drift reconciliation. |
| Reconstructed migration provenance | Planned Budget migration is not the exact recovered original. | Preserve its reconstruction status and validate current chain; do not claim historical provenance. |
| No proven recovery | No backup/restore artifact means data loss path unknown. | Policy decision, config proof, isolated restore, integrity and independent review before R10. |
| No release/incident owner | Controls without accountable operator cannot be used reliably. | Institutionally approve responsibility and escalation before operational acceptance. |
| Secret leakage | Public environment naming and ignored files do not guarantee safety. | Safe secret scan, bundle inspection, least privilege, rotate/revoke procedure; never output secret. |
| Monitoring mistaken for audit | Business row events do not detect outage or security activity. | Separate event taxonomies, pipeline, access and acceptance. |
| Known build blocker | No validated deployable production artifact path. | Resolve or independently approve supported build route and repeat build in controlled CI. |
| Arbitrary service targets | Invented RPO/RTO/SLO or retention can misrepresent University obligations. | Leave unresolved until signed institutional approval. |
| Shared database test harm | Reset/migration tests can destroy user/local data. | Newly created disposable projects only; explicit unique identity, ports, safe cleanup approval. |

### Assumptions and exclusions

* R0–R10 and workstream sequence are the current project-owner-approved working direction, not a University policy plan.
* R2 is intended and planning may proceed alongside R1. R1 implementation is not authorized or assumed done.
* No production environment is presumed to exist. External CI/hosting may exist but is unverified.
* The original project DOCX was not directly available in this repository. Only supplied historical excerpts/section summaries in the Phase 6 reconciliation and R0 are used; exact unseen wording is not invented.
* Excluded: implementing R1 accounting authorization/invariants; R3 reports; conditional R4–R9 module features; hosted/production access; backup/monitoring provider setup; deployment; migrations/tests/config changes during this planning mission; selecting providers, staff, policies, targets or timelines.
* This planning mission did not run tests/build, Supabase CLI, migration commands, DB queries, secret scans, external service checks or environment reads. Such tests are reserved for an approved implementation mission and safe disposable setup.

## 21. Exact recommended implementation sequence

1. **Owner/reviewer review and approval of this R2 plan.** Resolve plan corrections and authorize implementation only after reviewing the complete scope. R1 remains separately planned/approved and unimplemented; coordinate its plan and evidence expectations.
2. **WP0 governance/environment/data inventory** with institutional owner decisions logged and unresolved decisions retained.
3. **WP1 safe configuration and local/test separation**; introduce no hosted target until authorized.
4. **WP2 migration chain and ledger governance**; reproducible fresh setup and upgrade in isolated disposable databases, preserving all historic migration files and reconstruction caveats.
5. **WP3 security operations, secrets, dependencies and access hygiene**; coordinate with R1 without taking over accounting authorization work.
6. **WP4 backup configuration verification and isolated recovery exercise**, only after provider/ownership/objectives approval; keep release blocked if policy/evidence unavailable.
7. **WP5 monitoring, logs, health and alerting**, following approved event/access/redaction/retention decisions.
8. **WP6 incident response and operational access procedures**, with institutional roles and exercises approved.
9. **WP7 CI/build/release and deployment/migration controls**, after environment and release authority decisions; resolve historical production-build limitation.
10. **WP8 performance/capacity testing** in isolated environments against approved acceptance targets; record measurement-only evidence where target absent.
11. **WP9 tested operational documentation and maintainer handoff**, updated from actual controls and exercised procedures.
12. **WP10 integrated R2 validation and independent audit.** Produce a requirement evidence pack and unresolved decision register for R10; do not deploy or claim readiness as part of R2 closure.

WP1 and WP2 have safe technical portions that can be designed independently; WP3 coordinates with R1. WP4–WP7 have stronger institutional/provider decision gates. Documentation can be drafted early but may only claim controls after verified implementation. No package is silently deferred; if blocked, its requirement remains blocked and release impact explicit.

## 22. Proposed R2 completion and independent audit criteria

R2 may be declared complete for its approved scope only when:

1. Every R2 requirement ID in §14 is dispositioned; all unblocked approved criteria have implementation and evidence; each blocked item names the exact unresolved decision without inventing an owner.
2. Approved environments and data classes are documented and technical safeguards prevent accidental cross-environment actions.
3. Secret values remain unexposed; privileged configuration stays server-side; security scans and artifact checks have dated, reproducible evidence.
4. A fresh database and supported upgrade path reproducibly apply the full migration chain, with Supabase migration ledger verified and historical manual-psql drift risk addressed for the approved target class.
5. Migration failure and recovery are rehearsed safely; destructive migrations have explicit review and recovery path.
6. Backup configuration has been verified against approved policy and a controlled isolated restoration has passed documented data/schema/migration/application integrity checks measured against approved objectives.
7. Application/database/security signals are collected, access controlled, redacted, retained according to approved policy, routed and exercised; audit-vs-monitoring boundary is explicit.
8. Incident ownership and runbooks are approved, tested by tabletop, and corrective actions dispositioned.
9. Release pipeline binds the exact artifact, source SHA, dependency set, environment, migration set, approvals and post-deploy health evidence; failure and recovery have been exercised in nonproduction.
10. Security review, access hygiene and dependency vulnerability process have assigned approved owners and repeatable evidence.
11. Performance/capacity is measured in isolated approved environment against institutional targets; no unapproved target is inferred.
12. Operational documentation steps have been exercised by a maintainer/operator and match actual controls.
13. Existing Phase 5 functionality/regressions are preserved; R1 implementation status and findings remain distinct. The R1 workstream evidence is not substituted by R2 tests.
14. Independent reviewer reconciles requirement matrix, source/config, provider evidence, exercise results, decisions, residual risks and scope; identifies environment and date for every operational test.
15. Project owner separately approves R2 scope closure. R10 and its production-release decision remain outstanding; R2 closure does not authorize production.

## 23. Explicit planning status and limitations

This report is a planning document only. No R2 work has been implemented. The local Supabase setup was not started or queried; existing Supabase projects and databases were not started, stopped, reset, migrated or altered. No hosted Supabase or production service was accessed. No environment file or variable value was read. No tests, build, scanners, deployments, or external provider checks were run. No branches, remotes, Git history, application code, configuration, migrations, tests, dependencies or infrastructure were changed.

Static source/config and historical agent-report evidence cannot establish that external staging or production systems do or do not exist. Current production backup status, migration ledger, monitoring configuration, deployment pipeline, access lists and operational owners remain unverified. The original December 3 project report DOCX was unavailable to this inspection; operational requirements are traced to owner-supplied R2 scope and the R0/roadmap records, and its uninspected exact wording is not reconstructed.

## 24. Recommended next mission

Project owner and reviewer should inspect this complete R2 plan and resolve its scope corrections. In parallel, continue the R1 planning/approval process; do not infer R1 implementation authorization from approval of its planning baseline. Identify the institutional authorities for hosting/environment, recovery, monitoring/retention, incident response, security review, deployment and performance acceptance. After the R2 plan and applicable decisions are approved, a separate comprehensive implementation prompt may direct the complete R2 work in dependency order, with explicit safe isolated testing and stop conditions for decisions that remain unresolved.

## 25. Final conclusion

The repository currently evidences local development and database-test foundations but not an accepted operational environment. It contains timestamped migrations and SQL regression scripts, but historical manual `psql` application without demonstrated migration-ledger tracking prevents claiming a governed reproducible deployment path. It contains application console errors and transactional accounting audit records, but no established central operational monitoring, alerting, incident ownership, backup/recovery procedure, tested restoration, CI/release control, or production-readiness evidence.

The recommended R2 plan addresses the complete owner-approved operational-safety workstream while preserving institutional authority boundaries. Technical work that can be done safely is distinguished from controls blocked by hosting, ownership, retention, recovery, security and service-level decisions. Phase 5 remains conditionally complete only in its agreed safe scope; its reconstructed Planned Budget migration, local-only validation and build/migration-ledger limitations remain visible. R2 must be reviewed and explicitly approved before implementation, and it cannot authorize production release without R10.

## 26. Final handoff and repository status

Final `git status --short` and repository identity were captured after report creation:

* **Branch:** `dev/phase-6-inspection`.
* **HEAD:** `360642c20714332a710cebe7dad3f9d96754e7ef`.
* **Final `git status --short`:**

  ```text
  ?? docs/agent-reports/local-login-failure-investigation.md
  ?? docs/agent-reports/local-test-user-setup-guide.md
  ?? docs/agent-reports/phase-5-final-staged-diff-review.md
  ?? docs/agent-reports/phase-5-selective-staging-verification.md
  ?? docs/agent-reports/phase-6-comprehensive-master-plan-and-scope-reconciliation.md
  ?? docs/agent-reports/phase-6-original-roadmap-and-project-history-reconciliation.md
  ?? docs/agent-reports/su-ifms-r0-roadmap-authority-and-requirements-baseline.md
  ?? docs/agent-reports/su-ifms-r1-accounting-controls-and-authorization-closure-master-plan.md
  ?? docs/agent-reports/su-ifms-r2-operational-safety-foundations-master-plan.md
  ?? docs/agent-reports/su-ifms-revised-master-roadmap-and-development-strategy.md
  ?? supabase/.temp/
  ```

* **Files created or modified by this mission:** only `docs/agent-reports/su-ifms-r2-operational-safety-foundations-master-plan.md` was created. No other file was modified. All other untracked files listed above were present at the initial check and preserved; there were no initially modified tracked files.
* **Safety:** no code, configuration, migration, test, database, hosted service, branch, Git history or remote state was changed. `.env.local` was not read; no tests, builds, database commands, secret scanners or external checks were run.
