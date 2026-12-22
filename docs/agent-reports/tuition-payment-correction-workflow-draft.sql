
-- Tuition payment corrections: refunds, payment reversals and receipt voids.
-- Receipt voids invalidate the receipt document only; they do not reverse the payment.
INSERT INTO public.permissions(module,action,description) VALUES
 ('tuition','request_payment_corrections','Request a Tuition refund, payment reversal or receipt void'),
 ('tuition','approve_payment_corrections','Independently approve or reject Tuition payment corrections')
ON CONFLICT(module,action) DO NOTHING;

CREATE TABLE public.tuition_payment_correction_requests(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 payment_id uuid NOT NULL REFERENCES public.tuition_payments(id) ON DELETE RESTRICT,
 request_type text NOT NULL CHECK(request_type IN('refund','payment_reversal','receipt_void')),
 requested_amount numeric,
 currency text NOT NULL CHECK(length(btrim(currency))>0),
 refund_method text,
 reason_code text NOT NULL CHECK(length(btrim(reason_code)) BETWEEN 1 AND 120),
 reason_details text NOT NULL CHECK(length(btrim(reason_details)) BETWEEN 5 AND 1000),
 policy_reference text,
 supporting_document_reference text,
 settlement_evidence_reference text,
 request_date date NOT NULL DEFAULT CURRENT_DATE,
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 currency_policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 requested_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 status text NOT NULL DEFAULT 'pending' CHECK(status IN('pending','approved','rejected','cancelled')),
 reviewed_by uuid REFERENCES auth.users(id) ON DELETE RESTRICT,
 reviewed_at timestamptz,
 approval_reference varchar(120),
 rejection_reason text,
 created_at timestamptz NOT NULL DEFAULT now(),
 UNIQUE(id,payment_id),
 CHECK(
  (request_type='refund' AND requested_amount IS NOT NULL AND requested_amount>0 AND refund_method IS NOT NULL AND length(btrim(refund_method))>0)
  OR (request_type IN('payment_reversal','receipt_void') AND requested_amount IS NULL AND refund_method IS NULL)
 ),
 CHECK(
  (status IN('pending','cancelled') AND reviewed_by IS NULL AND reviewed_at IS NULL AND approval_reference IS NULL AND rejection_reason IS NULL)
  OR (status='approved' AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL AND reviewed_by<>requested_by AND approval_reference IS NOT NULL AND length(btrim(approval_reference)) BETWEEN 1 AND 120 AND rejection_reason IS NULL)
  OR (status='rejected' AND reviewed_by IS NOT NULL AND reviewed_at IS NOT NULL AND reviewed_by<>requested_by AND approval_reference IS NOT NULL AND length(btrim(approval_reference)) BETWEEN 1 AND 120 AND rejection_reason IS NOT NULL AND length(btrim(rejection_reason)) BETWEEN 5 AND 1000)
 )
);
CREATE UNIQUE INDEX tuition_payment_correction_one_pending_per_payment_idx ON public.tuition_payment_correction_requests(payment_id) WHERE status='pending';
CREATE INDEX tuition_payment_correction_requests_status_created_idx ON public.tuition_payment_correction_requests(status,created_at DESC);
CREATE INDEX tuition_payment_correction_requests_requested_by_idx ON public.tuition_payment_correction_requests(requested_by);
CREATE INDEX tuition_payment_correction_requests_reviewed_by_idx ON public.tuition_payment_correction_requests(reviewed_by);
CREATE INDEX tuition_payment_correction_requests_policy_idx ON public.tuition_payment_correction_requests(policy_setting_id);
CREATE INDEX tuition_payment_correction_requests_currency_policy_idx ON public.tuition_payment_correction_requests(currency_policy_setting_id);

CREATE TABLE public.tuition_payment_correction_events(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 payment_id uuid NOT NULL REFERENCES public.tuition_payments(id) ON DELETE RESTRICT,
 request_id uuid NOT NULL UNIQUE,
 event_type text NOT NULL CHECK(event_type IN('refund','payment_reversal','receipt_void')),
 amount numeric,
 currency text NOT NULL CHECK(length(btrim(currency))>0),
 refund_method text,
 reason_code text NOT NULL,
 reason_details text NOT NULL,
 policy_reference text,
 supporting_document_reference text,
 settlement_evidence_reference text,
 policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 currency_policy_setting_id uuid NOT NULL REFERENCES public.institutional_policy_settings(id) ON DELETE RESTRICT,
 event_date date NOT NULL DEFAULT CURRENT_DATE,
 requested_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 approved_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE RESTRICT,
 approved_at timestamptz NOT NULL DEFAULT now(),
 approval_reference varchar(120) NOT NULL CHECK(length(btrim(approval_reference)) BETWEEN 1 AND 120),
 created_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(request_id,payment_id) REFERENCES public.tuition_payment_correction_requests(id,payment_id) ON DELETE RESTRICT,
 CHECK(
  (event_type='refund' AND amount IS NOT NULL AND amount>0 AND refund_method IS NOT NULL AND length(btrim(refund_method))>0)
  OR (event_type='payment_reversal' AND amount IS NOT NULL AND amount>0 AND refund_method IS NULL)
  OR (event_type='receipt_void' AND amount IS NULL AND refund_method IS NULL)
 )
);
CREATE INDEX tuition_payment_correction_events_payment_idx ON public.tuition_payment_correction_events(payment_id,event_date DESC);
CREATE INDEX tuition_payment_correction_events_approved_by_idx ON public.tuition_payment_correction_events(approved_by);
CREATE INDEX tuition_payment_correction_events_policy_idx ON public.tuition_payment_correction_events(policy_setting_id);

ALTER TABLE public.tuition_payment_correction_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tuition_payment_correction_requests FORCE ROW LEVEL SECURITY;
ALTER TABLE public.tuition_payment_correction_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tuition_payment_correction_events FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.tuition_payment_correction_requests,public.tuition_payment_correc