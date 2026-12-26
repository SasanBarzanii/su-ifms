# December 26 Codex review remediation

Baseline: main `67064b3d6b43bff973c16a1415c6ddeb076bc617` (PR #80). The owner authorized correction of the ten findings in the December 26 read-only Codex review. This is a development candidate; institutional acceptance and production transition are separate.

| Review finding | Remedy and regression evidence |
|---|---|
| High — source-journal draft can use a prior filter | Invalidate loaded rows and generation eligibility on every filter edit; bind read/write scope to a revision, guard generation against unavailable or nonselected rows. |
| High — tuition report PDFs can use a prior academic year | Clear stale data on filter edits, require loaded report/year/date scope for export and pagination, preserve selected export language. |
| High — fixed asset depreciation stale response | Abort and discard superseded requests and clear stale rows immediately; bind register data to requested valuation date, page and search. |
| High — leave adjustments use another form's effective date | Independent dated policy requests for balance adjustments, accruals, carry-forward and expiry; block actions if the current lookup is incomplete or invalid. |
| Medium — expenses draft/payment policy date conflicts | Separate draft, payment and replacement date contexts, validate current selected policy options and discard superseded reads. |
| Medium — Student Grants policy requests race | Separate dated contexts with per-target request identity; register refresh does not overwrite independently selected date options. |
| Medium — installment percentages can wrongly appear as 100% | Preserve four decimal places and calculate using exact integer units, rejecting totals not exactly 100%. |
| Medium — budget, asset and accounting period registers can silently omit rows at the 1,000-row boundary | Explicit counted pages, stable ordering, searchable selection and complete budget unit labels; selected records remain identifiable across pages. |
| Medium — tuition fee precision display | Transport fee amounts as exact decimal text and avoid client-side binary floating-point formatting. |
| Medium — navigation and Settings present connection errors as missing permissions | Distinguish transport/backend outages from successfully verified empty access; fail closed with localized retry state, preserve actual authorization checks. |

Automated regression coverage accompanies the changes. The isolated PGlite PostgreSQL 17.5 rehearsal uses a synthetic Supabase-compatible authentication schema and SHA-256 compatibility function; the repository's native Supabase/PostgreSQL CI remains the authoritative full-environment check. No hosted data writes are needed for UI-only fixes. The additive budget label migration must be applied only to the designated development database after verification. All institutional values remain staff-configurable; no production data, credential, or policy is introduced.

This remediation addresses the ten identified defects, not an exhaustive manual inspection or a new production-readiness certification. Institutional-scale performance, backup/recovery, device-specific biometric integration, and official university policy/workflow acceptance remain distinct.

## Candidate validation (local)

- 907 application tests in 127 files passed after integration. The authenticated acceptance fixture now submits the exact decimal percentage string required by the validated API.
- 146 ordered migrations applied; 70 SQL regression suites passed in the isolated PostgreSQL 17.5 harness, including 1,005 budget unit labels and unauthorized read denial; all 121 public tables retain RLS.
- React interaction checks exercised stale filter results, report print parameters, policy date isolation and recovery, accurate percentage/amount presentation, and later-page selection. Chromium 390px checks cover Fixed Assets, Student Grants/Tuition and HR/Expenses in English, Sorani Kurdish and Arabic; other targeted interaction checks use actual React DOM in isolated JSDOM. These use synthetic inputs and do not assert a hosted user acceptance run.
- Complete account and unit label choices are no longer silently capped; temporarily large complete option payloads still need institutional-scale network benchmarks.
