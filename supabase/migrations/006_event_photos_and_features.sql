-- ============================================================================
-- Migration 006: Event Photo Albums & Mandal Daily Notice / Suvichar
-- NAND KISHOR MANDAL LOYADHAM
--
-- Additive migration only. Preserves all existing tables and data.
-- ============================================================================

-- 1. Link gallery_photos to events (nullable for general mandal photos)
alter table public.gallery_photos
  add column if not exists event_id uuid references public.events(id) on delete set null;

create index if not exists idx_gallery_photos_event_id
  on public.gallery_photos (event_id, created_at desc);

-- 2. Mandal Notice Board / Daily Suvichar
create table if not exists public.mandal_notices (
  id uuid primary key default gen_random_uuid(),
  title text not null default '',
  body text not null,
  is_active boolean not null default true,
  created_by uuid references public.users(id) on delete set null,
  created_at timestamptz not null default pg_catalog.now(),
  updated_at timestamptz not null default pg_catalog.now()
);

alter table public.mandal_notices enable row level security;

drop policy if exists "mandal_notices_read" on public.mandal_notices;
create policy "mandal_notices_read" on public.mandal_notices
for select using (auth.uid() is not null);

drop policy if exists "mandal_notices_admin_write" on public.mandal_notices;
create policy "mandal_notices_admin_write" on public.mandal_notices
for all using (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and (
      public.has_coadmin_perm('can_create_event')
      or public.has_coadmin_perm('can_edit_event')
    )
  )
)
with check (
  public.current_user_role() = 'main_admin'
  or (
    public.current_user_role() = 'co_admin'
    and (
      public.has_coadmin_perm('can_create_event')
      or public.has_coadmin_perm('can_edit_event')
    )
  )
);

-- Enable Realtime for mandal_notices and gallery_photos if publication exists
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'mandal_notices'
    ) then
      alter publication supabase_realtime add table public.mandal_notices;
    end if;
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'gallery_photos'
    ) then
      alter publication supabase_realtime add table public.gallery_photos;
    end if;
  end if;
end;
$$;
