-- Spotify listening preferences are private to each member by default.
-- Only top artists/tracks metadata is stored; OAuth tokens remain on-device.
create table if not exists public.spotify_top_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  item_type text not null check (item_type in ('track','artist')),
  spotify_item_id text not null,
  name text not null check (char_length(name) between 1 and 200),
  artist_names text not null default '' check (char_length(artist_names) <= 500),
  spotify_url text,
  image_url text,
  position smallint not null check (position between 0 and 4),
  updated_at timestamptz not null default now(),
  unique (user_id, item_type, position),
  unique (user_id, item_type, spotify_item_id)
);

create index if not exists spotify_top_items_user_type_position_idx
  on public.spotify_top_items(user_id, item_type, position);

alter table public.spotify_top_items enable row level security;
grant select, insert, update, delete on public.spotify_top_items to authenticated;
grant all on public.spotify_top_items to service_role;

create policy "members read own Spotify top items"
  on public.spotify_top_items for select to authenticated
  using (user_id = (select auth.uid()));

create policy "members add own Spotify top items"
  on public.spotify_top_items for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy "members update own Spotify top items"
  on public.spotify_top_items for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "members delete own Spotify top items"
  on public.spotify_top_items for delete to authenticated
  using (user_id = (select auth.uid()));
