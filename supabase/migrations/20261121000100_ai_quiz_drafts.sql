-- Phase 2: AI quiz generator. "AI drafts, teacher approves."
-- Every AI output is stored as a draft owned by one teacher and one class. Students never see
-- drafts; publishing goes through public.save_classwork, so answer keys end up in the existing
-- private.classwork_questions table and are stripped from the student DTO exactly as before.
-- Model calls happen only in the ai-api Edge Function; usage is reserved atomically here first.
begin;

create table public.ai_quiz_drafts (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.classes(id),
  teacher_id uuid not null references public.profiles(user_id),
  title text not null check(length(btrim(title)) between 1 and 200),
  status text not null default 'draft' check(status in('draft','published','discarded')),
  -- {kind:'pdf'|'docx'|'text'|'topic', name?, chars}
  source jsonb not null default '{}' check(jsonb_typeof(source)='object'),
  -- {count, types[], difficulty}
  settings jsonb not null default '{}' check(jsonb_typeof(settings)='object'),
  items jsonb not null default '[]' check(jsonb_typeof(items)='array' and jsonb_array_length(items)<=30),
  -- Extracted lesson text, kept so per-item regeneration (and Phase 3 lessons) reuse one upload.
  source_text text not null default '' check(length(source_text)<=60000),
  provider text not null check(length(provider) between 1 and 80),
  published_work_id uuid references public.classwork(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index ai_quiz_drafts_class on public.ai_quiz_drafts(class_id, created_at desc);
alter table public.ai_quiz_drafts enable row level security;
revoke all on public.ai_quiz_drafts from public, anon, authenticated;
grant select on public.ai_quiz_drafts to authenticated;
-- Owning teacher (and admins) only. Drafts contain answer keys: students have no policy at all.
create policy ai_quiz_drafts_owner on public.ai_quiz_drafts for select to authenticated
  using((teacher_id=auth.uid() and private.owns_class(class_id)) or private.is_admin());

-- Daily usage counters. day is the school's local date (Asia/Manila).
create table private.ai_usage (
  user_id uuid not null, day date not null, kind text not null,
  used integer not null default 0 check(used>=0),
  primary key(user_id, day, kind)
);
alter table private.ai_usage enable row level security;
revoke all on private.ai_usage from public, anon, authenticated;

-- Which per-user counter a kind of use draws from. Teacher-initiated drafting shares one daily
-- allowance ('all'); background grading and scheduled reports have their own counters so they
-- never use up a teacher's allowance. Everything also counts toward the school-wide cap.
create function private.ai_bucket(usage_kind text) returns text
language sql immutable set search_path='' as $$
  select case when usage_kind in('grade','report') then usage_kind else 'all' end;
$$;

-- Atomically reserves one generation for the actor and for the whole school.
-- Concurrent requests serialize on the counter rows, so the limit cannot be exceeded.
create function public.server_ai_reserve(actor uuid, usage_kind text, per_user integer, per_school integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare today date:=(now() at time zone 'Asia/Manila')::date; school_used integer; user_used integer;
  school uuid:='00000000-0000-0000-0000-000000000000'; bucket text:=private.ai_bucket(usage_kind);
begin
  if usage_kind not in('quiz','item','lesson','grade','insight','report') then raise exception 'Unknown AI usage kind.' using errcode='22023'; end if;
  insert into private.ai_usage(user_id,day,kind,used) values(school,today,'all',1)
    on conflict on constraint ai_usage_pkey do update set used=private.ai_usage.used+1 where private.ai_usage.used<per_school
    returning used into school_used;
  if school_used is null then return jsonb_build_object('error','school_daily_limit','limit',per_school); end if;
  insert into private.ai_usage(user_id,day,kind,used) values(actor,today,bucket,1)
    on conflict on constraint ai_usage_pkey do update set used=private.ai_usage.used+1 where private.ai_usage.used<per_user
    returning used into user_used;
  if user_used is null then
    -- Give the school slot back: this request will not run.
    update private.ai_usage set used=used-1 where user_id=school and day=today and kind='all';
    return jsonb_build_object('error','daily_limit','limit',per_user);
  end if;
  return jsonb_build_object('used',user_used,'limit',per_user,'remaining',per_user-user_used);
end;
$$;

-- Refund after a provider failure, so outages do not burn a daily allowance.
create function public.server_ai_release(actor uuid, usage_kind text default 'quiz')
returns void language plpgsql security definer set search_path='' as $$
declare today date:=(now() at time zone 'Asia/Manila')::date;
begin
  update private.ai_usage set used=greatest(used-1,0) where day=today
    and ((user_id=actor and kind=private.ai_bucket(usage_kind)) or (user_id='00000000-0000-0000-0000-000000000000' and kind='all'));
end;
$$;

create function public.ai_usage_today() returns jsonb
language sql stable security definer set search_path='' as $$
  select jsonb_build_object('used',coalesce((select used from private.ai_usage
    where user_id=auth.uid() and kind='all' and day=(now() at time zone 'Asia/Manila')::date),0));
$$;

-- Teacher edits to a draft (text, choices, answer, explanation, delete). Validated on publish.
create function public.save_ai_quiz_draft(draft_id uuid, title text, items jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare draft public.ai_quiz_drafts;
begin
  select * into draft from public.ai_quiz_drafts d where d.id=draft_id for update;
  if not found or draft.teacher_id<>auth.uid() or not private.owns_class(draft.class_id) then
    raise exception 'Draft access denied.' using errcode='42501'; end if;
  if draft.status<>'draft' then raise exception 'This quiz was already published or discarded.' using errcode='22023'; end if;
  if jsonb_typeof(items) is distinct from 'array' or jsonb_array_length(items)>30 then
    raise exception 'A draft holds up to 30 items.' using errcode='22023'; end if;
  if length(btrim(coalesce(title,''))) not between 1 and 200 then raise exception 'Enter a quiz title.' using errcode='22023'; end if;
  update public.ai_quiz_drafts d set title=btrim(save_ai_quiz_draft.title),items=save_ai_quiz_draft.items,updated_at=now()
    where d.id=draft.id;
  return jsonb_build_object('draftId',draft.id,'items',jsonb_array_length(items));
end;
$$;

create function public.discard_ai_quiz_draft(draft_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare draft public.ai_quiz_drafts;
begin
  select * into draft from public.ai_quiz_drafts d where d.id=draft_id for update;
  if not found or draft.teacher_id<>auth.uid() or not private.owns_class(draft.class_id) then
    raise exception 'Draft access denied.' using errcode='42501'; end if;
  update public.ai_quiz_drafts d set status='discarded',updated_at=now() where d.id=draft.id and d.status='draft';
  return jsonb_build_object('discarded',true);
end;
$$;

-- The only way an AI quiz reaches students: the owning teacher publishes it (or saves it as a
-- normal classwork draft). Item shape is mapped onto the existing classwork question format.
create function public.publish_ai_quiz(draft_id uuid, title text, items jsonb, status text default 'published',
  config jsonb default '{}') returns jsonb
language plpgsql security definer set search_path='' as $$
declare draft public.ai_quiz_drafts; item jsonb; questions jsonb:='[]'; n integer:=0; kind text; result jsonb;
begin
  select * into draft from public.ai_quiz_drafts d where d.id=draft_id for update;
  if not found or draft.teacher_id<>auth.uid() or not private.owns_class(draft.class_id) then
    raise exception 'Draft access denied.' using errcode='42501'; end if;
  if draft.status<>'draft' then raise exception 'This quiz was already published or discarded.' using errcode='22023'; end if;
  if status not in('published','draft') then raise exception 'Choose publish or save as classwork draft.' using errcode='22023'; end if;
  if jsonb_typeof(items) is distinct from 'array' or jsonb_array_length(items) not between 1 and 30 then
    raise exception 'Keep between 1 and 30 items before publishing.' using errcode='22023'; end if;
  for item in select jsonb_array_elements(items) loop
    n:=n+1;kind:=item->>'type';
    if kind not in('multipleChoice','trueFalse','identification') then
      raise exception 'Item %: unsupported question type.', n using errcode='22023'; end if;
    if length(btrim(coalesce(item->>'explanation',''))) > 1000 or length(coalesce(item->>'topic','')) > 120
      or coalesce(item->>'difficulty','medium') not in('easy','medium','hard') then
      raise exception 'Item %: review the explanation, topic or difficulty.', n using errcode='22023'; end if;
    questions:=questions||jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'id','q'||n,'text',btrim(coalesce(item->>'question','')),
      'type',case when kind='identification' then 'shortAnswer' else kind end,
      'points',coalesce((item->>'points')::integer,1),
      'choices',case when kind='identification' then null else item->'choices' end,
      'correctIndex',case when kind='identification' then null else (item->>'correctIndex')::integer end,
      'answer',case when kind='identification' then btrim(coalesce(item->>'answer','')) else null end,
      -- Kept with the private answer key; never part of the student activity DTO.
      'explanation',nullif(btrim(coalesce(item->>'explanation','')),''),
      'acceptable',case when kind='identification' then item->'acceptable' else null end,
      'topic',nullif(btrim(coalesce(item->>'topic','')),''),
      'difficulty',coalesce(item->>'difficulty','medium'),'aiDraft',draft.id)));
  end loop;
  -- save_classwork re-checks ownership and validates text, choices, answer keys and points.
  result:=public.save_classwork(draft.class_id,title,'quiz',status,
    coalesce(config,'{}')||jsonb_build_object('description','Drafted with AI and reviewed by the teacher.'),questions);
  update public.ai_quiz_drafts d set status='published',items=publish_ai_quiz.items,title=btrim(publish_ai_quiz.title),
    published_work_id=(result->>'workId')::uuid,updated_at=now() where d.id=draft.id;
  return result||jsonb_build_object('draftId',draft.id);
end;
$$;

revoke all on function public.server_ai_reserve(uuid,text,integer,integer), public.server_ai_release(uuid,text),
  public.ai_usage_today(), public.save_ai_quiz_draft(uuid,text,jsonb), public.discard_ai_quiz_draft(uuid),
  public.publish_ai_quiz(uuid,text,jsonb,text,jsonb) from public, anon, authenticated;
grant execute on function public.server_ai_reserve(uuid,text,integer,integer), public.server_ai_release(uuid,text) to service_role;
grant execute on function public.ai_usage_today(), public.save_ai_quiz_draft(uuid,text,jsonb),
  public.discard_ai_quiz_draft(uuid), public.publish_ai_quiz(uuid,text,jsonb,text,jsonb) to authenticated;
commit;
