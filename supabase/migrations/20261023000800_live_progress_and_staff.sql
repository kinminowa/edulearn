begin;
alter table public.student_progress add column summary jsonb not null default '{}' check(jsonb_typeof(summary)='object');
create or replace function public.server_commit_game(actor uuid,expected_revision bigint,state jsonb,catalog jsonb,
  action_id text default null,request_hash text default null,result jsonb default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare context jsonb; student uuid; old_catalog jsonb; receipt private.action_receipts;
begin
  select e.student_id into student from public.enrollments e where e.user_id=actor;
  if student is null then raise exception 'Join a class first.' using errcode='42501'; end if;
  perform 1 from public.roster r where r.id=student for update;
  context:=private.context_for_actor(actor);
  if action_id is not null then
    select * into receipt from private.action_receipts a where a.student_id=student and a.action_id=server_commit_game.action_id;
    if found then
      if receipt.request_hash is distinct from request_hash then return jsonb_build_object('error','action_id_reused'); end if;
      return receipt.result||jsonb_build_object('state',context->'state');
    end if;
  end if;
  if (context->>'revision')::bigint<>expected_revision then return jsonb_build_object('error','revision_conflict'); end if;
  if jsonb_typeof(state)<>'object' or jsonb_typeof(catalog)<>'object'
    or (catalog->>'gradeLevel')::integer<>(context->>'gradeLevel')::integer
    or state->>'trackId' is distinct from catalog->>'trackId' then raise exception 'Learning track changed.' using errcode='22023'; end if;
  old_catalog:=context->'catalog';
  if old_catalog is not null and old_catalog<>'null'::jsonb and old_catalog->>'trackId' is distinct from catalog->>'trackId' then
    insert into private.quest_archives(student_id,track_id,catalog,state) values(student,old_catalog->>'trackId',old_catalog,context->'state')
      on conflict(student_id,track_id) do update set catalog=excluded.catalog,state=excluded.state;
  end if;
  insert into private.quest_catalogs(student_id,catalog) values(student,server_commit_game.catalog)
    on conflict(student_id) do update set catalog=excluded.catalog;
  insert into public.student_progress(student_id,state,revision,summary)
    values(student,server_commit_game.state,expected_revision+1,coalesce(result->'summary','{}'))
    on conflict(student_id) do update set state=excluded.state,revision=excluded.revision,summary=excluded.summary,updated_at=now();
  if action_id is not null then
    insert into private.action_receipts(student_id,action_id,request_hash,result) values(student,action_id,request_hash,result);
  end if;
  return coalesce(result,'{}'::jsonb)||jsonb_build_object('state',state);
end;
$$;

create function private.require_admin_actor(actor uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  perform 1 from public.profiles p join auth.users u on u.id=p.user_id
    where p.user_id=actor and p.active and (p.role='admin' or p.admin)
      and u.raw_app_meta_data->>'role'='admin' for share of p;
  if not found then raise exception 'Active administrator required.' using errcode='42501'; end if;
end;
$$;
create function public.server_create_teacher_profile(actor uuid,target_user uuid,display_name text,email text) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
  perform private.require_admin_actor(actor);
  if not exists(select 1 from auth.users u where u.id=target_user and lower(u.email)=lower(server_create_teacher_profile.email)
    and u.raw_app_meta_data->>'role'='teacher') then raise exception 'Teacher identity does not match.' using errcode='22023'; end if;
  insert into public.profiles(user_id,role,active,display_name,email)
    values(target_user,'teacher',true,btrim(display_name),lower(btrim(email)));
  return jsonb_build_object('uid',target_user);
end;
$$;
create function public.server_set_teacher_status(actor uuid,target_user uuid,disabled boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
  perform private.require_admin_actor(actor);
  if actor=target_user and disabled then raise exception 'You cannot disable your own administrator account.' using errcode='22023'; end if;
  update public.profiles set active=not disabled where user_id=target_user and role='teacher';
  if not found then raise exception 'Teacher not found.' using errcode='22023'; end if;
  return '{}'::jsonb;
end;
$$;
create function public.server_set_admin_role(actor uuid,target_user uuid,make_admin boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare profile public.profiles; new_role text;
begin
  perform private.require_admin_actor(actor);
  if actor=target_user and not make_admin then raise exception 'You cannot remove your own administrator role.' using errcode='22023'; end if;
  select * into profile from public.profiles where user_id=target_user for update;
  if not found or profile.role='student' or (make_admin and not profile.active) then raise exception 'Choose an active staff account.' using errcode='22023'; end if;
  new_role:=case when make_admin then 'admin' when profile.role='teacher' then 'teacher' else null end;
  update public.profiles p set admin=make_admin,active=case when not make_admin and p.role='admin' then false else p.active end where p.user_id=target_user;
  update auth.users u set raw_app_meta_data=case when new_role is null then coalesce(u.raw_app_meta_data,'{}')-'role'
    else coalesce(u.raw_app_meta_data,'{}')||jsonb_build_object('role',new_role) end where u.id=target_user;
  return jsonb_build_object('uid',target_user);
end;
$$;
revoke all on function private.require_admin_actor(uuid),public.server_create_teacher_profile(uuid,uuid,text,text),
  public.server_set_teacher_status(uuid,uuid,boolean),public.server_set_admin_role(uuid,uuid,boolean) from public,anon,authenticated;
grant execute on function public.server_create_teacher_profile(uuid,uuid,text,text),
  public.server_set_teacher_status(uuid,uuid,boolean),public.server_set_admin_role(uuid,uuid,boolean) to service_role;
commit;
