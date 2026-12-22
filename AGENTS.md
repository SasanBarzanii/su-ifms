<!-- BEGIN:nextjs-agent-rules -->

## This is NOT the Next.js you know

This version has breaking changes — APIs, conventions, and file structure may all differ from your training data. Read the relevant guide in `node_modules/next/dist/docs/` (resolved from this file's directory; in monorepos the `next` package may not be visible from the repo root) before writing any code. Heed deprecation notices.

This block is written and re-added by `next dev` — verify at `node_modules/next/dist/server/lib/generate-agent-files.js`. Removing it from a diff only re-creates the uncommitted change; committing it with your work keeps the tree clean.

<!-- END:nextjs-agent-rules -->

# SU-IFMS project instructions

Soran University Integrated Financial Management System is a complete financial and administrative system under development, not a demo. These owner-agreed rules apply repository-wide. Preserve the generated Next.js guidance above.

## Start every task here

1. Read [Codex handoff](docs/CODEX_HANDOFF.md), [working rules](docs/WORKING_RULES.md), [requirements](docs/REQUIREMENTS.md), [project status](docs/PROJECT_STATUS.md) and [roadmap](docs/ROADMAP.md).
2. Inspect current Git HEAD, open PRs, relevant files, CI and (when relevant) the explicitly authorized development database. The dated status is a starting point, not a substitute for live evidence.
3. When the owner says **Continue**, resume the latest verified unfinished task; do not restart the project or ask them to repeat settled requirements. If context is missing, consult repository evidence first.
4. Use user-visible module names in reports. Keep updates concise, understandable on an iPhone; perform technical work directly where available. Do not assign unnecessary terminal tasks to the owner.

## Non-negotiable boundaries

- Owner controls scope and production release; the technical supervisor plans, implements/guides, reviews and verifies. Development branches and reviewed, passing PR merges are authorized. Main stays stable; verify the exact PR head before merging. No routine request for merge approval is needed when all gates are met.
- The connected **Soran University Supabase project is development/test only**. Confirm identity independently before any write; reconcile migration ledger/schema first. Test against isolated disposable databases as well as development compatibility. Never reset or destroy an existing environment. Production migration/deployment/data changes require separate explicit owner authorization; do not touch the original/main Codespace.
- **Budget Management is paused** until the owner explicitly authorizes active development. Preserve existing foundations; do not expand or activate the module under unrelated work.
- Build policy configuration capabilities, never invent or seed unapproved institutional values. Required missing, draft, invalid or expired policies block dependent operations clearly. Authorized changes are effective-dated, approved, versioned, historically traceable and auditable.
- Enforce financial integrity and authorization at the server/database boundary, not only the UI. Preserve financial history; use controlled immutable corrections, exact decimal amounts, balanced journals, idempotency/concurrency controls, independent approvals and audit evidence.
- English, Kurdish (Sorani) and Arabic are first-class; Kurdish and Arabic require RTL. Check all added/changed strings, errors, workflows and layouts. No mixed-language dictionaries or English fallback posing as a finished translation.
- Never expose secrets, credentials, personal data or actual financial records in GitHub, logs or reports. This repository is public. Use synthetic test fixtures only; do not read or copy existing environment files.
- Successful CI is necessary, not sufficient. Inspect implementation, permissions, regressions and relevant UI behavior before merging. No production-ready claims without whole-system evidence and authorization.

## Completion and handoff

Run applicable validation (see README and CI); record exact source SHA, checks/results, issues and missing evidence. Inspect the actual diff before merge, preserve unrelated work, verify merged state, then update the status/roadmap and requirements evidence as needed. Keep historical reports intact and label them as dated evidence. Never claim tests or reviews you did not perform.
