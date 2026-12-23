# Owner acceptance follow-up: mobile, localization, and branding

Baseline: `5f385ef0e734811f0de048695eaf2c17ca00d454` (the original protected development preview). Changes are isolated on `dev/uat-polish`. This is an application change; it does not change the schema, configure university values, or authorize production.

- The user's supplied originals are used without distortion; the login form precedes the branding on phones. The welcome screen appears once after sign-in for five seconds; reduced motion disables transitions, not the requested reading time. The Sorani motto is **لە مرۆڤسازییەوە بەرەو نیشتیمانسازی**. The authenticated About page keeps the existing access boundary.
- Maintain English, Sorani, and Arabic across navigation and module controls, including accounting, student finance and reports, workforce, operations, and system administration. Keep stored names, descriptions, historical audit data, and canonical transaction codes intact; display approved saved translations when present. A legacy record without a localized name still displays its stored name. Native device-controlled fields may use the browser or operating-system locale.
- Settings & Users presents a mobile-friendly, permission-filtered list: Users, Roles & Permissions, Administration Audit, Institutional Configuration. Draft import is visible to authorized maintainers on that page without passing unrelated forms. Policy approval is still separate and institutional values remain unset unless configured deliberately. Sign-out starts a fresh page, so a new login does not inherit stale progress.
- The executive overview shows approved budget versus recorded expenditure by currency, approved obligations as of the selected date, and eligible pending journal/expense reviews. It isolates unavailable, unapproved, empty, and over-limit results rather than presenting all as zero. It uses existing scoped sources; it does not replace the underlying reports or authorization workflows.

## Acceptance checks

1. Use the protected **new preview** once available; keep the original link for comparison. Test English, Sorani, and Arabic in Safari on the same iPhone used for the screenshots. Check the mobile navigation, General Ledger, and all four Settings & Users options. On a settings viewer account, verify import remains unavailable.
2. Sign out and sign back in on that same device. The welcome screen should last five seconds once; Sign Out should return enabled after sign-in.
3. Check logo frames, placement, and proportions on login, welcome, navigation and print, then try a phone in landscape and a larger screen. Review Sorani/Arabic terminology and any stored translations with staff separately.
4. In the dashboard, select a fiscal year and an as-of date. Check available data against its linked report and genuine missing inputs against the empty/unapproved state. Use synthetic examples only.

Focused Chromium acceptance evidence uses isolated synthetic fixtures and does not certify an actual iPhone, the live development data, or production.

## Follow-up from iPhone acceptance on December 23, 2026

- Expenses remains usable when the development policy lookup returns an empty object or is unavailable. Existing records remain visible, but the form does not allow transactions that require an approved configuration. The scalar values and the database rules are unchanged.
- Institutional Configuration is explicitly marked restricted for people who can open Settings but lack policy access. The designated acceptance account can still open it; no roles or grants were changed.
- The login keeps the official branding but places university information before the sign-in form. The workspace does not mount behind the full-viewport five-second welcome. Review this on the physical iPhone again before accepting the layout.
