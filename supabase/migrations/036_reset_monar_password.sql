-- 036_reset_monar_password.sql
-- Sets Dudhat Monar Vipulbhai's password to Mandal@123 in auth.users.

do $$
declare
  v_uid uuid;
begin
  select coalesce(m.uid, u.id)
  into v_uid
  from public.members m
  left join public.users u on u.member_id = m.id
  where right(regexp_replace(coalesce(m.mobile_number, ''), '[^0-9]', '', 'g'), 10) in ('8238238910', '8239238910')
     or lower(coalesce(m.email, '')) = 'monardudhat111@gmail.com'
     or lower(btrim(coalesce(m.full_name, ''))) = 'dudhat monar vipulbhai'
  limit 1;

  if v_uid is null then
    select id into v_uid
    from auth.users
    where lower(email) in ('monardudhat111@gmail.com', '8238238910@loyadham.app', '8239238910@loyadham.app')
    limit 1;
  end if;

  if v_uid is null then
    raise exception 'Monar auth user not found';
  end if;

  update auth.users
  set
    encrypted_password = extensions.crypt('Mandal@123', extensions.gen_salt('bf')),
    email_confirmed_at = coalesce(email_confirmed_at, pg_catalog.now()),
    updated_at = pg_catalog.now()
  where id = v_uid;
end $$;
