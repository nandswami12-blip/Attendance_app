-- 035_upsert_new_sheet_members_25_26.sql
-- Adds or updates rows 25 & 26 from Form Responses 1:
--   • Savani Rushit Rameshbhai (6355354777 / rushitsavani65@gmail.com)
--   • Yash kaswala (9537750232 / yashkaswala25@gmail.com)
-- Creates/links their Supabase Auth + public.users login accounts with
-- default password = last 6 digits of mobile number (354777 / 750232).

do $$
declare
  v_rec record;
  v_member_id uuid;
  v_uid uuid;
  v_next_no integer;
  v_pw text;
  v_auth_email text;
begin
  for v_rec in
    select * from (values
      (
        'Savani Rushit Rameshbhai',
        '6355354777',
        '18/01/2004',
        'A-803 kedar Hills Abrama Road Mota Varachha',
        'rushitsavani65@gmail.com',
        'https://drive.google.com/uc?export=view&id=1165CGz9LlFvdGWq3c-8IhwMcGE5EboU2',
        'ગામ: Ratanvav | જોબ & ધંધો | Digree'
      ),
      (
        'Yash kaswala',
        '9537750232',
        '16/01/2007',
        '170, Ashirwad row-house',
        'yashkaswala25@gmail.com',
        'https://drive.google.com/uc?export=view&id=1wocfbvKa-vRKdYGDOXwQ81x8V7DJbGEs',
        'ગામ: Kutana | કોલેજ | Robotic and automation engineer'
      )
    ) as t(full_name, mobile_10, dob, address, gmail, photo_url, notes)
  loop
    v_member_id := null;
    v_uid := null;
    v_pw := right(v_rec.mobile_10, 6);
    v_auth_email := lower(v_rec.gmail);

    select m.id, m.uid
    into v_member_id, v_uid
    from public.members m
    where right(regexp_replace(coalesce(m.mobile_number, ''), '[^0-9]', '', 'g'), 10) = v_rec.mobile_10
    limit 1;

    if v_member_id is null then
      select coalesce(max(member_number), 0) + 1
      into v_next_no
      from public.members;

      insert into public.members (
        member_number,
        full_name,
        mobile_number,
        email,
        address,
        date_of_birth,
        notes,
        photo_url,
        vibhag,
        status
      )
      values (
        v_next_no,
        v_rec.full_name,
        v_rec.mobile_10,
        v_auth_email,
        v_rec.address,
        v_rec.dob,
        v_rec.notes,
        v_rec.photo_url,
        'A',
        'active'
      )
      returning id into v_member_id;
    else
      update public.members
      set
        full_name = v_rec.full_name,
        email = v_auth_email,
        address = v_rec.address,
        date_of_birth = v_rec.dob,
        notes = v_rec.notes,
        photo_url = case
          when coalesce(btrim(photo_url), '') = '' then v_rec.photo_url
          else photo_url
        end,
        status = 'active',
        updated_at = pg_catalog.now()
      where id = v_member_id;
    end if;

    -- Ensure auth.users & public.users login account exists
    select id into v_uid
    from public.users
    where member_id = v_member_id
       or right(regexp_replace(coalesce(mobile_number, ''), '[^0-9]', '', 'g'), 10) = v_rec.mobile_10
    limit 1;

    if v_uid is null then
      select id into v_uid
      from auth.users
      where lower(email) = v_auth_email
      limit 1;
    end if;

    if v_uid is null then
      v_uid := gen_random_uuid();
      insert into auth.users (
        instance_id,
        id,
        aud,
        role,
        email,
        encrypted_password,
        email_confirmed_at,
        raw_app_meta_data,
        raw_user_meta_data,
        created_at,
        updated_at,
        confirmation_token,
        recovery_token,
        email_change_token_new,
        email_change
      )
      values (
        '00000000-0000-0000-0000-000000000000',
        v_uid,
        'authenticated',
        'authenticated',
        v_auth_email,
        extensions.crypt(v_pw, extensions.gen_salt('bf')),
        pg_catalog.now(),
        '{"provider":"email","providers":["email"]}'::jsonb,
        jsonb_build_object('name', v_rec.full_name, 'role', 'member'),
        pg_catalog.now(),
        pg_catalog.now(),
        '',
        '',
        '',
        ''
      );

      insert into auth.identities (
        id,
        user_id,
        identity_data,
        provider,
        provider_id,
        last_sign_in_at,
        created_at,
        updated_at
      )
      values (
        gen_random_uuid(),
        v_uid,
        jsonb_build_object('sub', v_uid::text, 'email', v_auth_email),
        'email',
        v_uid::text,
        pg_catalog.now(),
        pg_catalog.now(),
        pg_catalog.now()
      )
      on conflict do nothing;
    end if;

    insert into public.users (
      id,
      name,
      email,
      mobile_number,
      role,
      vibhag,
      member_id,
      status
    )
    values (
      v_uid,
      v_rec.full_name,
      v_auth_email,
      v_rec.mobile_10,
      'member',
      'A',
      v_member_id,
      'active'
    )
    on conflict (id) do update set
      name = excluded.name,
      email = excluded.email,
      mobile_number = excluded.mobile_number,
      member_id = excluded.member_id,
      status = 'active',
      updated_at = pg_catalog.now();

    update public.members
    set uid = v_uid
    where id = v_member_id
      and uid is null;
  end loop;
end $$;
