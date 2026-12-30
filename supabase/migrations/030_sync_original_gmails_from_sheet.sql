-- 030_sync_original_gmails_from_sheet.sql
-- Updates all members from the Form Responses 1 sheet with their original Gmail
-- (or '' blank when no Gmail was provided), fixes any email mistakenly stored
-- in `members.address`, and keeps `auth.users.email` valid for mobile login.

-- Allow multiple members/users to have '' (blank) email (and allow shared family Gmail if needed)
alter table public.members drop constraint if exists members_email_key;
alter table public.users drop constraint if exists users_email_key;
drop index if exists public.members_email_key;
drop index if exists public.users_email_key;

create index if not exists idx_members_email_lower
  on public.members (lower(email))
  where email is not null and btrim(email) <> '';

create index if not exists idx_users_email_lower
  on public.users (lower(email))
  where email is not null and btrim(email) <> '';

do $$
declare
  v_rec record;
  v_member_id uuid;
  v_uid uuid;
begin
  for v_rec in
    select * from (values
      ('7861827117', 'tatva', '', 'vardhaman so. yogi chok- surat'),
      ('8849461823', 'dharmik hareshbhai asalaliya', '', '14, bapa sitaram society, Puna simada, Yogi chowk, surat'),
      ('6354972577', 'vaghasiya aksh shaileshbhai', '', '105,devi krupa soc. Part-2 shyamdham chowk surat.'),
      ('7984290427', 'vasani kirtan', '', 'B-22,ganesh ro house, shyamdham chok, nana varachha, surat'),
      ('9898146676', 'dudhat jash kapilbhai', '', 'B-94 Tirupati society Balaji bungalows ni same, Yogi chowk, surat'),
      ('8140665681', 'dankhara dhruv manojbhai', '', '76, Saikrupa Society, oposite Sangna Society, shyamdham Chowk, surat'),
      ('9638702414', 'patel namra', '', '37,keshav park society, sarthana jakatnaka ,suart'),
      ('8320567426', 'radadiya purv dinesh bhai', 'loyadhamsuratlive@gmail.com', 'a 46 rukshmani so. kargil chok puna gam surat'),
      ('6353236498', 'koradiya ridham bharatbhai', 'jignakordiya@gmail.com', '42, bapa sitaram row house, yogichok, nana varacha, surat'),
      ('9723039817', 'savaliya kunj', 'smloyadhamsurat@gmail.com', 'bapashitaram so. yogichok surat'),
      ('8866066810', 'priyank savaliya', 'priyanksavaliya1111@gmail.com', '184, Ravidarshn sco. Yogi chowk surat'),
      ('8511844824', 'kathiriya jeel paresh bhai', 'kathiriyasangita403@gmail.com', '190 Santdevi das society sarthana jakat naka'),
      ('9213547983', 'kashhadiya darshn', 'darshankachhadiya02@gmail.com', '૮૫,બાપાસીતારામ સોસાયટી , પુના-સીમાડા રોડ, સુરત'),
      ('9586358508', 'buha parth girishbhai', 'parthbuha26@gmail.com', 'Hirabag purvi society vibhag 1se 4 D36'),
      ('8460161466', 'nirmit vastani', 'nimitvastani@gmail.com', 'Ç- 69 shakti lake city nansad  kamrej'),
      ('9274279680', 'vekariya raj gulabbhai', 'vekariyarajgulabbhai@gmail.com', 'C 63 SHAKTI LACK CITY NANSAD KAMREJ SURAT 394180'),
      ('8239238910', 'dudhat monar vipulbhai', 'monardudhat111@gmail.com', '111, sai krupa so, syamdham chowk, puna simada road, surat'),
      ('8238238910', 'dudhat monar vipulbhai', 'monardudhat111@gmail.com', '111, sai krupa so, syamdham chowk, puna simada road, surat'),
      ('9586324121', 'jogani ved kalpesh bhai', 'dharmikasalaliya26@gmail.com', 'C 88 Yoginagar yogichowk surat'),
      ('9601537732', 'kashyap yogeshbhai akoliya', 'kashyapakoliya7@gmail.com', 'L-402 Verona recidency vrajchok sarthana jalatanaka'),
      ('9998425510', 'pal kalathiya', 'palkalthiya@gmail.com', 'B.43,ganesh ro house,shyamdham chok'),
      ('9924667377', 'prince kumar chandubhai hirapara', 'prihirapara2002@gmail.com', '55, Tapi Darshan So. Near Girnar so. Nana Varachha.Surat'),
      ('7698048922', 'savaliya chirag chandubhai', 'savaliyachirag923@gmail.com', 'A104, Eden Arcon ,valak patiya ,surat'),
      ('6354112660', 'gajera aryan rameshbhai', 'rgajera511@gmail.com', 'A-56 Shreevilla residency Pasodara Surat')
    ) as t(mobile_10, name_lc, gmail, real_address)
  loop
    select m.id, coalesce(m.uid, u.id)
    into v_member_id, v_uid
    from public.members m
    left join public.users u on u.member_id = m.id
    where right(regexp_replace(coalesce(m.mobile_number, ''), '[^0-9]', '', 'g'), 10) = v_rec.mobile_10
       or lower(btrim(coalesce(m.full_name, ''))) = v_rec.name_lc
    limit 1;

    if v_member_id is not null then
      update public.members
      set
        email = v_rec.gmail,
        address = case
          when coalesce(btrim(address), '') = ''
            or address ~* '^[^@\s]+@[^@\s]+\.[^@\s]+$'
            then v_rec.real_address
          else address
        end,
        updated_at = pg_catalog.now()
      where id = v_member_id;

      if v_uid is not null then
        update public.users
        set
          email = v_rec.gmail,
          updated_at = pg_catalog.now()
        where id = v_uid;

        if v_rec.gmail <> '' and not exists (
          select 1 from auth.users au2
          where lower(au2.email) = lower(v_rec.gmail)
            and au2.id <> v_uid
        ) then
          update auth.users
          set
            email = lower(v_rec.gmail),
            updated_at = pg_catalog.now()
          where id = v_uid;
        end if;
      end if;
    end if;
  end loop;

  -- Keep any remaining synthetic @loyadham.app display emails blank
  update public.members
  set email = ''
  where lower(coalesce(email, '')) like '%@loyadham.app';

  update public.users
  set email = ''
  where role <> 'main_admin'
    and lower(coalesce(email, '')) like '%@loyadham.app';
end $$;
