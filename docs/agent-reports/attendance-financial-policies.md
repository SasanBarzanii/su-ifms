# Attendance Financial Policies

## Purpose and authority
Attendance Financial Policies are separate from the Attendance calculation rules and from Payroll. They define the proposed financial impact of approved attendance events. University Board-designated roles are granted the dedicated `attendance.manage_financial_policies` and `attendance.approve_financial_policies` permissions through the existing role-permission system. No role name is hard-coded.

## Scope and matching
Each policy applies to one event type and one effective-dated scope:
- Individual employee
- Selected Attendance group
- Department / organisational unit
- Employee rank, matched exactly against the effective HR `position_title`
- Employee category, matched exactly against the effective HR `assignment_type`
- Optional university-wide scope

Precedence is individual employee, selected group, department, rank, category, university. A tie at the same precedence is ambiguous and must be corrected; the system does not guess. Group membership and HR assignments are resolved as effective on the event date. A shared job title alone does not define schedule or policy membership.

## Separate event policies
Policies are distinct for full-day absence, partial absence / missed sessions, late arrival and early departure. Late arrival and early departure are never treated as full-day absence. Policy event definitions are not inferred from salary or job title.

## Configurable calculation methods
- Fixed amount
- Percentage of an explicitly configured base amount
- Rate-based amount per configured minute, hour, session or day unit
- Formula-based amount using a bounded JSON expression tree

Formula nodes are numeric literals, allowlisted variables (`event_minutes`, `event_count`, `base_amount`, `rate_amount`, `percentage`, `fixed_amount`) or binary operations (`add`, `subtract`, `multiply`, `divide`, `min`, `max`). Formula depth is bounded and dynamic SQL is not used.

## Blank-by-default and approval
No amounts, percentages, base amounts, rates, formulas, currencies, rounding scales or rounding methods are seeded. Drafts may remain incomplete. Approval requires a calculation method, its method-specific values, currency code, rounding scale and rounding method, plus an approval reference. The creator cannot approve their own draft. Policies and decisions are append-only; changes require a new effective-dated version.

## Security and audit
Dedicated permissions, forced RLS, server-side scope validation, overlap protection, maker-checker, append-only history and audit events apply. The financial policy registry does not update salaries, payroll records or accounting journals. Financial-impact calculations and any later Payroll handoff remain separate controlled workflows.
