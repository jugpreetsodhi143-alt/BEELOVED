-- BEELOVED feature and safety foundation (migration 2).
-- Apply only after 202612120001_initial_schema.sql in the separate BEELOVED project.

alter table public.profiles
  add column if not exists gender text,
  add column if not exists interested_in text[] not null default '{}',
  add column if not exists onboarding_complete boolean not null default false,
  add column if not exists is_verified boolean not null default false,
  add column if not exists is_suspended boolean not null default false;


create table if not exists public.profile_photos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  storage_path text not null unique,
  position smallint not null default 0 check (position between 0 and 5),
  moderation_status text not null default 'pending'
    check (moderation_status in ('pending','approved','rejected')),
  created_at timestamptz not null default now(),
  unique(user_id, position)
);

create table if not exists public.conversations (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null unique references public.matches(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 4000),
  created_at timestamptz not null default now(),
  read_at timestamptz
);

alter table public.profile_photos enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;


-- Server-enforced age and trust-state protections. Members cannot self-verify or unsuspend.
create or replace function public.guard_profile_trust_fields()
returns trigger
language plpgsql
security invoker
set search_path = public, pg_temp
as $function$
begin
  if new.onboarding_complete and new.birth_date > (current_date - interval '18 years')::date then
    raise exception 'BEELOVED is for adults aged 18 and over';
  end if;
  if auth.uid() is not null then
    if tg_op = 'INSERT' and (new.is_verified or new.is_suspended) then
      raise exception 'Verification and suspension status are controlled by administrators';
    end if;
    if tg_op = 'UPDATE' and (
      new.is_verified is distinct from old.is_verified or
      new.is_suspended is distinct from old.is_suspended
    ) then
      raise exception 'Verification and suspension status are controlled by administrators';
    end if;
  end if;
  return new;
end;
$function$;

drop trigger if exists profiles_guard_trust_fields on public.profiles;
create trigger profiles_guard_trust_fields
before insert or update on public.profiles
for each row execute function public.guard_profile_trust_fields();

-- Likes can only be created through the validated like_profile() RPC.
drop policy if exists "users can send own likes" on public.likes;

-- Members may submit new reports only; report status is managed by the admin API.
drop policy if exists "reporter can submit report" on public.reports;
create policy "reporter can submit report" on public.reports
  for insert to authenticated with check (auth.uid() = reporter_id and status = 'open');

create policy "members read own photo metadata" on public.profile_photos
  for select to authenticated using (auth.uid() = user_id);
create policy "members add pending photo metadata" on public.profile_photos
  for insert to authenticated with check (auth.uid() = user_id and moderation_status = 'pending' and storage_path like (auth.uid()::text || '/%'));
create policy "members delete own photo metadata" on public.profile_photos
  for delete to authenticated using (auth.uid() = user_id);
create or replace function public.is_blocked_pair(user_a uuid, user_b uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $function$
  select exists (select 1 from public.blocks b where
    (b.blocker_id = user_a and b.blocked_id = user_b) or
    (b.blocker_id = user_b and b.blocked_id = user_a));
$function$;
revoke all on function public.is_blocked_pair(uuid, uuid) from public;
grant execute on function public.is_blocked_pair(uuid, uuid) to authenticated;

create or replace function public.is_pair_active(user_a uuid, user_b uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $function$
  select exists (
    select 1 from public.profiles p1
    join public.profiles p2 on p2.id = user_b
    where p1.id = user_a and not p1.is_suspended and not p2.is_suspended
  ) and not public.is_blocked_pair(user_a, user_b);
$function$;
revoke all on function public.is_pair_active(uuid, uuid) from public;
grant execute on function public.is_pair_active(uuid, uuid) to authenticated;

drop policy if exists "match participants can read" on public.matches;
create policy "match participants can read" on public.matches
  for select to authenticated using (
    auth.uid() in (user_one, user_two)
    and public.is_pair_active(user_one, user_two)
  );

create policy "matched users read conversations" on public.conversations
  for select to authenticated using (
    exists (select 1 from public.matches m
      where m.id = match_id and auth.uid() in (m.user_one, m.user_two)
        and public.is_pair_active(m.user_one, m.user_two))
  );
create policy "conversation members read messages" on public.messages
  for select to authenticated using (
    exists (
      select 1 from public.conversations c
      join public.matches m on m.id = c.match_id
      where c.id = conversation_id and auth.uid() in (m.user_one, m.user_two)
        and public.is_pair_active(m.user_one, m.user_two)
    )
  );
create policy "conversation members send messages" on public.messages
  for insert to authenticated with check (
    auth.uid() = sender_id and exists (
      select 1 from public.conversations c
      join public.matches m on m.id = c.match_id
      where c.id = conversation_id and auth.uid() in (m.user_one, m.user_two)
        and public.is_pair_active(m.user_one, m.user_two)
    )
  );

create or replace function public.like_profile(target_user_id uuid)
returns table (matched boolean, conversation_id uuid)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  actor uuid := auth.uid();
  new_match_id uuid;
  new_conversation_id uuid;
  distance_km double precision;
begin
  if actor is null then raise exception 'Authentication required'; end if;
  if target_user_id is null or target_user_id = actor then raise exception 'Invalid target'; end if;
  if not exists (select 1 from profiles where id = actor and onboarding_complete and not is_suspended) then
    raise exception 'Complete onboarding before liking profiles';
  end if;
  if not exists (select 1 from profile_photos where user_id = actor and moderation_status = 'approved') then
    raise exception 'Your profile photo must be approved before you can like profiles';
  end if;
  if not exists (select 1 from profiles where id = target_user_id and onboarding_complete and not is_suspended) then
    raise exception 'Profile unavailable';
  end if;
  if not exists (select 1 from profile_photos where user_id = target_user_id and moderation_status = 'approved') then
    raise exception 'Profile unavailable';
  end if;
  select 6371.0 * acos(least(1.0, greatest(-1.0,
    cos(radians(a.latitude)) * cos(radians(t.latitude)) *
    cos(radians(t.longitude) - radians(a.longitude)) +
    sin(radians(a.latitude)) * sin(radians(t.latitude))
  ))) into distance_km
  from profiles a join profiles t on t.id = target_user_id
  where a.id = actor and a.latitude is not null and a.longitude is not null
    and t.latitude is not null and t.longitude is not null;
  if distance_km is null or distance_km > 100 then
    raise exception 'Profile unavailable';
  end if;
  if exists (select 1 from blocks b where
      (b.blocker_id = actor and b.blocked_id = target_user_id) or
      (b.blocker_id = target_user_id and b.blocked_id = actor)) then
    raise exception 'Profile unavailable';
  end if;

  insert into likes(actor_id, target_id) values (actor, target_user_id)
    on conflict (actor_id, target_id) do nothing;

  if exists (select 1 from likes l where l.actor_id = target_user_id and l.target_id = actor) then
    insert into matches(user_one, user_two)
      values (least(actor, target_user_id), greatest(actor, target_user_id))
      on conflict (user_one, user_two) do nothing
      returning id into new_match_id;
    if new_match_id is null then
      select id into new_match_id from matches
        where user_one = least(actor, target_user_id) and user_two = greatest(actor, target_user_id);
    end if;
    insert into conversations(match_id) values (new_match_id)
      on conflict (match_id) do nothing
      returning id into new_conversation_id;
    if new_conversation_id is null then
      select id into new_conversation_id from conversations where match_id = new_match_id;
    end if;
    return query select true, new_conversation_id;
  else
    return query select false, null::uuid;
  end if;
end;
$$;

revoke all on function public.like_profile(uuid) from public;
grant execute on function public.like_profile(uuid) to authenticated;

drop function if exists public.discover_profiles(integer);
create or replace function public.discover_profiles(
  result_limit integer default 20,
  max_distance_km integer default 100
)
returns table (
  id uuid, display_name text, age integer, bio text, city text,
  country_code text, is_verified boolean, photo_path text, distance_km integer
)
language sql
stable
security definer
set search_path = public, pg_temp
as $function$
  with me as (
    select latitude, longitude, is_suspended from public.profiles where id = auth.uid()
  ),
  candidates as (
    select p.id, p.display_name,
      extract(year from age(current_date, p.birth_date))::integer as age,
      p.bio, p.city, p.country_code, p.is_verified, ph.storage_path as photo_path,
      6371.0 * acos(least(1.0, greatest(-1.0,
        cos(radians(me.latitude)) * cos(radians(p.latitude)) *
        cos(radians(p.longitude) - radians(me.longitude)) +
        sin(radians(me.latitude)) * sin(radians(p.latitude))
      ))) as exact_distance_km
    from public.profiles p
    cross join me
    left join lateral (
      select pp.storage_path from public.profile_photos pp
      where pp.user_id = p.id and pp.moderation_status = 'approved'
      order by pp.position limit 1
    ) ph on true
    where auth.uid() is not null
      and not me.is_suspended
      and me.latitude is not null and me.longitude is not null
      and exists (select 1 from public.profile_photos own_photo where own_photo.user_id = auth.uid() and own_photo.moderation_status = 'approved')
      and p.id <> auth.uid()
      and p.latitude is not null and p.longitude is not null
      and p.onboarding_complete and not p.is_suspended
      and p.birth_date <= (current_date - interval '18 years')::date
      and exists (select 1 from public.profile_photos pp where pp.user_id = p.id and pp.moderation_status = 'approved')
      and public.is_pair_active(auth.uid(), p.id)
      and not exists (select 1 from public.likes l where l.actor_id = auth.uid() and l.target_id = p.id)
  )
  select candidates.id, candidates.display_name, candidates.age, candidates.bio,
    candidates.city, candidates.country_code, candidates.is_verified, candidates.photo_path,
    (round(candidates.exact_distance_km / 5.0) * 5)::integer as distance_km
  from candidates
  where candidates.exact_distance_km <= greatest(1, least(coalesce(max_distance_km, 100), 100))
  order by candidates.exact_distance_km asc
  limit greatest(1, least(coalesce(result_limit, 20), 50));
$function$;

revoke all on function public.discover_profiles(integer, integer) from public;
grant execute on function public.discover_profiles(integer, integer) to authenticated;


create or replace function public.my_matches()
returns table (
  match_id uuid, conversation_id uuid, other_user_id uuid,
  display_name text, city text, age integer, is_verified boolean,
  matched_at timestamptz
)
language sql
stable
security definer
set search_path = public, pg_temp
as $function$
  select m.id, c.id,
         case when m.user_one = auth.uid() then p2.id else p1.id end,
         case when m.user_one = auth.uid() then p2.display_name else p1.display_name end,
         case when m.user_one = auth.uid() then p2.city else p1.city end,
         extract(year from age(current_date, case when m.user_one = auth.uid() then p2.birth_date else p1.birth_date end))::integer,
         case when m.user_one = auth.uid() then p2.is_verified else p1.is_verified end,
         m.created_at
  from public.matches m
  join public.conversations c on c.match_id = m.id
  join public.profiles p1 on p1.id = m.user_one
  join public.profiles p2 on p2.id = m.user_two
  where auth.uid() is not null
    and auth.uid() in (m.user_one, m.user_two)
    and not p1.is_suspended and not p2.is_suspended
    and public.is_pair_active(m.user_one, m.user_two)
  order by m.created_at desc;
$function$;
revoke all on function public.my_matches() from public;
grant execute on function public.my_matches() to authenticated;

create index if not exists messages_conversation_created_idx
  on public.messages(conversation_id, created_at desc);
create index if not exists profile_photos_user_position_idx
  on public.profile_photos(user_id, position);
create index if not exists profiles_discovery_idx
  on public.profiles(onboarding_complete, is_suspended, created_at desc);
