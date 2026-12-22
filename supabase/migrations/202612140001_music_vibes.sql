-- BEELOVED Vibes: playlists, collaboration, provider links and chat shares.
-- BEELOVED stores music metadata and authorised links, not copyrighted audio files.
create table if not exists public.music_tracks (
  id uuid primary key default gen_random_uuid(),
  submitted_by uuid not null references public.profiles(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 160),
  artist text not null default '' check (char_length(artist) <= 160),
  external_url text not null check (external_url ~ '^https://'),
  created_at timestamptz not null default now()
);
create table if not exists public.music_playlists (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 80),
  description text not null default '' check (char_length(description) <= 500),
  visibility text not null default 'private' check (visibility in ('private','shared','collaborative')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.playlist_members (
  id uuid primary key default gen_random_uuid(),
  playlist_id uuid not null references public.music_playlists(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'viewer' check (role in ('owner','editor','viewer')),
  status text not null default 'invited' check (status in ('invited','accepted')),
  invited_by uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  accepted_at timestamptz,
  unique (playlist_id, user_id),
  check ((status = 'invited' and accepted_at is null) or (status = 'accepted' and accepted_at is not null))
);
create table if not exists public.playlist_tracks (
  id uuid primary key default gen_random_uuid(),
  playlist_id uuid not null references public.music_playlists(id) on delete cascade,
  track_id uuid not null references public.music_tracks(id) on delete cascade,
  added_by uuid not null references public.profiles(id) on delete cascade,
  position integer not null default 0 check (position >= 0),
  created_at timestamptz not null default now(),
  unique (playlist_id, track_id)
);
create table if not exists public.profile_music (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  track_id uuid not null references public.music_tracks(id) on delete cascade,
  position smallint not null default 0 check (position between 0 and 4),
  created_at timestamptz not null default now(),
  unique (user_id, track_id), unique (user_id, position)
);
create table if not exists public.music_shares (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  track_id uuid references public.music_tracks(id) on delete cascade,
  playlist_id uuid references public.music_playlists(id) on delete cascade,
  note text not null default '' check (char_length(note) <= 300),
  created_at timestamptz not null default now(),
  check (num_nonnulls(track_id, playlist_id) = 1)
);
create table if not exists public.music_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  track_id uuid references public.music_tracks(id) on delete cascade,
  playlist_id uuid references public.music_playlists(id) on delete cascade,
  reason text not null check (char_length(reason) between 3 and 100),
  details text not null default '' check (char_length(details) <= 1000),
  status text not null default 'open' check (status in ('open','reviewing','resolved','dismissed')),
  created_at timestamptz not null default now(),
  check (num_nonnulls(track_id, playlist_id) = 1)
);

create index if not exists music_playlists_owner_created_idx on public.music_playlists(owner_id, created_at desc);
create index if not exists playlist_members_user_status_idx on public.playlist_members(user_id, status);
create index if not exists playlist_tracks_order_idx on public.playlist_tracks(playlist_id, position);
create index if not exists music_shares_conversation_created_idx on public.music_shares(conversation_id, created_at desc);
create index if not exists music_reports_status_created_idx on public.music_reports(status, created_at desc);

alter table public.music_tracks enable row level security;
alter table public.music_playlists enable row level security;
alter table public.playlist_members enable row level security;
alter table public.playlist_tracks enable row level security;
alter table public.profile_music enable row level security;
alter table public.music_shares enable row level security;
alter table public.music_reports enable row level security;

-- New Supabase projects may require explicit Data API grants for every new table.
grant select, insert, update, delete on public.music_tracks, public.music_playlists,
  public.playlist_members, public.playlist_tracks, public.profile_music to authenticated;
grant select, insert on public.music_shares to authenticated;
grant insert on public.music_reports to authenticated;
grant all on public.music_tracks, public.music_playlists, public.playlist_members,
  public.playlist_tracks, public.profile_music, public.music_shares, public.music_reports to service_role;

create policy "authenticated members browse music links" on public.music_tracks
  for select to authenticated using (true);
create policy "members add own music links" on public.music_tracks
  for insert to authenticated with check (submitted_by = (select auth.uid()));
create policy "submitters update own music links" on public.music_tracks
  for update to authenticated using (submitted_by = (select auth.uid()))
  with check (submitted_by = (select auth.uid()));
create policy "submitters delete own music links" on public.music_tracks
  for delete to authenticated using (submitted_by = (select auth.uid()));

-- Private SECURITY DEFINER helpers avoid recursive RLS policy lookups.
-- They expose only boolean access decisions and always bind the decision to auth.uid().
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create or replace function private.can_access_music_playlist(target_playlist_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and (
    exists (select 1 from public.music_playlists p
      where p.id = target_playlist_id and p.owner_id = (select auth.uid()))
    or exists (select 1 from public.playlist_members pm
      where pm.playlist_id = target_playlist_id and pm.user_id = (select auth.uid())
        and pm.status = 'accepted')
  );
$$;

create or replace function private.can_manage_music_playlist(target_playlist_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and (
    exists (select 1 from public.music_playlists p
      where p.id = target_playlist_id and p.owner_id = (select auth.uid()))
    or exists (select 1 from public.playlist_members pm
      where pm.playlist_id = target_playlist_id and pm.user_id = (select auth.uid())
        and pm.role = 'editor' and pm.status = 'accepted')
  );
$$;

create or replace function private.can_invite_to_music_playlist(target_playlist_id uuid, invite_role text)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.music_playlists p
    where p.id = target_playlist_id
      and ((p.visibility = 'shared' and invite_role = 'viewer')
        or (p.visibility = 'collaborative' and invite_role in ('viewer','editor')))
      and (
        p.owner_id = (select auth.uid())
        or exists (select 1 from public.playlist_members pm
          where pm.playlist_id = p.id and pm.user_id = (select auth.uid())
            and pm.role = 'editor' and pm.status = 'accepted')
      )
  );
$$;

create or replace function private.is_music_playlist_owner(target_playlist_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.music_playlists p
    where p.id = target_playlist_id and p.owner_id = (select auth.uid())
  );
$$;

revoke all on function private.can_access_music_playlist(uuid) from public;
revoke all on function private.can_manage_music_playlist(uuid) from public;
revoke all on function private.can_invite_to_music_playlist(uuid,text) from public;
revoke all on function private.is_music_playlist_owner(uuid) from public;
grant execute on function private.can_access_music_playlist(uuid) to authenticated;
grant execute on function private.can_manage_music_playlist(uuid) to authenticated;
grant execute on function private.can_invite_to_music_playlist(uuid,text) to authenticated;
grant execute on function private.is_music_playlist_owner(uuid) to authenticated;

create policy "members read accessible playlists" on public.music_playlists
  for select to authenticated using (
    owner_id = (select auth.uid())
    or exists (select 1 from public.playlist_members pm where pm.playlist_id = music_playlists.id and pm.user_id = (select auth.uid()))
    or exists (
      select 1 from public.music_shares ms
      join public.conversations c on c.id = ms.conversation_id
      join public.matches m on m.id = c.match_id
      where ms.playlist_id = music_playlists.id
        and (m.user_one = (select auth.uid()) or m.user_two = (select auth.uid()))
        and public.is_pair_active(m.user_one,m.user_two)
    )
  );
create policy "members create own playlists" on public.music_playlists
  for insert to authenticated with check (owner_id = (select auth.uid()));
create policy "owners update playlists" on public.music_playlists
  for update to authenticated using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));
create policy "owners delete playlists" on public.music_playlists
  for delete to authenticated using (owner_id = (select auth.uid()));

create policy "members read their invitations" on public.playlist_members
  for select to authenticated using (user_id = (select auth.uid()) or invited_by = (select auth.uid()));
create policy "matched members can invite collaborators" on public.playlist_members
  for insert to authenticated with check (
    invited_by = (select auth.uid()) and user_id <> (select auth.uid())
    and role in ('editor','viewer') and status = 'invited' and accepted_at is null
    and private.can_invite_to_music_playlist(playlist_members.playlist_id, playlist_members.role)
    and exists (
      select 1 from public.matches m
      where ((m.user_one = (select auth.uid()) and m.user_two = playlist_members.user_id)
          or (m.user_two = (select auth.uid()) and m.user_one = playlist_members.user_id))
        and public.is_pair_active(m.user_one,m.user_two)
    )
  );

create or replace function public.protect_playlist_membership()
returns trigger language plpgsql security invoker set search_path = public, pg_temp as $$
begin
  if auth.uid() is not null and (
    new.playlist_id is distinct from old.playlist_id
    or new.user_id is distinct from old.user_id
    or new.role is distinct from old.role
    or new.invited_by is distinct from old.invited_by
  ) then
    raise exception 'Playlist membership identity and role cannot be changed by members';
  end if;
  return new;
end;
$$;
drop trigger if exists protect_playlist_membership_fields on public.playlist_members;
create trigger protect_playlist_membership_fields before update on public.playlist_members
for each row execute function public.protect_playlist_membership();

create policy "invitees accept playlist invitations" on public.playlist_members
  for update to authenticated using (user_id = (select auth.uid()) and status = 'invited')
  with check (user_id = (select auth.uid()) and status = 'accepted' and accepted_at is not null);
create policy "members or owners remove playlist membership" on public.playlist_members
  for delete to authenticated using (
    (user_id = (select auth.uid()) and role <> 'owner')
    or (private.is_music_playlist_owner(playlist_members.playlist_id) and user_id <> (select auth.uid()))
  );

create policy "playlist members read songs" on public.playlist_tracks
  for select to authenticated using (
    private.can_access_music_playlist(playlist_tracks.playlist_id)
    or exists (
      select 1 from public.music_shares ms
      join public.conversations c on c.id = ms.conversation_id
      join public.matches m on m.id = c.match_id
      where ms.playlist_id = playlist_tracks.playlist_id
        and (m.user_one = (select auth.uid()) or m.user_two = (select auth.uid()))
        and public.is_pair_active(m.user_one,m.user_two)
    )
  );
create policy "playlist editors add songs" on public.playlist_tracks
  for insert to authenticated with check (
    added_by = (select auth.uid()) and private.can_manage_music_playlist(playlist_tracks.playlist_id)
  );
create policy "playlist editors reorder songs" on public.playlist_tracks
  for update to authenticated using (private.can_manage_music_playlist(playlist_tracks.playlist_id))
  with check (private.can_manage_music_playlist(playlist_tracks.playlist_id));
create policy "playlist editors remove songs" on public.playlist_tracks
  for delete to authenticated using (private.can_manage_music_playlist(playlist_tracks.playlist_id));

create policy "members view profile music" on public.profile_music
  for select to authenticated using (true);
create policy "members add own profile music" on public.profile_music
  for insert to authenticated with check (user_id = (select auth.uid()));
create policy "members remove own profile music" on public.profile_music
  for delete to authenticated using (user_id = (select auth.uid()));

create policy "matched chat members read music shares" on public.music_shares
  for select to authenticated using (
    exists (select 1 from public.conversations c join public.matches m on m.id = c.match_id
      where c.id = music_shares.conversation_id
        and (m.user_one = (select auth.uid()) or m.user_two = (select auth.uid()))
        and public.is_pair_active(m.user_one,m.user_two))
  );
create policy "matched chat members share music" on public.music_shares
  for insert to authenticated with check (
    sender_id = (select auth.uid())
    and exists (select 1 from public.conversations c join public.matches m on m.id = c.match_id
      where c.id = music_shares.conversation_id
        and (m.user_one = (select auth.uid()) or m.user_two = (select auth.uid()))
        and public.is_pair_active(m.user_one,m.user_two))
    and (
      (track_id is not null and exists (select 1 from public.music_tracks t where t.id = music_shares.track_id))
      or (playlist_id is not null and private.can_access_music_playlist(music_shares.playlist_id))
    )
  );

create policy "members report music" on public.music_reports
  for insert to authenticated with check (reporter_id = (select auth.uid()));
