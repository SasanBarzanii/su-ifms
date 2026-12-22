> Owner update for Development Batch 1: Budget Management development and integration are authorized. Soran University is development/test only, contains no real operational data, and compatible development changes are authorized. Mandatory development backup and recovery rehearsal is waived. Production remains separate and requires explicit authorization. Payroll implementation is batch 2 and comprehensive UAT preparation is batch 3. This update supersedes conflicting earlier text below.

# SU-IFMS — start here (Codex and new AI sessions)

**System:** Soran University Integrated Financial Management System (SU-IFMS).
**Repository:** [SasanBarzanii/su-ifms](https://github.com/SasanBarzanii/su-ifms), main.
**Purpose:** deliver a complete, reliable and configurable University financial and administrative system. The user is the project owner; the assistant serves as technical project supervisor and may implement directly. No need to ask the owner to re-explain settled project rules.

## Read in order

1. [Root AGENTS instructions](../AGENTS.md) — repository-wide rules (including generated Next.js instructions).
2. [Working rules](WORKING_RULES.md) — scope, authorization, safety, policy configuration and workflow.
3. [Requirements](REQUIREMENTS.md) — module and cross-system requirements, verification expectations.
4. [Project status](PROJECT_STATUS.md) — dated baseline, current blockers, evidence and PRs.
5. [Roadmap](ROADMAP.md) — dependency-aware remaining work and final gates.
6. [README](../README.md), [CI](../.github/workflows/ci.yml) and [operations procedures](operations/README.md) for implementation and validation.
7. Historical [agent reports](agent-reports/) and [business specifications](business-specs/) for task-specific context. In particular, the earlier [R0 requirements traceability](agent-reports/su-ifms-r0-roadmap-authority-and-requirements-baseline.md) and [R10 readiness assessment](agent-reports/R10_FINAL_CLOSURE_READINESS_ASSESSMENT.md) are historical evidence, not today's status. Preserve their original dates and scope.

The current owner-agreed working rules govern development direction over older, narrower phase reports; no report grants institutional policy approval or production authority. Where a conflict affects financial semantics, safety or authorization, stop and reconcile rather than guess. Source code, schema and exact test results determine implementation status; do not copy old statuses blindly.

## Connect and start safely

- Open this repository in a separate Codex development environment (never the original/main Codespace). Ensure access to the correct GitHub repository; the previous authenticated repository metadata showed pull/push permissions. Confirm the current read/write scope when needed; access may vary by session. Do not request credentials in chat. Use official connection/authorization.
- The connected Supabase project named **Soran University** was designated development/test by the owner. Reconfirm project identity and scope before writing. Do not use a production or unidentified project. Do not publish the project ID, keys or records in this public repository. If unavailable, continue independent code/isolated tests and report what needs reconnecting.
- Inspect git status/current main and open PRs read-only. Never discard unrelated work or use the original Codespace. Prefer the existing relevant work branch, or create a feature branch from current main for new work. Do not force-push or bypass checks.
- Code map: `app/` (Next.js App Router UI and API routes), `components/` (module panels), `src/lib/` (authorization, validation, Supabase and domain helpers), `supabase/migrations/` (schema and workflow controls), `supabase/` (SQL regressions), `scripts/` (disposable tests, security and performance), `docs/` (evidence and plans).
- Follow the installed-version Next.js docs before coding, Node 24 / pinned lockfile and CI validation. See README for the uniquely isolated database harness. Never run database reset or stop against an existing project.

## Resume instructions

The Development Batch 1 branch implements controlled source journals, Budget Management, Procurement, Expenses and Fixed Assets. Use the [current Batch 1 checkpoint](PROJECT_STATUS.md#development-batch-1-checkpoint) for exact evidence and hosted migration scope. Settings & Users → Institutional Configuration contains the configuration forms. Policy owners must supply actual approved values. Remaining verification follows the owner’s batch sequence for Payroll and UAT.

A minimal prompt for any future session is: **Read AGENTS.md and docs/CODEX_HANDOFF.md, synchronize with the latest SU-IFMS state, and continue the next agreed task.**

At end of each material task, update current status with date, source SHA, changed files/PR, actual checks and links, open issues, next action and any authorization boundary. Update requirements coverage and roadmap only where evidence changes them. Keep legacy reports as historical records. Avoid unnecessary questions and long mobile-unfriendly updates.

## Payroll development handoff

See [Payroll and remaining financial workflows](operations/payroll-implementation-handoff.md) for configuration order, integration controls, and the development-only rollout boundary. Older planning snapshots are historical; verify implementation and checks on the actual feature or merged commit.

## Owner acceptance

Use the [final owner acceptance checklist](operations/owner-acceptance-checklist.md) to exercise each module in development with synthetic inputs. Automated evidence does not approve university policy, physical hardware or production.
