# Attendance & Scheduling — Complete Approved Specification

**Status:** Approved product requirements; implementation is staged and must be verified against each requirement before the module is declared complete.

**Scope:** SU-IFMS Attendance & Scheduling. This is a separate module from Human Resources and Payroll.

## 1. Universal workforce coverage

Attendance & Scheduling must support every active employee registered in the Human Resources employee register, without occupational, seniority, department, or rank exclusions. This includes operational, maintenance, cleaning, security, transport, technical, laboratory, administrative, finance, procurement, academic, teaching, research, management, executive, and university leadership roles, as well as any future employee categories the university defines.

Do not limit the module to office staff, teachers, lecturers, professors, or academic employees. Employee title, rank, category, department, employment type, and schedule are distinct attributes. None of those attributes implies a fixed attendance schedule.

HR remains the source of employee identity and employment records. Attendance consumes the permitted employee and organizational information; it does not redefine the workforce register.

## 2. Two operating modes

Provide two selectable operating modes, sharing one policy-driven attendance calculation engine:

### Mode A — Automatic biometric attendance
- Receive attendance events from configured biometric devices/integrations.
- Map device identities to the correct HR employee record.
- Match each event against the employee's effective approved schedule for that date and time.
- Calculate attendance outcomes such as on-time attendance, lateness, partial-day absence, and full-day absence only when the approved rules and sufficiently complete evidence support that outcome.
- Detect duplicate events, missing punches, device outages, synchronization failures, ambiguous identity mappings, and other exceptions.
- Route uncertain or disputed results for authorized review; do not convert missing device data into an automatic absence.
- Provide device registration, connection status, synchronization history, error alerts, and employee/device mapping administration.
- Keep the integration adapter flexible for the actual device vendor, API, protocol, or intermediary service. Do not assume a particular biometric manufacturer or protocol before it is known.

### Mode B — Manual attendance
- Authorized users enter attendance, lateness, absence, and relevant sessions manually.
- Apply the same schedules, calendars, leave exemptions, approved attendance policies, calculation engine, financial policy versions, review, approval, and audit controls as Mode A.
- Record who entered, changed, submitted, approved, rejected, or corrected each item and when.

### Mode selection and change control
- Provide a university-wide default operating mode.
- Permit authorized, audited exceptions at department, group, or individual employee level when configured.
- Define and validate precedence for mode overrides; show the effective mode before recording or importing attendance.
- A mode change must not erase history, silently reclassify old attendance, or silently recalculate approved periods. Any permitted retrospective recalculation must be explicit, authorized, traceable, and retain the original result and policy version.

## 3. Fully flexible schedules and assignments

There must be no fixed or assumed university-wide timetable. Every employee must be capable of receiving a completely independent schedule, regardless of job title, rank, category, department, or profession. Two employees with the same title in the same department may have different schedules.

Support three convenient assignment methods:
1. Individual employee schedule — a fully independent schedule for one employee.
2. Department schedule — apply a shared schedule to eligible employees in a department as a shortcut.
3. Selected group schedule — apply a shared schedule to a specifically selected group as a shortcut.

Department/group schedules are conveniences, not requirements or restrictions. Administrators must always be able to assign individual schedules and exceptions. A shared schedule must never be inferred solely from two employees having the same title, rank, category, or department.

### Schedule templates and contents
Authorized users must be able to create, edit through new versions, approve, retire, and reuse schedule templates. Configurable attributes must include:
- Working days and non-working days.
- Start/end times and expected duration.
- One or multiple sessions per day, including breaks.
- Split shifts, rotating patterns, overnight shifts, and cross-midnight sessions.
- Time zone and relevant day-boundary interpretation.
- Flexible or variable schedule patterns where supported by approved policy.
- Effective start/end dates and future-dated changes.
- Schedule-specific exceptions and temporary changes.

No weekdays, times, shifts, grace periods, or schedule types are seeded as University policy. Settings that control split shifts, overnight work, overlapping assignments, rounding, breaks, or other special cases must remain unset until authorized users explicitly configure and approve them.

### Assignment precedence and lifecycle
- Individual employee assignment has highest priority.
- Selected-group assignment applies where no individual assignment overrides it.
- Department assignment applies where no individual or group assignment overrides it.
- A university-wide schedule may be offered only as an optional, explicitly configured fallback; it must not be presumed to exist or applied by default.
- If no valid schedule resolves for an employee/date, flag the employee as **Not assigned / schedule required** and block automatic absence and financial calculations for that date.
- Show assignment status such as Assigned, Not assigned, and Pending approval.
- Allow bulk assignment, selected exclusions, group assignment, individual overrides, preview of affected employees, and effective dates.
- If an individual exception is removed, resolve the employee against the remaining valid group/department assignment, if any; otherwise mark the schedule unassigned.
- Preserve historical assignments. New assignments or changes are effective-dated and approved; they must not rewrite the schedule that governed prior attendance dates.
- Validate assignments against the employee's employment dates and prevent unauthorized overlaps or ambiguous effective schedules.

## 4. Attendance matching and calculation

Use the employee's resolved, approved schedule and the relevant approved policy version for each attendance date. Never use one generic schedule for all employees.

The calculation engine must distinguish at least:
- On-time attendance.
- Late arrival.
- Early departure.
- Missing check-in or check-out.
- Partial-day absence or missed scheduled session.
- Full-day absence.
- Approved leave or other authorized exemption.
- Holiday/non-working day.
- Unassigned schedule or unresolved data.
- Device/synchronization exception and disputed record.

The university must configure grace periods, lateness thresholds, absence conditions, rounding, session rules, treatment of early departure, partial-day rules, and any other attendance criteria. All such rules are blank/unset until configured and approved. The system must not invent a threshold or classify an employee as absent merely because a punch is missing, a device is offline, or no schedule is assigned.

The system must support multiple sessions, split shifts, overnight sessions, and rotating schedules when the required policy settings explicitly enable them. It must use the schedule time zone and preserve original timestamps and source metadata.

## 5. Holidays, leave, and exemptions

- Use effective-dated, versioned holiday calendars and employee calendar assignments.
- Holiday types, date ranges, recurrence behavior, overlap handling, and calendar assignment rules must be configurable and approved; do not seed national, public, academic, or university holiday dates.
- Integrate approved leave and relevant HR absence/exemption information so valid approved leave is not treated as unexplained absence.
- Preserve the source and approval evidence for every exemption.
- Do not infer an exemption from an unapproved request.

## 6. Attendance Financial Policies — University Board configuration

Provide a dedicated **Attendance Financial Policies** page for authorized University Board-designated users and other explicitly permissioned roles.

Policies must be configurable by university-defined employee rank, job category, or other approved employee grouping. Examples may include regular employees, teaching staff, technical staff, security, administrative staff, and executive roles, but the list must be user-maintained and must not be restricted to these examples. Policy matching must be explicit, explainable, and auditable.

For each policy version, allow authorized users to configure applicable financial treatment for:
- Full-day absence.
- Partial-day absence or missed sessions.
- Lateness, distinctly from full-day absence.
- Early departure, if the university chooses to define it.
- Any other approved attendance financial event.

Support configurable calculation methods such as fixed amount, percentage, rate-based, or formula-based approaches where appropriate. The university must define the actual method and values. Do not hardcode, seed, suggest as official, or assume any monetary amount, percentage, formula, salary divisor, working-day count, rank, category, threshold, or effective date.

The system must:
- Keep policy values blank/unset until explicitly entered and approved.
- Allow policies, rates, formulas, categories, thresholds, and eligibility to change over time.
- Use effective dates and immutable policy versions.
- Require appropriate maker-checker approval and prevent self-approval.
- Show which employee category/rank and policy version matched each calculation.
- Explain the calculation inputs and steps for each proposed financial impact.
- Handle missing, conflicting, expired, or unconfigured policy as **Needs configuration/review**, never as zero deduction or an invented rate.
- Prevent overlapping or ambiguous active policy matches unless an explicit approved precedence rule resolves them.

A full-day absence and lateness must be separate event types and must not automatically receive the same financial treatment. The system should calculate lateness according to the approved method, not treat every late arrival as a full absence.

## 7. Financial results and Payroll boundary

Attendance produces an approved, auditable attendance financial-impact record for the relevant employee and pay period. It should include attendance events, absence/lateness totals, matched employee category/rank, schedule, policy version, calculation breakdown, proposed amount or adjustment, and approval status.

Payroll is a separate module. Attendance must not directly change salary records, issue payments, or post accounting journals. It should provide a controlled integration/export contract for Payroll when that separate module is authorized and implemented. Any later Payroll integration must preserve source references and prevent duplicate application.

## 8. Review, corrections, security, and audit

- Separate permissions for viewing, recording, importing, correcting, reviewing, approving, configuring schedules, managing devices, and managing financial policies.
- Keep Attendance permissions separate from HR and Payroll permissions while enforcing the necessary employee-register access checks.
- Maker-checker approval for sensitive schedule, attendance, correction, holiday, device mapping, and financial-policy operations.
- Creators/requesters cannot approve their own records or changes.
- Preserve immutable original attendance events and append-only correction/decision history.
- Record who performed each action, timestamps, reason, source, approval, and policy version.
- Apply database-enforced access controls, forced row-level security where applicable, restricted grants, server-side validation, and audit events.
- Prevent duplicate imports and duplicate employee/date records with safe idempotency and concurrency controls.
- Do not expose biometric templates or raw biometric images in ordinary application tables/logs. Store only the minimum device identifiers and event data required by the approved integration and security design; use vendor-side matching where feasible.
- Preserve evidence and history when employees, schedules, devices, policies, departments, or assignments change or become inactive.

## 9. Multilingual user experience

Provide professional English, Kurdish, and Arabic interfaces, with correct right-to-left layout for Kurdish and Arabic. Keep terminology, validation, statuses, permissions, error messages, and administrative workflows consistent across languages.

## 10. Implementation and acceptance sequence

Deliver in reviewable, tested slices without declaring the module complete prematurely:
1. Attendance foundation, policy controls, schedule templates, and effective-dated assignments.
2. Manual attendance register, review, approvals, and immutable corrections.
3. Holiday calendars and employee calendar assignments.
4. Complete individual/department/group schedule management, precedence, bulk operations, previews, and historical/future schedule changes.
5. University/department/group/employee operating-mode settings and safe mode-change history.
6. Biometric device integration framework, mapping, synchronization, duplicate handling, and exception review; complete vendor-specific connector only after device/API details are available.
7. Configurable attendance rules and transparent late/absence calculation engine.
8. Board-configurable, rank/category-based attendance financial policies and approved financial-impact records.
9. Payroll integration contract (not Payroll implementation), end-to-end security, multilingual review, regression testing, documentation, and verified source package.

Each slice must include application checks and isolated database/security regression tests. Review and merge feature branches only after checks pass. Do not deploy production database migrations as part of this development workflow without separate explicit authorization.

## 11. Completion criteria

Attendance & Scheduling is not complete until the accepted requirements above are implemented and tested end-to-end, including universal workforce coverage; independent schedules for any employee; department/group shortcuts and individual overrides; effective-dated history; both operating modes; biometric exception handling; manual entry; holiday/leave exemptions; transparent distinction between lateness and absence; blank-by-default Board-controlled financial policies; approval and audit controls; multilingual UI; and safe Payroll handoff.

A foundational PR, attendance register, or holiday-calendar delivery alone must never be described as the complete module.
