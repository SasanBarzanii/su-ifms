# R2 final validation report

**Validation source branch / HEAD:** `dev/phase-6-inspection` / `360642c20714332a710cebe7dad3f9d96754e7ef`. Initial tracked modifications and untracked work were preserved for the local validation recorded below. Subsequent read-only PR metadata verification is recorded below; no provider, hosted database, or secret values were accessed.

## Executed checks

| Check | Command | Result |
|---|---|---|
| Application tests | `npm test` | PASS: 34 files, 329 tests |
| TypeScript | `npm run typecheck` | PASS |
| Lint | `npm run lint` | PASS |
| Dependency audit | `npm audit` | PASS at run time, 0 vulnerabilities |
| Secret scan/history | `npm run check:secrets -- --history` | PASS: 218 current files; one `.env*` file skipped unopened; history covered 74 commits and unique non-environment text blobs; zero environment-file revisions read |
| Production build | `npm run build -- --webpack` in isolated `/tmp` source copy, synthetic public URL/key | PASS: Next.js 16.4.6 compiled, typechecked and generated all 20 static pages; runtime API logging from the deliberately invalid URL was non-fatal. No repository `.next` output was replaced. |
| Local performance sampler | `LOCAL_PERF_URL=http://127.0.0.1:43819/api/health/live node scripts/local-performance-check.mjs` | PASS: 10 loopback samples; min 10.33 ms, median 25.33 ms, max 281.24 ms; no threshold exists or is claimed |
| Harness syntax | `node --check scripts/disposable-database-check.mjs && node --check scripts/r1-concurrency-check.mjs` | PASS |
| Disposable migration/SQL run | `node scripts/disposable-database-check.mjs` | PASS: project `su-ifms-r1r2-local-1-9f3b92a3`, PostgreSQL 17.11, exact 13-migration ledger, seven SQL regressions, concurrency, sentinel, synthetic failure/repair and verified cleanup; detailed evidence is in R1 validation |

## CI consistency review

Relevant versions: Node.js v24.22.2, npm 11.19.1, TypeScript 5.9.3, Vitest 4.1.12, Next.js 16.4.6, Supabase CLI 3.0.0, PostgreSQL 17.11.

The local `.github/workflows/ci.yml` installs locked dependencies with Node 24, runs the history-aware secret scanner, `npm audit`, lint, typecheck, Vitest, a synthetic-public-config build, and an isolated Supabase CLI database job. This matches available local scripts and the disposable harness. `supabase/setup-cli@v3` supplies the CLI in CI; locally, the base PATH lacked `supabase`, so the harness now falls back to a pinned `npm exec --package=supabase@3.0.0` child invocation and verifies the CLI version before use.

## Read-only hosted CI snapshot for PR #6

Verified with `gh pr view 6 --repo SasanBarzanii/su-ifms` and `gh pr checks 6 --repo SasanBarzanii/su-ifms` on 2026-12-12. PR [#6](https://github.com/SasanBarzanii/su-ifms/pull/6) is open, base `main` (`c558328dcb7e5877261be6c06eec45edc19c7d82`), head `dev/phase-6-inspection` (`5c67148338abb81ba36b4b56e19e2177ec9aebac`). The GitHub Actions `application` and `database-migrations` checks succeeded in workflow runs [49027190643](https://github.com/SasanBarzanii/su-ifms/actions/runs/49027190643) and [49027198324](https://github.com/SasanBarzanii/su-ifms/actions/runs/49027198324). CodeRabbit returned **SKIPPED**. These results establish automated CI for the PR head; they do not establish independent review, effective branch protection/required checks, production acceptance, or provider operation.

The repository-rulesets API returned zero rulesets. The `main` branch-protection API returned HTTP 403, so effective branch protection and required checks remain unverified. The earlier observation that the development branch/workflow was unpublished describes the prior local-validation snapshot only and is superseded by the PR state above. Read-only Supabase CLI project listing failed because no authenticated Supabase session was available; no provider metadata or database was accessed. No GitHub or provider setting was changed.

## Safety and limitations

The database harness uses a unique project identity and temporary config/workdir; verifies no exact project-labeled resources or project-named volumes exist before startup; selects a unique five-port block; verifies PostgreSQL identity/version; compares all migration versions to its ledger; exercises each SQL regression plus the audit sentinel; and simulates failed migration followed by a forward repair. Cleanup checks resource ownership labels, and failure evidence is retained. Successful cleanup removes only the fresh project resources. Existing containers visible on the host were not used or altered.

The performance sample measures only local HTTP liveness. It does not model financial workloads, database contention, capacity, user expectations or an approved SLO. No provider backup, restoration, centralized monitoring, alert delivery, incident exercise, branch protection, release approval or institutional operational acceptance was tested. No production readiness claim follows from local validation or the successful hosted CI checks.
