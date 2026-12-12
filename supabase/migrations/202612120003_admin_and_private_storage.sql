-- BEELOVED private admin authorization and audit foundation.
-- No user can grant themselves an admin role. Provision admins only from a trusted SQL session.

create table if not exists public.admin_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','moderator','support')),
  granted_at timestamptz not null default now(),
  granted_by uuid references auth.users(id)
);

create table if not exists public.admin_audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid references auth.users(id),
  action text not null,
  target_user_id uuid references auth.users(id),
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

alter table public.admin_roles enable row level security;
alter table public.admin_audit_logs enable row level security;

create policy "admins can read their own role" on public.admin_roles
  for select to authenticated using (auth.uid() = user_id);

-- Deliberately no client policies for writes or reads on audit logs.
-- Trusted server-side service-role functions may write audit records.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('beeloved-profile-media', 'beeloved-profile-media', false, 10485760,
        array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

create policy "members upload into their own media folder"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'beeloved-profile-media'
  and (storage.foldername(name))[1] = auth.uid()::text
);

create policy "members read their own private media"
on storage.objects for select to authenticated
using (
  bucket_id = 'beeloved-profile-media'
  and (storage.foldername(name))[1] = auth.uid()::text
);

create policy "members delete their own private media"
on storage.objects for delete to authenticated
using (
  bucket_id = 'beeloved-profile-media'
  and (storage.foldername(name))[1] = auth.uid()::text
);

create index if not exists admin_audit_created_idx on public.admin_audit_logs(created_at desc);
create index if not exists admin_audit_target_idx on public.admin_audit_logs(target_user_id, created_at desc);
