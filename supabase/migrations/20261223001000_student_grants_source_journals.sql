-- Third-party payments are tracked by Student Grants without affecting university cash.
CREATE OR REPLACE VIEW private.grant_journal_events AS
SELECT 'grant_disbursement'::text AS kind, d.id AS event_id, d.payment_date AS event_date,
       d.currency, d.amount::numeric, d.payment_channel AS dimension,
       d.payment_reference::text AS reference, NULL::uuid AS receipt_id
FROM public.student_grant_disbursements d WHERE d.payer_type = 'university';
