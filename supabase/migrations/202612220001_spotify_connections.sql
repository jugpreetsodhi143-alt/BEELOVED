-- Store only the member's public Spotify profile metadata.
-- OAuth tokens remain on-device in Android secure storage and are never written to Supabase.
create table if not exists public.spotify_connections (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  spotify_account_id text not null,
  display_name text not null default '',
  profile_url text,
  avatar_url text,
  connected_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint spotify_connections_account_id_nonempty check (char_length(spotify_account_id) between 1 and 128)
);

create unique index if not exists spotify_connections_account_id_unique
  on public.spotify_connections(spotify_account_id);

alter table public.spotify_connections enable row level security;
grant select, insert, update, delete on public.spotify_connections to authenticated;
grant all on public.spotify_connections to service_role;

create policy "members read own Spotify connection"
  on public.spotify_connections for select to authenticated
  using (user_id = (select auth.uid()));

create policy "members create own Spotify connection"
  on public.spotify_connections for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy "members update own Spotify connection"
  on public.spotify_connections for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "members disconnect own Spotify connection"
  on public.spotify_connections for delete to authenticated
  using (user_id = (select auth.uid()));
