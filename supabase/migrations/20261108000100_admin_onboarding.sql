begin;

create table public.admin_onboarding_events (
  id bigint generated always as identity primary key,
  target_user uuid references auth.users(id) on delete set null,
  target_email text not null,
  event text not null check (event in ('provisioned', 'invitation_sent', 'invitation_failed')),
  created_at timestamptz not null default now()
);
alter table public.admin_onboarding_events enable row level security;
revoke all on public.admin_onboarding_events from public, anon, authenticated;
grant select, insert on public.admin_onboarding_events to service_role;
grant usage, select on sequence public.admin_onboarding_events_id_seq to service_role;

create function public.server_provision_school_admin(target_user uuid, target_email text, display_name text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare auth_user auth.users; profile public.profiles;
begin
  if coalesce(auth.role(),'') <> 'service_role' then raise exception 'Operator provisioning only.' using errcode='42501'; end if;
  if target_email is null or lower(btrim(target_email)) !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$'
    or display_name is null or length(btrim(display_name)) not between 1 and 100 then
    raise exception 'A name and valid email are required.' using errcode='22023';
  end if;
  select * into auth_user from auth.users u where u.id=target_user for update;
  if not found or lower(auth_user.email)<>lower(btrim(target_email)) or auth_user.email_confirmed_at is null then
    raise exception 'Confirmed account identity does not match.' using errcode='22023';
  end if;
  select * into profile from public.profiles p where p.user_id=target_user for update;
  if found then
    if profile.role not in ('teacher','admin') or not profile.active
      or (profile.email is not null and lower(profile.email)<>lower(btrim(target_email))) then
      raise exception 'Only an active, matching staff account can receive administrator access.' using errcode='22023';
    end if;
    update public.profiles set admin=true where user_id=target_user;
  else
    insert into public.profiles(user_id,role,admin,active,display_name,email)
      values(target_user,'admin',true,true,btrim(display_name),lower(btrim(target_email)));
  end if;
  update auth.users set raw_app_meta_data=coalesce(raw_app_meta_data,'{}'::jsonb)||jsonb_build_object('role','admin')
    where id=target_user;
  insert into public.admin_onboarding_events(target_user,target_email,event)
    values(target_user,lower(btrim(target_email)),'provisioned');
  return jsonb_build_object('userId',target_user,'profileRole',coalesce(profile.role,'admin'),'admin',true);
end;
$$;

create function public.server_record_admin_invitation(target_user uuid, target_email text, sent boolean)
returns void language plpgsql security definer set search_path='' as $$
begin
  if coalesce(auth.role(),'') <> 'service_role' then raise exception 'Operator provisioning only.' using errcode='42501'; end if;
  if not exists(select 1 from public.profiles p join auth.users u on u.id=p.user_id
    where p.user_id=target_user and p.active and (p.role='admin' or p.admin=true)
      and u.raw_app_meta_data->>'role'='admin' and lower(u.email)=lower(btrim(target_email))) then
    raise exception 'Active administrator identity does not match.' using errcode='22023';
  end if;
  insert into public.admin_onboarding_events(target_user,target_email,event)
    values(target_user,lower(btrim(target_email)),case when sent then 'invitation_sent' else 'invitation_failed' end);
end;
$$;

revoke all on function public.server_provision_school_admin(uuid,text,text),
  public.server_record_admin_invitation(uuid,text,boolean) from public,anon,authenticated;
grant execute on function public.server_provision_school_admin(uuid,text,text),
  public.server_record_admin_invitation(uuid,text,boolean) to service_role;
commit;
