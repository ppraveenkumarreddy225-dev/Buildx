-- BuildX Supabase schema + Row Level Security
-- Run this in the Supabase SQL Editor (Dashboard → SQL → New query).
-- Requires: Auth enabled (Email provider recommended).

-- ---------------------------------------------------------------------------
-- Extensions
-- ---------------------------------------------------------------------------
create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- Profiles (1:1 with auth.users)
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  username text unique,
  display_name text,
  bio text default '',
  skills text default '',
  plan text not null default 'free' check (plan in ('free', 'pro', 'ultra')),
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists profiles_username_lower_idx
  on public.profiles (lower(username))
  where username is not null;

-- Auto-create profile on signup
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, display_name, username)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'display_name', split_part(new.email, '@', 1)),
    lower(regexp_replace(coalesce(new.raw_user_meta_data->>'username', split_part(new.email, '@', 1)), '[^a-z0-9_]', '', 'g'))
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Prevent clients from granting themselves paid plans. Plan changes must be
-- performed by a trusted server-side payment webhook using the service role.
revoke update on public.profiles from authenticated;
grant update (username, display_name, bio, skills, avatar_url, updated_at)
  on public.profiles to authenticated;
revoke insert on public.profiles from authenticated;
grant insert (id, username, display_name, bio, skills, avatar_url)
  on public.profiles to authenticated;

-- ---------------------------------------------------------------------------
-- Projects
-- ---------------------------------------------------------------------------
create table if not exists public.projects (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  name text not null,
  description text default '',
  language text default 'Other',
  visibility text not null default 'private' check (visibility in ('public', 'private')),
  tags text[] default '{}',
  readme text default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists projects_owner_idx on public.projects (owner_id);
create index if not exists projects_public_idx on public.projects (visibility) where visibility = 'public';
create index if not exists projects_updated_idx on public.projects (updated_at desc);

-- File metadata (actual bytes live in Storage)
create table if not exists public.project_files (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references public.projects (id) on delete cascade,
  path text not null,
  name text not null,
  size_bytes bigint not null default 0 check (size_bytes >= 0),
  content_type text,
  created_at timestamptz not null default now(),
  unique (project_id, path)
);

create index if not exists project_files_project_idx on public.project_files (project_id);

-- ---------------------------------------------------------------------------
-- Optional: subscription ledger (for future payment webhooks)
-- ---------------------------------------------------------------------------
create table if not exists public.subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  plan text not null check (plan in ('free', 'pro', 'ultra')),
  status text not null default 'active' check (status in ('active', 'canceled', 'past_due', 'incomplete')),
  provider text,           -- e.g. 'razorpay', 'stripe'
  provider_sub_id text,
  current_period_end timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists subscriptions_user_idx on public.subscriptions (user_id);

-- ---------------------------------------------------------------------------
-- Helpers: plan limits (enforced in app + optionally via RPC)
-- ---------------------------------------------------------------------------
create or replace function public.plan_repo_limit(p text)
returns int
language sql
immutable
as $$
  select case p
    when 'pro' then 20
    when 'ultra' then 100
    else 10
  end;
$$;

create or replace function public.plan_storage_bytes(p text)
returns bigint
language sql
immutable
as $$
  select case p
    when 'pro' then 5::bigint * 1024 * 1024 * 1024
    when 'ultra' then 25::bigint * 1024 * 1024 * 1024
    else 1::bigint * 1024 * 1024 * 1024
  end;
$$;

-- Server-side repository and metadata quota checks. The plan value is
-- writable only by a trusted service-role webhook (see profile grants above).
create or replace function public.enforce_project_repo_limit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  user_plan text;
  repo_count integer;
  max_repos integer;
begin
  select coalesce(plan, 'free') into user_plan
  from public.profiles where id = new.owner_id for update;
  if user_plan is null then user_plan := 'free'; end if;
  select count(*) into repo_count
  from public.projects where owner_id = new.owner_id;
  max_repos := public.plan_repo_limit(user_plan);
  if repo_count >= max_repos then
    raise exception 'Repository limit reached for the % plan (% repositories).', user_plan, max_repos;
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_project_repo_limit_before_insert on public.projects;
create trigger enforce_project_repo_limit_before_insert
  before insert on public.projects
  for each row execute function public.enforce_project_repo_limit();

create or replace function public.enforce_project_file_storage_limit()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  project_owner uuid;
  user_plan text;
  used_bytes bigint;
  max_bytes bigint;
begin
  select owner_id into project_owner
  from public.projects where id = new.project_id;
  if project_owner is null then
    raise exception 'Project not found.';
  end if;
  select coalesce(plan, 'free') into user_plan
  from public.profiles where id = project_owner for update;
  if user_plan is null then user_plan := 'free'; end if;
  select coalesce(sum(pf.size_bytes), 0) into used_bytes
  from public.project_files pf
  join public.projects p on p.id = pf.project_id
  where p.owner_id = project_owner;
  max_bytes := public.plan_storage_bytes(user_plan);
  if used_bytes + coalesce(new.size_bytes, 0) > max_bytes then
    raise exception 'Storage limit reached for the % plan.', user_plan;
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_project_file_storage_before_insert on public.project_files;
create trigger enforce_project_file_storage_before_insert
  before insert on public.project_files
  for each row execute function public.enforce_project_file_storage_limit();

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.projects enable row level security;
alter table public.project_files enable row level security;
alter table public.subscriptions enable row level security;

-- Profiles
drop policy if exists "Public profiles are viewable by everyone" on public.profiles;
create policy "Public profiles are viewable by everyone"
  on public.profiles for select
  using (true);

drop policy if exists "Users update own profile" on public.profiles;
create policy "Users update own profile"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

drop policy if exists "Users insert own profile" on public.profiles;
create policy "Users insert own profile"
  on public.profiles for insert
  with check (auth.uid() = id);

-- Projects
drop policy if exists "Public projects readable" on public.projects;
create policy "Public projects readable"
  on public.projects for select
  using (visibility = 'public' or auth.uid() = owner_id);

drop policy if exists "Owners insert projects" on public.projects;
create policy "Owners insert projects"
  on public.projects for insert
  with check (auth.uid() = owner_id);

drop policy if exists "Owners update projects" on public.projects;
create policy "Owners update projects"
  on public.projects for update
  using (auth.uid() = owner_id)
  with check (auth.uid() = owner_id);

drop policy if exists "Owners delete projects" on public.projects;
create policy "Owners delete projects"
  on public.projects for delete
  using (auth.uid() = owner_id);

-- Project files metadata
drop policy if exists "Read files of accessible projects" on public.project_files;
create policy "Read files of accessible projects"
  on public.project_files for select
  using (
    exists (
      select 1 from public.projects p
      where p.id = project_id
        and (p.visibility = 'public' or p.owner_id = auth.uid())
    )
  );

drop policy if exists "Owners manage files" on public.project_files;
drop policy if exists "Owners insert files" on public.project_files;
create policy "Owners insert files"
  on public.project_files for insert
  with check (
    exists (
      select 1 from public.projects p
      where p.id = project_id and p.owner_id = auth.uid()
    )
  );
drop policy if exists "Owners delete files" on public.project_files;
create policy "Owners delete files"
  on public.project_files for delete
  using (
    exists (
      select 1 from public.projects p
      where p.id = project_id and p.owner_id = auth.uid()
    )
  );

-- Subscriptions: user can read own; writes only via service role / webhook
drop policy if exists "Users read own subscriptions" on public.subscriptions;
create policy "Users read own subscriptions"
  on public.subscriptions for select
  using (auth.uid() = user_id);

-- ---------------------------------------------------------------------------
-- Notes
-- ---------------------------------------------------------------------------
-- 1. Never put the service_role key in frontend code.
-- 2. Plan upgrades: after a verified payment webhook, update profiles.plan
--    and insert/update subscriptions using the service role.
-- 3. Frontend still enforces limits for UX; RLS + optional RPC should
--    enforce them server-side for production.
