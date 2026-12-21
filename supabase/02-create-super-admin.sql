-- =====================================================================
-- Create the ONE Super Admin  (run AFTER 01-schema.sql)
-- 1) Supabase Dashboard -> Authentication -> Users -> "Add user" -> "Create new user"
--    Enter your admin email + a strong password, tick "Auto Confirm User".
-- 2) Replace the email below with the SAME email and run this script.
-- 3) Then in Authentication -> Providers -> Email, switch OFF "Allow new users to sign up"
--    so nobody can register themselves. Staff are created only from the dashboard.
-- =====================================================================
insert into public.staff (user_id, email, full_name, role, permissions, active)
select id, email, 'Super Admin', 'super_admin', '{}', true
from auth.users
where lower(email) = lower('PUT-YOUR-ADMIN-EMAIL-HERE')
on conflict (user_id) do update set role = 'super_admin', active = true;

select user_id, email, role, active from public.staff;   -- should show 1 row
