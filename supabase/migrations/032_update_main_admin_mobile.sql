-- 032_update_main_admin_mobile.sql
-- Updates the Main Admin's default placeholder mobile number (9999999999)
-- to the original mobile number (9586817221) so Admin Login, Settings,
-- and Main Admin Contact all use 9586817221.

update public.users
set
  mobile_number = '9586817221',
  updated_at = pg_catalog.now()
where role = 'main_admin'
  and (
    coalesce(btrim(mobile_number), '') = ''
    or btrim(mobile_number) = '9999999999'
  );
