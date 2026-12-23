-- The baseline schema included the permission tables, but fresh installations
-- lacked these core application capabilities already present in the hosted
-- development catalog. Declare capabilities only; assign no user or role.
INSERT INTO public.permissions(module,action,description) VALUES
 ('accounting','view','View accounting, ledger, journal and account records.'),
 ('accounting','create','Create draft journal entries and account records.'),
 ('accounting','edit','Edit permitted draft journal entries and account records.'),
 ('accounting','delete','Remove eligible non-financial draft or unused records.'),
 ('accounting','approve','Independently approve and post eligible journal entries.'),
 ('accounting','close_period','Close eligible accounting periods under existing controls.'),
 ('procurement','view','View authorized procurement and supplier records.'),
 ('procurement','create','Create authorized procurement and supplier records.')
ON CONFLICT(module,action) DO NOTHING;
