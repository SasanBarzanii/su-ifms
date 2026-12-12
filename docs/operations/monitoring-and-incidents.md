# Monitoring and incident response

The application now has a minimal liveness response and an allowlisted
Next.js request-error log hook. These write local structured events only; no
external collector, alert route, database readiness probe, delivery test,
central retention or production observability is configured or claimed.
Accounting audit records remain separate business evidence and do not replace
operational monitoring.

The logger accepts only event codes, HTTP methods, route templates and
UUID-shaped correlation identifiers. It does not accept request bodies,
headers, query values, tokens, SQL errors or financial record data. Existing
application `console.error` call sites still require an independent review for
provider-specific redaction before external log export.

## Incident procedure template

For suspected credential exposure, unauthorized access, outage, database
corruption/deletion, failed deployment/migration, failed backup/restore or
accounting integrity incident:

1. Preserve available evidence without copying secrets or unnecessary financial
   data into tickets.
2. Restrict further access or changes only through an authorized operator.
3. Record affected environment, time window, commit/migration identifiers and
   observed impact.
4. Escalate using the approved institutional contact and authority path.
5. Recover only from an approved procedure and isolated verification first.
6. Record decisions, validation, remediation and follow-up review.

Contact roles, notification authority, response times, evidence retention,
incident log access and escalation channels are **UNRESOLVED — institutional
confirmation required**. This template is not an approved incident policy.
