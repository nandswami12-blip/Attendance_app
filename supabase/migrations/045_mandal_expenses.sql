-- 045_mandal_expenses.sql
-- Mandal Seva / Prasad / Utsav Hisab Diary (Main Admin only)

create table if not exists public.mandal_expenses (
  id uuid primary key default gen_random_uuid(),
  vibhag text not null default 'A' check (vibhag in ('A', 'B')),
  entry_type text not null default 'expense' check (entry_type in ('expense', 'income')),
  category text not null default 'પ્રસાદ',
  title text not null,
  amount numeric(12,2) not null check (amount >= 0),
  entry_date date not null default current_date,
  notes text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

alter table public.mandal_expenses enable row level security;

drop policy if exists mandal_expenses_main_admin_all on public.mandal_expenses;
create policy mandal_expenses_main_admin_all on public.mandal_expenses
for all
to authenticated
using (public.current_user_role() = 'main_admin')
with check (public.current_user_role() = 'main_admin');

grant select, insert, update, delete on public.mandal_expenses to authenticated;
