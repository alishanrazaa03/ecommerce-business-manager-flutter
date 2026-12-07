-- Ecom Audit cloud account setup (run once in Supabase SQL Editor).
-- Each seller can access only their own row through Row Level Security.

create table if not exists public.app_user_data (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  display_name text not null default '',
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

alter table public.app_user_data enable row level security;

drop policy if exists "Users can read own app data" on public.app_user_data;
create policy "Users can read own app data"
  on public.app_user_data
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists "Users can insert own app data" on public.app_user_data;
create policy "Users can insert own app data"
  on public.app_user_data
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can update own app data" on public.app_user_data;
create policy "Users can update own app data"
  on public.app_user_data
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "Users can delete own app data" on public.app_user_data;
create policy "Users can delete own app data"
  on public.app_user_data
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);
