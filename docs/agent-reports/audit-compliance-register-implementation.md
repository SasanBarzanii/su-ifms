# Audit & Compliance register — implementation scope

## Delivered surface

The Audit & Compliance navigation entry is connected to a dedicated, read-only audit register. The register uses the authenticated Supabase session and requires `audit.view` at the server API boundary. The existing `audit_logs` row-level policy remains an independent database enforcement layer.

The register supports:
- Newest-first pagination with a stable timestamp/ID sort.
- Filters for module, exact action, source table, record identifier, actor UUID, and inclusive UTC calendar dates.
- English, Kurdish, and Arabic labels with right-to-left layout for Kurdish and Arabic.
- Loading, error, empty, refresh, and pagination states.

## Data minimization and security

The general register returns only event metadata: event ID, actor UUID, action, module, table name, record ID, description, and timestamp. It deliberately does not return `old_values` or `new_values`, which can contain snapshots of business records. Actor identifiers are shortened in the UI. No write, edit, delete, export, or audit-log mutation capability is exposed.

The API validates pagination and every filter before querying. It uses the session-bound Supabase client, never a service-role key, and returns sanitized errors. Database RLS and the existing immutable audit-log protections remain unchanged.

## Explicit boundaries

This is an audit-event register, not a full compliance-management system. It does not invent compliance frameworks, control catalogs, evidence requirements, retention rules, sign-off workflows, or legal conclusions. It does not expose raw before/after snapshots. It does not create or alter audit events.

The existing audit history and event-generation triggers remain the source of recorded events. The register can only show events that those existing workflows actually recorded. It does not prove that every business action across every module is audited.

## Validation

The implementation adds route tests for:
- Missing `audit.view` denial before database access.
- Filter application and stable pagination.
- Invalid dates, UUIDs, module/action values and page parameters.
- Sanitized database errors and omission of before/after snapshots.

Component tests cover the English/Kurdish/Arabic render states and RTL behavior. Full CI and isolated database migration validation must pass before merge. No production database migration or data change is required for this read-only surface.
