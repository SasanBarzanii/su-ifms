-- Holiday calendar approvals use holiday_entry_id, not entry_id. The existing
-- calculation function must still resolve approved/effective evidence and leave
-- in its established order; replace only the erroneous join definition.
DO $repair$
DECLARE definition text; fixed_definition text;
BEGIN
 SELECT pg_catalog.pg_get_functiondef('public.attendance_calculate_day(uuid,date,text,jsonb,uuid[],boolean)'::regprocedure)
 INTO definition;
 IF strpos(definition,'hd.entry_id=h.id')=0 THEN
  RAISE EXCEPTION 'Expected attendance holiday calculation join was not found.';
 END IF;
 fixed_definition:=replace(definition,'hd.entry_id=h.id','hd.holiday_entry_id=h.id');
 EXECUTE fixed_definition;
END $repair$;
