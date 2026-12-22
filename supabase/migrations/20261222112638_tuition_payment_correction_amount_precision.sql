
ALTER TABLE public.tuition_payment_correction_requests
 ADD CONSTRAINT tuition_payment_correction_requested_amount_precision_check
 CHECK (requested_amount IS NULL OR requested_amount=round(requested_amount,2));
ALTER TABLE public.tuition_payment_correction_events
 ADD CONSTRAINT tuition_payment_correction_event_amount_precision_check
 CHECK (amount IS NULL OR amount=round(amount,2));
