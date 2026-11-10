-- F-09 capacity: a student's pinned curriculum catalog is ~645 KB of JSON. It was sent back and
-- rewritten on every game commit even when unchanged, which saturated small database instances at
-- classroom load. student-api now passes catalog = null when it is unchanged; keep the stored one.
-- Behaviour is otherwise identical (same checks, archive rules, receipts and revision handling).
begin;
create or replace function public.server_commit_game(actor uuid,expected_revision bigint,state jsonb,catalog jsonb,
  action_id text default null,request_hash text default null,result jsonb default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare context jsonb; student uuid; old_catalog jsonb; effective_catalog jsonb; receipt private.action_receipts;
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
  old_catalog:=nullif(context->'catalog','null'::jsonb);
  -- A null catalog means "unchanged": validate against, and keep, the stored catalog.
  effective_catalog:=coalesce(server_commit_game.catalog,old_catalog);
  if jsonb_typeof(state)<>'object' or effective_catalog is null or jsonb_typeof(effective_catalog)<>'object'
    or (effective_catalog->>'gradeLevel')::integer<>(context->>'gradeLevel')::integer
    or state->>'trackId' is distinct from effective_catalog->>'trackId' then raise exception 'Learning track changed.' using errcode='22023'; end if;
  if server_commit_game.catalog is not null then
    if old_catalog is not null and old_catalog->>'trackId' is distinct from server_commit_game.catalog->>'trackId' then
      insert into private.quest_archives(student_id,track_id,catalog,state) values(student,old_catalog->>'trackId',old_catalog,context->'state')
        on conflict(student_id,track_id) do update set catalog=excluded.catalog,state=excluded.state;
    end if;
    insert into private.quest_catalogs(student_id,catalog) values(student,server_commit_game.catalog)
      on conflict(student_id) do update set catalog=excluded.catalog;
  end if;
  insert into public.student_progress(student_id,state,revision,summary)
    values(student,server_commit_game.state,expected_revision+1,coalesce(result->'summary','{}'))
    on conflict(student_id) do update set state=excluded.state,revision=excluded.revision,summary=excluded.summary,updated_at=now();
  if action_id is not null then
    insert into private.action_receipts(student_id,action_id,request_hash,result) values(student,action_id,request_hash,result);
  end if;
  return coalesce(result,'{}'::jsonb)||jsonb_build_object('state',state);
end;
$$;
commit;
