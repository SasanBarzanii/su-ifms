\set ON_ERROR_STOP on
BEGIN;
DO $hr_performance$
DECLARE def text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_performance_reviews'::regclass AND relrowsecurity AND relforcerowsecurity)
  OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='public.hr_performance_review_decisions'::regclass AND relrowsecurity AND relforcerowsecurity) THEN
  RAISE EXCEPTION 'Performance review tables must enforce RLS';
 END IF;
 IF has_table_privilege('authenticated','public.hr_performance_reviews','UPDATE')
  OR has_table_privilege('authenticated','public.hr_performance_reviews','DELETE')
  OR has_table_privilege('authenticated','public.hr_performance_review_decisions','UPDATE')
  OR has_table_privilege('authenticated','public.hr_performance_review_decisions','DELETE') THEN
  RAISE EXCEPTION 'Performance review history must be append-only for clients';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_performance_reviews'::regclass AND tgname='hr_performance_review_validate' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_performance_review_decisions'::regclass AND tgname='hr_performance_review_decision_validate' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Performance review validation triggers are required';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_performance_reviews'::regclass AND tgname='hr_performance_review_append_only' AND tgenabled='O')
  OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='public.hr_performance_review_decisions'::regclass AND tgname='hr_performance_review_decision_append_only' AND tgenabled='O') THEN
  RAISE EXCEPTION 'Performance review append-only triggers are required';
 END IF;
 IF NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='view_performance_reviews')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='manage_performance_reviews')
  OR NOT EXISTS(SELECT 1 FROM public.permissions WHERE module='hr' AND action='approve_performance_reviews') THEN
  RAISE EXCEPTION 'Performance review permissions are missing';
 END IF;
 SELECT pg_get_functiondef('private.validate_hr_performance_policy_options()'::regprocedure) INTO def;
 IF position('performance_review_types' in def)=0 OR position('performance_rating_scales' in def)=0 THEN
  RAISE EXCEPTION 'Performance review policy options are not validated';
 END IF;
 SELECT pg_get_functiondef('private.validate_hr_performance_review()'::regprocedure) INTO def;
 IF position('performance_review_types' in def)=0 OR position('policy_setting_id' in def)=0 OR position('period_end' in def)=0 OR position('FOR UPDATE' in def)=0 THEN
  RAISE EXCEPTION 'Performance review policy, period and employee validation are required';
 END IF;
 SELECT pg_get_functiondef('private.validate_hr_performance_review_decision()'::regprocedure) INTO def;
 IF position('v_review.created_by=NEW.decided_by' in def)=0 OR position('approve_performance_reviews' in def)=0 THEN
  RAISE EXCEPTION 'Performance review maker-checker approval is required';
 END IF;
SELECT pg_get_functiondef('public.hr_policy_options(date)'::regprocedure) INTO def;
 IF position('view_performance_reviews' in def)=0 OR position('approve_performance_reviews' in def)=0 THEN
  RAISE EXCEPTION 'Performance review users must be authorized to read HR policy options';
 END IF;
END;
$hr_performance$;
ROLLBACK;
