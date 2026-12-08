# Phase 5 Currency and Exchange-Rate Foundation: Local Database Validation

## Validation context

Manual local database validation was performed after commit `8963ef6` on `dev/phase-5-procurement-expenses`. The Supabase CLI configuration validated successfully, and the local Supabase stack started successfully with Studio excluded.

The local database was rebuilt with:

```sh
npx supabase db reset --local
```

The reset completed successfully and applied the complete migration chain through `20261208120000_phase_5_currency_exchange_foundation.sql`. The database objects `currencies`, `exchange_rates`, `suppliers`, `purchase_orders`, and `audit_logs` were present afterward.

## Verified schema and catalog

- The initial `currencies` catalog contained exactly `IQD / Iraqi Dinar` and `USD / US Dollar`.
- `purchase_orders.currency_code` exists, is `NOT NULL`, and defaults to `IQD`.
- `exchange_rates.rate_to_iqd` is `numeric(24,12)` and `NOT NULL`.
- The permissions `exchange_rates.view` and `exchange_rates.manage` exist.
- Neither exchange-rate permission was assigned to an existing role by the migration.
- RLS policies were inspected. SELECT requires `exchange_rates.view` or `exchange_rates.manage`; INSERT requires `exchange_rates.manage` and matching `auth.uid()` provenance.
- RLS is both enabled and forced on `currencies` and `exchange_rates`.
- The `currencies` catalog grants authenticated users SELECT only.
- Authenticated INSERT privileges on `exchange_rates` are limited to `currency_code`, `effective_date`, `rate_to_iqd`, `rate_type`, and `source`. The INSERT grants do not include `id`, `created_by`, or `created_at`.

## Verified rate behavior and authorization

Using synthetic local data and authorization fixtures:

- A positive USD rate preserved all 12 fractional digits.
- The rate INSERT produced an `exchange_rates` audit-log record containing the inserted values and creator.
- Zero, negative, and PostgreSQL `numeric NaN` exchange rates were each rejected.
- UPDATE and DELETE of an exchange-rate record were each rejected by append-only mutation protection.
- An authenticated user without exchange-rate permission saw zero exchange-rate rows.
- A user with `exchange_rates.view` could read the synthetic rate but could not insert.
- A user with `exchange_rates.manage` could read and insert; a successful manager insert populated `created_by` with the authenticated manager user's UID.
- Creator spoofing was blocked.

## Verified purchase-order compatibility

- A synthetic PO created without `currency_code` defaulted to IQD and retained status `draft`.
- A synthetic PO explicitly using USD succeeded while remaining `draft`; it did not require an exchange-rate snapshot.
- A synthetic PO using unsupported EUR was rejected by the `purchase_orders.currency_code` foreign key.

## Cleanup and scope

- Synthetic test data was used only in the disposable local database.
- Local Supabase CLI runtime artifacts under `supabase/.branches` and `supabase/.temp` were removed afterward.
- Immediately after validation and cleanup, before this report was created, the Git working tree was clean and synchronized with `origin/dev/phase-5-procurement-expenses`.
- Hosted Supabase, production data, deployment, credentials, and `main` were not accessed or modified.
- The migration was validated against a clean local rebuild and the resulting schema/security behavior. It was not applied to hosted Supabase.
- This report documents the manual database validation session only. It makes no claim that automated application tests, lint, type checks, or builds were run during that session.
