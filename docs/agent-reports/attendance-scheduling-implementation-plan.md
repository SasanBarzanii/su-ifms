# Attendance & Scheduling — implementation baseline

## Authorization and boundary

The project owner has explicitly authorized the separate **Attendance & Scheduling** module. This work is not part of Human Resources or Payroll. Payroll is out of scope and will not be started under this authorization.

The implementation uses the existing employee register as its employee identity source. It does not add employee identity duplication, payroll calculations, wage deductions, or salary effects.

## Design principles

- All institution-specific work schedules, shift definitions, weekly work patterns, time zones, grace periods, rounding rules, break treatment, attendance statuses, holiday calendars, overtime rules, lateness/absence thresholds, approval limits, and effective dates are configurable.
- Policy configuration starts empty or null. No default work week, work hours, shifts, grace periods, attendance statuses, overtime rates, holiday assumptions, or thresholds are seeded.
- Policy versions are effective-dated, approved by a different user from the draft creator, and retained as history.
- A schedule or attendance action must identify the approved policy version it relied on. Historical records retain that version reference.
- Attendance is distinct from HR employment records and from payroll. Attendance data must not silently create payroll amounts or deductions.
- Attendance corrections and approvals are auditable and maker-checker controlled. Original records are retained; corrections are appended rather than silently overwriting the history.
- All exposed tables use forced RLS and narrow grants. Server APIs verify granular permissions; database RPCs re-check permission and workflow invariants.
- Manual attendance capture is the initial supported source. Biometric devices, GPS/geofencing, mobile punch terminals, integrations, and automated payroll exports are not assumed or represented as implemented.
- EN/KU/AR UI must support correct RTL for Kurdish and Arabic.

## Delivery scope

### A. Policy and schedule foundation
- Dedicated attendance permissions, separate from hr.* and payroll.*.
- attendance.options policy template: schedule types, shift types, day/status codes, event sources, break policies, rounding methods, holiday types, workday patterns, and configurable rules. Arrays remain empty and numeric/boolean controls null until configured.
- Effective-dated, approved work-schedule definitions and shift definitions.
- Effective-dated employee schedule assignments with independent approval and immutable decision history.
- Holiday/non-working-day calendar records with explicit calendar, date range, type, and policy version; no assumed public holiday list.
- Explicit time zone and overnight-shift handling. No server-local timezone assumption.

### B. Attendance register and controls
- Daily attendance register linked to an employee, date, applicable schedule assignment and approved policy version.
- Manual check-in/check-out and authorized status entry only after the required policy options are configured.
- No automatic absence, lateness, overtime, or payable-hours calculation unless an approved policy explicitly defines the necessary inputs and calculation method.
- Period-based review and maker-checker approval where configured; no automatic closure or payroll posting.
- Duplicate-day prevention under database constraints/locking, with explicit support for split shifts only if an approved policy permits them.
- Attendance correction requests with before/after snapshots, separate approval, append-only history and audit events.
- Reports expose recorded facts and clearly distinguish calculated values from unconfigured/unavailable values.

### C. Explicit exclusions
- Payroll, salary, wage, overtime payment, allowance, deduction, final settlement or journal posting.
- Biometric, GPS, geofencing, device, facial recognition, health or sensitive biometric data.
- Automatic schedules, default workdays, default shift hours, default grace periods, default overtime, or inferred holiday calendars.
- Production database deployment. CI uses isolated databases only.

## Initial data model direction

The detailed migration design will be reviewed against the existing schema before implementation. The intended separation is:
- approved schedule and shift definitions;
- effective-dated employee schedule assignments and append-only decisions;
- configurable holiday/calendar records;
- immutable attendance event/record history;
- correction request and decision history;
- explicit period/review records only where a configured workflow requires them.

Employee references use public.hr_employees with restrictive foreign keys. The database will not copy names or employment data into a second employee master.

## Verification and acceptance

Each implementation PR must pass:
- secret scan, dependency audit, lint, typecheck, Vitest, production build, and source ZIP packaging;
- isolated Supabase migration application and SQL regression tests;
- RLS/forced-RLS and privilege checks, permission separation, maker-checker, append-only history, effective-date and duplicate/concurrency checks;
- regression checks proving no payroll tables, payroll APIs, or production database are changed.

The full module is not complete until both the schedule/policy foundation and attendance capture/review/correction workflows are implemented, tested and merged. A source ZIP will be prepared and verified when the module is complete.