-- Group membership is a controlled assignment and requires independent approval.
CREATE TABLE public.attendance_schedule_group_member_decisions(
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 membership_id uuid NOT NULL UNIQUE REFERENCES public.attendance_schedule_group_members(id) ON DELETE RESTRICT,
 decision text NOT NULL CHECK(decision IN('approved','rejected')),
 decision_note text CHECK(decision_note IS NULL OR length(decision_note)<=2000),
 decided_by uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE RESTRICT,
 decided_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.attendance_schedule_group_member_decisions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance_schedule_group_member_decisions FORCE ROW LEVEL SECURITY;
REVOKE ALL ON public.attendance_schedule_group_member_decisions FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT,INSERT ON public.attendance_schedule_group_member_decisions TO authenticated;
CREATE POLICY attendance_group_member_decisions_select ON public.attendance_schedule_group_member_decisions
 FOR SELECT TO authenticated USING(public.has_permission('attendance','view'));
CREATE POLICY attendance_group_member_decisions_insert ON public.attendance_schedule_group_member_decisions
 FOR INSERT TO authenticated WITH CHECK(public.has_permission('attendance','approve_assignments') AND decided_by=auth.uid());
CREATE OR REPLACE FUNCTION private.validate_attendance_group_member_decision()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$
DECLARE v_member public.attendance_schedule_group_members%ROWTYPE;
BEGIN
 IF auth.uid() IS NULL OR NOT public.has_permission('attendance','approve_assignments') OR NEW.decided_by<>auth.uid() THEN
  RAISE EXCEPTION 'You do not have permission to decide group membership.' USING ERRCODE='42501';
 END IF;
 SELECT * INTO v_member FROM public.attendance_schedule_group_members WHERE id=NEW.membership_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Group membership not found.'; END IF;
 IF v_member.created_by=NEW.decided_by THEN RAISE EXCEPTION 'The membership creator cannot approve or reject their own request.'; END IF;
 IF EXISTS(SELECT 1 FROM public.attendance_schedule_group_member_decisions WHERE membership_id=NEW.membership_id) THEN
  RAISE EXCEPTION 'This group membership has already been decided.';
 END IF;
 RETURN NEW;
END $$;
ALTER FUNCTION private.validate_attendance_group_member_decision() OWNER TO postgres;
REVOKE ALL ON FUNCTION private.validate_attendance_group_member_decision() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER attendance_group_member_decision_validate BEFORE INSERT ON public.attendance_schedule_group_member_decisions
 FOR EACH ROW EXECUTE FUNCTION private.validate_attendance_group_member_decision();
CREATE TRIGGER attendance_group_member_decisions_append_only BEFORE UPDATE OR DELETE ON public.attendance_schedule_group_member_decisions
 FOR EACH ROW EXECUTE FUNCTION private.prevent_attendance_shared_schedule_history_mutation();
CREATE TRIGGER attendance_group_member_decisions_audit AFTER INSERT ON public.attendance_schedule_group_member_decisions
 FOR EACH ROW EXECUTE FUNCTION public.audit_hr_record();
