# Live presentation acceptance corrections — 28 December 2026

Baseline: main `cee9f9efb0be04106b208d08e97d5b9321ed5314` (PR #86), after manually exercising all 17 main navigation tabs and all 69 report choices on a protected synthetic presentation. The observed seven issues and correction evidence are below. This release changes no schema, university policy, posted transaction or production environment.

| Finding | Correction | Verification |
| --- | --- | --- |
| UAT-01 observed session-recovery failure | Verify the same freshly signed-in account via the cookie-backed authorization endpoint before leaving login; preserve auth cookie updates on denial and redirect. Keep global sign-out and permission checks intact. | Login confirmation and proxy regressions; isolated browser sign-out, second-tab redirect and actual re-login scenario. Original live failure's exact cause is not established; verify on the corrected preview. |
| UAT-02 accounting period year NaN | Preserve textual historic fiscal identifiers rather than forcing number formatting. | Format regression including UAT-OCT26. |
| UAT-03 payroll financial event labels | Translate the four actual source event kinds in EN/KU/AR. | All four labels differ and do not fall back. |
| UAT-04 payroll document scope | Resolve the organizational unit from the authorized payroll workspace after report query succeeds; include it in print, XLSX and CSV (including empty export context). | API tests for component reports 40–42 in all three formats and forbidden unit denial. |
| UAT-05 misleading initial/refresh state | HR, attendance, grants and tuition distinguish loading, failed and confirmed-empty; attendance discards obsolete reads. | Initial rendering and existing context regression tests; targeted walkthrough still required. |
| UAT-06 English date names in Sorani GL | Use an unambiguous ISO Gregorian date when the browser lacks Sorani locale support. | Simulated missing ICU support and existing localization regression. |
| UAT-07 HR contract button label | Use localized Add employment contract and reset the relevant form. | Source inspection and targeted UI acceptance. |

Remaining gates: full CI, verified private deployment, repeated manual walkthrough. Do not report the original session failure's root cause or exhaustive production readiness merely because checks pass.
