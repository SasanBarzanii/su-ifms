# Attendance Financial Rounding

Financial policy versions may optionally specify a rounding scale and rounding method independently for each attendance event rule, including additional custom events. Both fields are blank by default and must be supplied together when rounding is configured.

Supported scales are zero through six decimal places, matching the precision retained by the financial impact amount column. Supported methods are:
- `half_up`
- `truncate`
- `ceiling`
- `floor`

The approved rule is copied into the financial impact's immutable rule snapshot. A database trigger applies rounding before the impact is stored and preserves the pre-rounded amount and rounding details in the immutable calculation breakdown. If no rounding is configured, the calculation retains the full supported numeric precision; no university-wide rounding convention is assumed.

The rule applies to fixed, percentage, rate-based and formula-based calculations. Custom event rules use the same validation and rounding path. The UI also exposes an hourly quantity unit alongside day, session and minute.
