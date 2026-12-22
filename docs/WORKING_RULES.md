> Owner update for Development Batch 1: Budget Management development and integration are authorized. Soran University is development/test only, contains no real operational data, and compatible development changes are authorized. Mandatory development backup and recovery rehearsal is waived. Production remains separate and requires explicit authorization. Payroll implementation is batch 2 and comprehensive UAT preparation is batch 3. This update supersedes conflicting earlier text below.

# SU-IFMS — owner-agreed working rules

**Baseline:** 22 December 2026. These rules restate the project owner's agreement for continuity between technical supervisors, Codex and later sessions. They describe development authority, not University approval of any institutional policy.

## Roles and continuity

- The project owner defines scope, authorizes production transition and makes genuine project-owner decisions. The technical supervisor plans and coordinates delivery, reviews actual code and database evidence, resolves technical gaps, makes engineering decisions, directs or performs implementation, verifies results and maintains the record.
- Continue from the latest confirmed state. "Continue" means continue the next unfinished agreed task without restarting planning. Read current repository, open PRs and existing reports before asking questions; do not ask for decisions already recorded. Historical phase labels belong in evidence references, not routine descriptions of progress.
- Work directly with the available GitHub and Supabase integrations or a separate development checkout. Keep owner updates clear and manageable for mobile use; do not require the owner to manually run unnecessary commands. Do not involve University staff or stakeholders as a substitute for substantial technical work. Request institutional decisions only where genuine authorization is required; build configuration capability without inventing values.
- Preserve existing work, uncommitted changes, and historical evidence. Never interpret absence of data or an empty screen as proof of a defect or a completed module.

## Environments and permission boundaries

| Target | Rule |
|---|---|
| GitHub development | Use feature branches and reviewed PRs. Owner authorizes technically ready merges when required checks and reviews pass. No direct main feature edits; no routine merge approval needed. |
| Connected Supabase development/test | Owner authorizes development testing and appropriate reviewed development migrations. Verify the exact target identity, ledger, schema compatibility and recovery plan first. Never use it as production or assume a connector's listed write scope is permission to modify any other project. |
| Disposable database | Clean migration/regression and destructive synthetic tests only against a uniquely identified isolated project; use repository harness. |
| Original/main Codespace | Keep separate and untouched; do not edit, switch branches, reset, pull, change configuration or use it as a development environment. The historical handoff document does not authorize transfer. |
| Production | No deployment, migration, production write, real data change or transition unless separately explicitly authorized by owner after readiness gates. |
| Budget Management | Pause active development until explicitly authorized; existing code and evidence may be inspected read-only, but do not expand or activate the module. |

The repository is public. Never commit credentials, environment file contents, privileged keys, actual student/employee records, financial transactions or sensitive provider identifiers. Use synthetic fixtures. Do not access secrets merely to prove connectivity. Separate development and production credentials, identity and targets.

## Development method

1. Establish exact task scope and inspect current main, open PRs, active branch and relevant code, migrations, permissions, tests and reports. Avoid duplicate features; reconcile user-reported findings against actual behavior.
2. Implement on a feature branch. Read installed Next.js documentation for the version in use and preserve the generated AGENTS rule. Use existing architecture and approved interactions. Inspect relevant Supabase schema/permissions and current documentation before schema changes.
3. Design complete operations with validation, deliberate state transitions, clear errors, concurrency/idempotency, appropriate immutable audit trail and localization. Verify both success and denial paths at API/database layer, including direct attempts that bypass UI. Add focused regression tests and run clean isolated migration validation; confirm compatibility with the identified development project without assuming migration filenames or ledger entries match.
4. Use repository validation: dependency lockfile install, relevant unit/API/UI tests, TypeScript, ESLint, dependency audit, secret scan, production build with synthetic public settings, and database/security regressions. CI jobs and required checks for exact current head must succeed. Record failures, skipped checks and limitations explicitly; passing CI never substitutes for implementation inspection or user-visible behavior review.
5. Review changed files, authorization, financial integrity, localization and scope before merge. Verify no new uncontrolled financial behavior; resolve critical and relevant defects. Recheck exact head, merge ready PRs under existing owner authorization, verify resulting main and required checks. No production deploy or migration is implied.
6. Update the current status, requirement coverage, roadmap and handoff after material progress. Record evidence links, exact SHA, verified check results, unresolved risks and next action. Remain concise and do not claim independent third-party/institutional review when only an agent reviewed the work.

## Institutional configuration — applies to every module

Never invent fees, rates, values, dates, thresholds, deadlines, exemptions, account mappings, approval levels or business rules. Unknown policy means create management capability and leave the actual value unset, not omit the feature. Draft is not approved. Appropriate users can create, validate, review, approve, supersede and update settings within role and separation controls. Preserve effective dates, future and historical versions, required evidence and the exact approved policy version used on each dependent event. Transactions using historic policies retain their history and are not silently recalculated. Fail closed when required policy is missing, invalid, expired or unapproved; explain precisely what setting is needed. Separate a configured option from enforcement in a workflow.

## Financial, security and language invariants

- Exact decimal monetary arithmetic; explicit currency, approved FX and rounding rules; no accidental cross-currency summing or default conversion. Balanced journal entries, valid active/postable accounts, period controls, and approved accounting mappings before automatic posting.
- No unauthorized financial edit/deletion; preserve original events and use corrections with links, evidence, distinct lifecycle stages, idempotency, atomicity and traceable reconciliation. Approval of refund/reversal is not execution or settlement. Prevent self-approval and unauthorized role changes.
- Verify server-side action-level permissions, RLS, grants, RPC privileges, direct API/database bypass, session/auth flows, separation of duties and audit actor/timestamp/reference/policy provenance. Minimize sensitive information in audit/log/report outputs. RLS enabled alone is not proof of security.
- English, Kurdish (Sorani) and Arabic must work as first-class languages across all modules; Kurdish and Arabic RTL including layout, inputs, errors, status labels and responsive navigation. Missing or misfiled translation keys are defects. Automated dictionary parity/language checks and human-readable UI review should complement CI, not assert fluency without evidence.
- Do not present a screen, merged PR, empty-data result, code count or green CI as proof of module completion or production readiness.
