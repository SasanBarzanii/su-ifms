-- Limit audit log access to permission-filtered authenticated reads.
-- SECURITY DEFINER audit triggers continue writing as their existing owner.
REVOKE ALL PRIVILEGES ON TABLE public.audit_logs
  FROM anon, authenticated;

GRANT SELECT ON TABLE public.audit_logs
  TO authenticated;
