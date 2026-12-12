-- BEELOVED initial schema. Apply to a NEW, separate BEELOVED Supabase project.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 60),
  birth_date date not null,
  bio text not null default '' check (char_length(bio) <= 500),
  city text,
  country_code text,
  -- Private coordinates: never expose through public profile queries or client discovery APIs.
  latitude double precision,
  longitude double precision,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint valid_latitude check (latitude is null or latitude between -90 and 90),
  constraint valid_longitude check (longitude is null or longitude between -180 and 180)
);

create table if not exists public.likes (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid not null references public.profiles(id) on delete cascade,
  target_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique(actor_id, target_id),
  check (actor_id <> target_id)
);

create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  user_one uuid not null references public.profiles(id) on delete cascade,
  user_two uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  check (user_one < user_two),
  unique(user_one, user_two)
);

create table if not exists public.blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table if not exists public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reported_user_id uuid not null references public.profiles(id) on delete cascade,
  reason text not null check (char_length(reason) between 3 and 100),
  details text not null default '' check (char_length(details) <= 2000),
  status text not null default 'open' check (status in ('open','reviewing','resolved','dismissed')),
  created_at timestamptz not null default now(),
  check (reporter_id <> reported_user_id)
);

alter table public.profiles enable row level security;
alter table public.likes enable row level security;
alter table public.matches enable row level security;
alter table public.blocks enable row level security;
alter table public.reports enable row level security;

-- A user can create and edit only their own profile. Reads are limited to the signed-in user
-- until a safe discovery view/RPC is implemented that omits precise coordinates.
create policy "profile owner can read" on public.profiles
  for select to authenticated using (auth.uid() = id);
create policy "profile owner can insert" on public.profiles
  for insert to authenticated with check (auth.uid() = id);
create policy "profile owner can update" on public.profiles
  for update to authenticated using (auth.uid() = id) with check (auth.uid() = id);

create policy "users can read own likes" on public.likes
  for select to authenticated using (auth.uid() = actor_id or auth.uid() = target_id);
create policy "users can send own likes" on public.likes
  for insert to authenticated with check (auth.uid() = actor_id);
create policy "users can remove own likes" on public.likes
  for delete to authenticated using (auth.uid() = actor_id);

create policy "match participants can read" on public.matches
  for select to authenticated using (auth.uid() = user_one or auth.uid() = user_two);

create policy "users can read own blocks" on public.blocks
  for select to authenticated using (auth.uid() = blocker_id);
create policy "users can create own blocks" on public.blocks
  for insert to authenticated with check (auth.uid() = blocker_id);
create policy "users can remove own blocks" on public.blocks
  for delete to authenticated using (auth.uid() = blocker_id);

create policy "reporter can submit report" on public.reports
  for insert to authenticated with check (auth.uid() = reporter_id);
create policy "reporter can read own reports" on public.reports
  for select to authenticated using (auth.uid() = reporter_id);

create index if not exists likes_actor_idx on public.likes(actor_id);
create index if not exists likes_target_idx on public.likes(target_id);
create index if not exists reports_status_created_idx on public.reports(status, created_at);
