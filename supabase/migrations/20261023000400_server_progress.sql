begin;
create table private.quest_catalogs (
  student_id uuid primary key references public.roster(id), catalog jsonb not null
);
create table private.action_receipts (
  student_id uuid not null references public.roster(id), action_id text not null,
  request_hash text not null, result jsonb not null, created_at timestamptz not null default now(),
  primary key(student_id,action_id)
);
create table private.quest_archives (
  student_id uuid not null references public.roster(id), track_id text not null,
  catalog jsonb not null, state jsonb not null, primary key(student_id,track_id)
);
create table public.chapter_gates (
  class_id uuid not null references public.classes(id), venue_id text not null check(length(venue_id) between 1 and 128),
  locked boolean not null, updated_at timestamptz not null default now(), primary key(class_id,venue_id)
);
alter table private.quest_catalogs enable row level security;
alter table private.action_receipts enable row level security;
alter table private.quest_archives enable row level security;
alter table public.chapter_gates enable row level security;
revoke all on private.quest_catalogs,private.action_receipts,private.quest_archives,public.chapter_gates from public,anon,authenticated;
grant select on public.chapter_gates to authenticated;
create policy gates_read on public.chapter_gates for select to authenticated
  using(private.is_admin() or private.owns_class(class_id) or private.student_in_class(class_id));

create function private.context_for_actor(actor uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare result jsonb;
begin
  select jsonb_build_object('studentId',r.id,'classId',c.id,'name',r.name,'gradeLevel',c.grade_level,
    'state',p.state,'revision',coalesce(p.revision,0),'catalog',q.catalog,
    'archives',coalesce((select jsonb_object_agg(a.track_id,jsonb_build_object('state',a.state,'catalog',a.catalog))
      from private.quest_archives a where a.student_id=r.id),'{}'::jsonb),
    'gates',coalesce((select jsonb_object_agg(g.venue_id,g.locked) from public.chapter_gates g where g.class_id=c.id),'{}'::jsonb))
    into result
  from public.enrollments e join public.roster r on r.id=e.student_id and r.class_id=e.class_id
    join public.classes c on c.id=r.class_id
    join public.profiles teacher on teacher.user_id=c.teacher_id
    join public.profiles student on student.user_id=e.user_id
    left join public.student_progress p on p.student_id=r.id
    left join private.quest_catalogs q on q.student_id=r.id
  where e.user_id=actor and e.active and r.active and r.auth_user_id=actor and c.status='active'
    and teacher.role='teacher' and teacher.active and student.role='student' and student.active;
  if result is null then raise exception 'Class access is inactive.' using errcode='42501'; end if;
  return result;
end;
$$;

create function public.server_game_context(actor uuid,action_id text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare result jsonb; receipt jsonb;
begin
  result:=private.context_for_actor(actor);
  if not private.take_rate_limit(case when action_id is null then 'track:' else 'action:' end||actor,
    case when action_id is null then 30 else 120 end) then return jsonb_build_object('error','rate_limited'); end if;
  if action_id is not null then
    select jsonb_build_object('requestHash',a.request_hash,'result',a.result) into receipt
      from private.action_receipts a where a.student_id=(result->>'studentId')::uuid and a.action_id=server_game_context.action_id;
  end if;
  return result||jsonb_build_object('receipt',receipt);
end;
$$;

create function public.server_commit_game(actor uuid,expected_revision bigint,state jsonb,catalog jsonb,
  action_id text default null,request_hash text default null,result jsonb default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare context jsonb; student uuid; old_catalog jsonb; receipt private.action_receipts;
begin
  -- Serialize actions for a student's durable identity, including device recovery.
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
    or state->>'trackId' is distinct from catalog->>'trackId' then
    raise exception 'Learning track changed.' using errcode='22023';
  end if;
  old_catalog:=context->'catalog';
  if old_catalog is not null and old_catalog<>'null'::jsonb and old_catalog->>'trackId' is distinct from catalog->>'trackId' then
    insert into private.quest_archives(student_id,track_id,catalog,state)
      values(student,old_catalog->>'trackId',old_catalog,context->'state')
      on conflict(student_id,track_id) do update set catalog=excluded.catalog,state=excluded.state;
  end if;
  insert into private.quest_catalogs(student_id,catalog) values(student,server_commit_game.catalog)
    on conflict(student_id) do update set catalog=excluded.catalog;
  insert into public.student_progress(student_id,state,revision) values(student,server_commit_game.state,expected_revision+1)
    on conflict(student_id) do update set state=excluded.state,revision=excluded.revision,updated_at=now();
  if action_id is not null then
    insert into private.action_receipts(student_id,action_id,request_hash,result)
      values(student,action_id,request_hash,result);
  end if;
  return coalesce(result,'{}'::jsonb)||jsonb_build_object('state',state);
end;
$$;

create function public.set_chapter_gate(class_id uuid,venue_id text,locked boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not private.owns_class(class_id) then raise exception 'Class access denied.' using errcode='42501'; end if;
  insert into public.chapter_gates(class_id,venue_id,locked) values(class_id,venue_id,locked)
    on conflict on constraint chapter_gates_pkey do update set locked=excluded.locked,updated_at=now();
  return jsonb_build_object('venueId',venue_id,'locked',locked);
end;
$$;

revoke all on function private.context_for_actor(uuid),public.server_game_context(uuid,text),
  public.server_commit_game(uuid,bigint,jsonb,jsonb,text,text,jsonb),public.set_chapter_gate(uuid,text,boolean)
  from public,anon,authenticated;
grant execute on function public.server_game_context(uuid,text),
  public.server_commit_game(uuid,bigint,jsonb,jsonb,text,text,jsonb) to service_role;
grant execute on function public.set_chapter_gate(uuid,text,boolean) to authenticated;
commit;
