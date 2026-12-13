-- Atomic, role-checked moderation actions for BEELOVED.
-- Apply this migration to the BEELOVED Supabase project before using the updated admin API.

-- Allow the profile trust-field trigger to distinguish authorised admins from members.
create or replace function public.guard_profile_trust_fields()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  caller_is_admin boolean := exists (
    select 1 from public.admin_roles ar where ar.user_id = auth.uid()
  );
begin
  if new.onboarding_complete and new.birth_date > (current_date - interval '18 years')::date then
    raise exception 'BEELOVED is for adults aged 18 and over';
  end if;
  if auth.uid() is not null and not caller_is_admin then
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

create or replace function public.admin_update_member(
  p_user_id uuid, p_action text, p_reason text
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  caller_role text;
  updated public.profiles%rowtype;
begin
  select role into caller_role from public.admin_roles where user_id = auth.uid();
  if caller_role is null or caller_role not in ('owner','moderator') then
    raise exception 'Administrator permission required' using errcode = '42501';
  end if;
  if p_user_id is null or length(trim(coalesce(p_reason,''))) < 3 or length(p_reason) > 500 then
    raise exception 'A valid member ID and reason are required' using errcode = '22023';
  end if;
  if p_action in ('verify','unverify') and caller_role <> 'owner' then
    raise exception 'Only the owner can change verification status' using errcode = '42501';
  end if;
  if p_action not in ('verify','unverify','suspend','unsuspend') then
    raise exception 'Unsupported member action' using errcode = '22023';
  end if;

  update public.profiles set
    is_verified = case when p_action='verify' then true when p_action='unverify' then false else is_verified end,
    is_suspended = case when p_action='suspend' then true when p_action='unsuspend' then false else is_suspended end
  where id = p_user_id returning * into updated;
  if not found then raise exception 'Member not found' using errcode = 'P0002'; end if;

  insert into public.admin_audit_logs(actor_id, action, target_user_id, details)
  values (auth.uid(), 'member_'||p_action, p_user_id, jsonb_build_object('reason',trim(p_reason)));
  return jsonb_build_object('id',updated.id,'is_verified',updated.is_verified,'is_suspended',updated.is_suspended);
end;
$function$;

create or replace function public.admin_moderate_photo(
  p_photo_id uuid, p_status text, p_reason text
) returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $function$
declare
  caller_role text;
  updated public.profile_photos%rowtype;
begin
  select role into caller_role from public.admin_roles where user_id = auth.uid();
  if caller_role is null or caller_role not in ('owner','moderator') then
    raise exception 'Moderator permission required' using errcode = '42501';
  end if;
  if p_photo_id is null or p_status not in ('approved','rejected')
     or length(trim(coalesce(p_reason,''))) < 3 or length(p_reason) > 500 then
    raise exception 'Photo ID, valid decision and reason are required' using errcode = '22023';
  end if;

  update public.profile_photos set moderation_status = p_status
  where id = p_photo_id and moderation_status = 'pending'
  returning * into updated;
  if not found then raise exception 'Pending photo not found or already reviewed' using errcode = 'P0002'; end if;

  insert into public.admin_audit_logs(actor_id, action, target_user_id, details)
  values (auth.uid(), 'photo_'||p_status, updated.user_id,
          jsonb_build_object('photo_id',updated.id,'reason',trim(p_reason)));
  return jsonb_build_object('id',updated.id,'user_id',updated.user_id,'moderation_status',updated.moderation_status);
end;
$function$;

revoke all on function public.admin_update_member(uuid,text,text) from public, anon;
revoke all on function public.admin_moderate_photo(uuid,text,text) from public, anon;
grant execute on function public.admin_update_member(uuid,text,text) to authenticated;
grant execute on function public.admin_moderate_photo(uuid,text,text) to authenticated;
