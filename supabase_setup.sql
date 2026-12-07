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

create table if not exists public.user_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  username text unique not null,
  email text not null,
  display_name text not null default '',
  business_name text not null default '',
  phone text not null default '',
  updated_at timestamptz not null default now()
);
alter table public.user_profiles enable row level security;
grant select, insert, update, delete on public.user_profiles to authenticated;
drop policy if exists "Users can manage own profile" on public.user_profiles;
create policy "Users can manage own profile"
  on public.user_profiles for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create or replace function public.get_email_for_username(p_username text)
returns text
language sql
security definer
set search_path = public
as $$
  select email from public.user_profiles
  where lower(username) = lower(p_username)
  limit 1;
$$;
grant execute on function public.get_email_for_username(text) to anon, authenticated;

create table if not exists public.admin_users (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null
);
create table if not exists public.subscriptions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  email text not null default '',
  plan text not null default 'Free',
  status text not null default 'active',
  expires_at timestamptz,
  updated_at timestamptz not null default now()
);
alter table public.admin_users enable row level security;
alter table public.subscriptions enable row level security;
grant select on public.subscriptions to authenticated;
drop policy if exists "Users can view own subscription" on public.subscriptions;
create policy "Users can view own subscription"
  on public.subscriptions for select to authenticated
  using ((select auth.uid()) = user_id);

create or replace function public.is_admin()
returns boolean language sql security definer set search_path = public
as $$ select exists(select 1 from public.admin_users where user_id = auth.uid()); $$;

create or replace function public.admin_list_users()
returns table(user_id uuid, email text, display_name text, username text, business_name text, phone text, plan text, status text, expires_at timestamptz)
language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then raise exception 'Admin access required'; end if;
  return query
    select p.user_id, p.email, p.display_name, p.username, p.business_name, p.phone,
           coalesce(s.plan,'Free'), coalesce(s.status,'active'), s.expires_at
    from public.user_profiles p
    left join public.subscriptions s on s.user_id = p.user_id
    order by p.email;
end;
$$;

create or replace function public.admin_set_subscription(p_user_id uuid, p_plan text, p_status text, p_days int)
returns void language plpgsql security definer set search_path = public
as $$
begin
  if not public.is_admin() then raise exception 'Admin access required'; end if;
  insert into public.subscriptions(user_id,email,plan,status,expires_at,updated_at)
  select p_user_id, email, p_plan, p_status,
         case when p_days > 0 then now() + make_interval(days => p_days) else now() end,
         now()
  from public.user_profiles where user_id = p_user_id
  on conflict (user_id) do update set
    plan = excluded.plan, status = excluded.status,
    expires_at = excluded.expires_at, updated_at = now();
end;
$$;

create or replace function public.request_subscription(p_plan text)
returns void language plpgsql security definer set search_path = public
as $$
begin
  insert into public.subscriptions(user_id,email,plan,status,updated_at)
  select auth.uid(), email, p_plan, 'pending', now()
  from public.user_profiles where user_id = auth.uid()
  on conflict (user_id) do update set
    plan = excluded.plan, status = 'pending', updated_at = now();
end;
$$;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.admin_list_users() to authenticated;
grant execute on function public.admin_set_subscription(uuid,text,text,int) to authenticated;
grant execute on function public.request_subscription(text) to authenticated;

-- Admin delete/password actions run only in the admin-users Edge Function.
-- It verifies the caller's JWT and checks this table with the server-side
-- secret/service-role key. RLS stays enabled and no client policy is added.
grant select on public.admin_users to service_role;

-- Remove older direct-to-auth RPCs if a previous setup created them.
drop function if exists public.admin_delete_user(uuid);
drop function if exists public.admin_reset_password(uuid, text);
