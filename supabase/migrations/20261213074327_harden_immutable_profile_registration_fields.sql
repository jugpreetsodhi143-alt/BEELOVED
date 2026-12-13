alter table public.profiles add column if not exists profile_completed_at timestamptz;
update public.profiles set profile_completed_at = coalesce(updated_at, created_at, now())
where onboarding_complete = true and profile_completed_at is null;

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
    if new.display_name is distinct from old.display_name then new.name_last_changed_at := now(); end if;
    if new.latitude is distinct from old.latitude or new.longitude is distinct from old.longitude then new.location_updated_at := now(); end if;
    if new.onboarding_complete and old.profile_completed_at is null then new.profile_completed_at := now(); end if;
    return new;
  end if;

  if old.profile_completed_at is not null or old.onboarding_complete then
    if new.gender is distinct from old.gender then
      raise exception 'Gender cannot be changed after profile registration.' using errcode = '42501';
    end if;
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

  new.created_at := old.created_at;
  new.profile_completed_at := old.profile_completed_at;
  if old.profile_completed_at is null and new.onboarding_complete then
    new.profile_completed_at := now();
  end if;
  return new;
end;
$$;
