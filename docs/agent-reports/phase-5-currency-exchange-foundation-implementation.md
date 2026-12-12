# Phase 5 Currency and Exchange-Rate Foundation Implementation Report

## Files created or modified

Created:

- `supabase/migrations/20261208120000_phase_5_currency_exchange_foundation.sql`
- `src/lib/exchange-rate-validation.ts`
- `src/lib/exchange-rate-validation.test.ts`
- `app/api/exchange-rates/route.ts`
- `app/api/exchange-rates/route.test.ts`
- `components/exchange-rates-panel.tsx`
- `components/exchange-rates-panel.test.tsx`
- `docs/agent-reports/phase-5-currency-exchange-foundation-implementation.md` (this report)

Modified:

- `app/page.tsx`
- `src/lib/procurement-validation.ts`
- `src/lib/procurement-validation.test.ts`
- `app/api/procurement/purchase-orders/route.ts`
- `app/api/procurement/purchase-orders/route.test.ts`
- `components/procurement-panel.tsx`
- `components/procurement-panel.test.tsx`

`docs/implementation-plans/phase-5-currency-exchange-foundation.md` was already untracked when this task began. It was read but not modified. No historical migration was modified.

## Schema and security decisions implemented

- Added `public.currencies` with `currency_code varchar(3)` primary key, uppercase three-letter check, and `currency_name text`. Seeded only `IQD` and `USD`. The catalog uses lookup rows so future codes can be added without redefining each financial table. Authenticated users have read-only access under forced RLS; direct client writes are revoked.
- Added `public.exchange_rates` with UUID ID, currency FK, `rate_to_iqd numeric(24,12)`, free-form `rate_type` and `source`, `effective_date`, `created_by DEFAULT auth.uid()`, and `created_at DEFAULT now()`. Rates must be positive, non-NaN, and non-IQD. There is no selected/current/approved flag, correction link, or rate selection behavior.
- Exchange-rate records are append-only: authenticated users receive limited-column INSERT and SELECT only; RLS is enabled and forced; UPDATE/DELETE/TRUNCATE privileges are revoked. A database trigger rejects UPDATE/DELETE. A separate `SECURITY DEFINER` insert-audit trigger writes an `audit_logs` row with module `exchange_rates`; it does not reuse the accounting audit function that hard-codes module `accounting`.
- Added permission definitions `exchange_rates.view` and `exchange_rates.manage` idempotently to `public.permissions`. The migration does not insert into `role_permissions` or assign either permission to any role or user.
- Exchange-rate GET requires `exchange_rates.view` or `exchange_rates.manage`; POST requires `exchange_rates.manage`. The database policies mirror these checks and require `created_by = auth.uid()` for insert. Routes use the session-bound Supabase server client, not a service-role client.
- The existing app shell displays a collapsible exchange-rate administration section only to users with one of those permissions. No top-level navigation item/module was added. The manager-only form appends source records and never labels any row current, operational, or approved.
- Rate input must be a decimal string. The API uses PostgREST `rate_to_iqd::text` projections for reads and insert responses so the database numeric is represented as a string across the JavaScript/API boundary. No rate arithmetic or JavaScript floating-point conversion is used.
- Added `purchase_orders.currency_code varchar(3) NOT NULL DEFAULT 'IQD'` with FK to `currencies`. Existing POs backfill to IQD through the default. Only the new currency column is added to the existing authenticated INSERT column grants; existing supplier/PO UPDATE and DELETE permissions were not broadened.
- PO create/list and UI support IQD/USD, default new POs to IQD, and display the currency. USD draft POs do not require or snapshot a rate. No PO amount, total, line, exchange-rate snapshot, budget effect, or financial calculation was added.

## Permission behavior

- Rate viewing is available to `exchange_rates.view` or `exchange_rates.manage`.
- Rate insertion is available only to `exchange_rates.manage` and only for the allowlisted record fields; the database supplies ID, creator, and timestamp.
- Tests verify `procurement.create` and `accounting.edit` do not substitute for exchange-rate permissions.
- Permission definitions exist, but no Soran University role mapping was made. Rate access therefore remains fail-closed until authorized administrators assign permissions.

## Tests and commands

- Focused tests: `npx vitest run src/lib/exchange-rate-validation.test.ts app/api/exchange-rates/route.test.ts components/exchange-rates-panel.test.tsx src/lib/procurement-validation.test.ts app/api/procurement/purchase-orders/route.test.ts components/procurement-panel.test.tsx src/lib/module-permissions.test.ts` — **7 files passed, 55 tests passed**.
- Full suite: `npm test` — **23 files passed, 302 tests passed**. Existing tests emit expected stderr while exercising sanitized error paths; there were no test failures.
- Lint: `npm run lint` — **passed**, no diagnostics.
- Next route type generation: `npx next typegen` — **passed**.
- TypeScript: `npx tsc --noEmit` — **passed**.
- Diff whitespace validation: `git diff --check` — **passed**.

## Build and local database limitations

- `npm run build` failed in Turbopack while processing the existing CSS pipeline: it could not start a worker because binding to a port returned `Operation not permitted`. The same failure occurred in the sandbox and in a network-enabled run outside the sandbox.
- `npx next build --webpack` also failed before compilation with `Could not parse output from TypeScript's --showConfig`. Direct `npx tsc --noEmit` passed.
- Local database/migration validation was not possible. The Supabase CLI is not installed, `docker ps` was denied access to the local Docker socket, and `pg_isready` reported no response on local Supabase port 54322 or PostgreSQL port 5432. No hosted database was used as a fallback. The migration was reviewed statically but not executed against PostgreSQL in this environment.

## Deliberately deferred work

No rate tier/source was selected or hard-coded, and no rate is designated operational/current/approved. Correction and supersession policy remains deferred; there is no `supersedes_rate_id` or correction/current/approved selection behavior. Final IQD rounding, commitment timing, rate approval/second-person controls, role assignments, and retention remain unresolved.

Also excluded: purchase requisitions and lines; PO lines and totals; approval workflow/thresholds; budget commitments/reservations or `budget_lines` integration; RFQ/tender workflows; receiving; supplier invoices/matching; accounting journal posting or FX treatment; `chart_of_accounts` integration; payments; tax/withholding; supplier bank-account lifecycle; PO update/delete; expenses capture/posting; and supplier deactivation rules.

## Scope confirmation

- Hosted Supabase and production data were not accessed or modified.
- No deployment or credentials were accessed or modified.
- The `main` branch was not accessed or modified.
- Implementation changes were not committed or pushed.
