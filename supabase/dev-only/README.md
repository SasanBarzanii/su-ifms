# Local Expenses Test Role (Development Only)

This is a manual local-development helper, **not a migration**. It is not applied by Supabase migration commands, CI, or production deployments.

## Purpose

Creates or refreshes the role **Local Expenses Test Operator** with the ten permissions needed to test:

- Direct expenses, supplier invoices and reimbursements.
- Draft creation and submission.
- Approval, rejection and cancellation.
- Partial/full payment recording.
- Expense audit history.
- Supplier selection from the existing Procurement register.

## Important safety boundary

- Run this SQL only in the SQL Editor connected to the local SU-IFMS development database.
- Do not run it in the hosted Supabase project or production.
- Confirm the SQL Editor connection/project before execution.
- The script does not create users and does not assign the role to any user.
- It modifies only the role named \`Local Expenses Test Operator\` and that role's permission links.
- It is safe to execute again in the same local development database.
- The Expenses & Suppliers migration must already be applied.

## Testing maker-checker

The database intentionally prevents a user from approving an expense they created. To test the complete workflow, use two separate local test accounts:

1. Assign \`Local Expenses Test Operator\` to the account that creates and submits the expense.
2. Assign the same role to a second local test account that approves/rejects and records payment.
3. Confirm the creator cannot approve their own submitted record.

No existing university role or user is modified by this helper.
