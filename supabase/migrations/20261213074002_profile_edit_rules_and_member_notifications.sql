alter table public.profiles
  add column if not exists name_last_changed_at timestamptz,
  add column if not exists location_updated_at timestamptz;

update public.profiles
set name_last_changed_at = coalesce(name_last_changed_at, created_at, now()),
    location_updated_at = coalesce(location_updated_at, updated_at, created_at, now())
where name_last_changed_at is null or location_updated_at is null;

alter table public.profiles
  alter column name_last_changed_at set default now(),
  alter column location_updated_at set default now();

create or replace function public.enforce_member_profile_rules()
returns trigger
language plpgsql
set search_path = public
as $$
declare
  v_is_admin boolean := false;
begin
  if auth.uid() is not null then
    select exists (
      select 1 from public.admin_roles ar
      where ar.user_id = auth.uid() and ar.role in ('owner','moderator')
    ) into v_is_admin;
  end if;

  if v_is_admin then
    if new.display_name is distinct from old.display_name then
      new.name_last_changed_at := now();
    end if;
    if new.latitude is distinct from old.latitude or new.longitude is distinct from old.longitude then
      new.location_updated_at := now();
    end if;
    return new;
  end if;

  if new.gender is distinct from old.gender and old.onboarding_complete then
    raise exception 'Gender cannot be changed after profile registration.' using errcode = '42501';
  end if;

  if new.display_name is distinct from old.display_name then
    if now() < coalesce(old.name_last_changed_at, old.created_at, now()) + interval '45 days' then
      raise exception 'Your name is locked for 45 days after registration or your last name change.' using errcode = '42501';
    end if;
    new.name_last_changed_at := now();
  else
    new.name_last_changed_at := coalesce(old.name_last_changed_at, old.created_at, now());
  end if;

  if (new.city is distinct from old.city or new.country_code is distinct from old.country_code)
     and new.latitude is not distinct from old.latitude
     and new.longitude is not distinct from old.longitude then
    raise exception 'Location can only be updated from your device location.' using errcode = '42501';
  end if;

  if new.latitude is distinct from old.latitude or new.longitude is distinct from old.longitude then
    new.location_updated_at := now();
  else
    new.location_updated_at := old.location_updated_at;
  end if;
  return new;
end;
$$;

drop trigger if exists enforce_member_profile_rules on public.profiles;
create trigger enforce_member_profile_rules
before update on public.profiles
for each row execute function public.enforce_member_profile_rules();

create table if not exists public.member_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 120),
  body text not null check (char_length(body) between 1 and 2000),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists member_notifications_user_created_idx
  on public.member_notifications(user_id, created_at desc);
alter table public.member_notifications enable row level security;
revoke all on public.member_notifications from anon;
grant select, update on public.member_notifications to authenticated;
drop policy if exists "members read own notifications" on public.member_notifications;
create policy "members read own notifications" on public.member_notifications
for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists "members mark own notifications read" on public.member_notifications;
create policy "members mark own notifications read" on public.member_notifications
for update to authenticated using ((select auth.uid()) = user_id)
with check ((select auth.uid()) = user_id);
drop policy if exists "admins send member notifications" on public.member_notifications;
create policy "admins send member notifications" on public.member_notifications
for insert to authenticated
with check (
  created_by = (select auth.uid())
  and exists (
    select 1 from public.admin_roles ar
    where ar.user_id = (select auth.uid()) and ar.role in ('owner','moderator','support')
  )
);
