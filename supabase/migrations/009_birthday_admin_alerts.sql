-- ============================================================================
-- Migration 009: 1-Day-Before Birthday Alerts for Main Admin
-- Runs safely with existing 002..008 migrations.
-- Sends an in-app notification + returns claimed rows for FCM push at >=08:00 IST
-- on the day BEFORE a member's birthday, once per member per year.
-- ============================================================================

create table if not exists public.birthday_admin_alert_logs (
  member_id uuid not null references public.members(id) on delete cascade,
  birthday_date date not null,
  sent_at timestamptz not null default now(),
  primary key (member_id, birthday_date)
);

alter table public.birthday_admin_alert_logs enable row level security;

revoke all on public.birthday_admin_alert_logs from public, anon, authenticated;
grant all privileges on public.birthday_admin_alert_logs to service_role;

create or replace function public.claim_tomorrow_birthday_alerts()
returns table (
  member_id uuid,
  full_name text,
  mobile_number text,
  vibhag text,
  birthday_date date
)
language plpgsql
security definer
set search_path = pg_catalog, pg_temp
as $$
declare
  v_ist_now timestamp;
  v_tomorrow date;
  v_target_month integer;
  v_target_day integer;
  v_rec record;
  v_dob_clean text;
  v_dob_month integer;
  v_dob_day integer;
  v_parts text[];
  v_p0 integer;
  v_p1 integer;
  v_inserted_id uuid;
begin
  v_ist_now := now() at time zone 'Asia/Kolkata';

  -- Deliver morning reminder starting 08:00 AM IST on the day before birthday
  if extract(hour from v_ist_now) < 8 then
    return;
  end if;

  v_tomorrow := (v_ist_now::date + 1);
  v_target_month := extract(month from v_tomorrow)::integer;
  v_target_day := extract(day from v_tomorrow)::integer;

  for v_rec in
    select m.id, m.full_name, m.mobile_number, coalesce(m.vibhag, 'A') as vibhag, m.date_of_birth
    from public.members m
    where m.status = 'active'
      and nullif(btrim(coalesce(m.date_of_birth, '')), '') is not null
  loop
    v_dob_clean := btrim(v_rec.date_of_birth);
    v_dob_month := null;
    v_dob_day := null;

    if v_dob_clean ~ '^\d{4}[-/]\d{1,2}[-/]\d{1,2}$' then
      v_parts := regexp_split_to_array(v_dob_clean, '[-/]');
      v_dob_month := v_parts[2]::integer;
      v_dob_day := v_parts[3]::integer;
    elsif v_dob_clean ~ '^\d{1,2}[-/]\d{1,2}[-/]\d{2,4}$' then
      v_parts := regexp_split_to_array(v_dob_clean, '[-/]');
      v_p0 := v_parts[1]::integer;
      v_p1 := v_parts[2]::integer;
      if v_p0 >= 1 and v_p0 <= 31 and v_p1 >= 1 and v_p1 <= 12 then
        v_dob_day := v_p0;
        v_dob_month := v_p1;
      elsif v_p0 >= 1 and v_p0 <= 12 and v_p1 >= 1 and v_p1 <= 31 then
        v_dob_month := v_p0;
        v_dob_day := v_p1;
      end if;
    end if;

    if v_dob_month = v_target_month and v_dob_day = v_target_day then
      insert into public.birthday_admin_alert_logs (member_id, birthday_date)
      values (v_rec.id, v_tomorrow)
      on conflict (member_id, birthday_date) do nothing
      returning birthday_admin_alert_logs.member_id into v_inserted_id;

      if v_inserted_id is not null then
        insert into public.app_notifications (title, body)
        values (
          '🎂 આવતીકાલે જન્મદિવસ: ' || v_rec.full_name,
          'આવતીકાલે (' || to_char(v_tomorrow, 'DD/MM/YYYY') || ') ' ||
            v_rec.full_name || ' (વિભાગ ' || v_rec.vibhag ||
            ') નો જન્મદિવસ છે. મોબાઈલ: ' || v_rec.mobile_number
        );

        member_id := v_rec.id;
        full_name := v_rec.full_name;
        mobile_number := v_rec.mobile_number;
        vibhag := v_rec.vibhag;
        birthday_date := v_tomorrow;
        return next;
      end if;
    end if;
  end loop;
end;
$$;

revoke all on function public.claim_tomorrow_birthday_alerts() from public, anon, authenticated;
grant execute on function public.claim_tomorrow_birthday_alerts() to service_role;
