-- Phase 3: smart lesson upload and auto-grading.
--  * AI lesson drafts (title, summary, objectives, key terms, sections) the teacher reviews and
--    publishes as a normal text lesson. The extracted text is kept so one upload also feeds the
--    quiz generator.
--  * Objective items are still graded instantly by submit_student_activity. Identification answers
--    that do not exactly match the key are queued here; the grading worker asks the AI whether
--    they are equivalent. Confident verdicts apply automatically; low-confidence ones wait in the
--    teacher's review queue. Learner names are never sent to the AI.
--  * Students see short explanations for items they missed once they have no retake left.
begin;

---------------------------------------------------------------- 3.1 lesson drafts
create table public.ai_lesson_drafts (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.classes(id),
  teacher_id uuid not null references public.profiles(user_id),
  status text not null default 'draft' check(status in('draft','published','discarded')),
  -- {title, summary, objectives[], keyTerms[{term,definition}], sections[{heading,body}]}
  draft jsonb not null check(jsonb_typeof(draft)='object' and length(draft::text)<=120000),
  source jsonb not null default '{}' check(jsonb_typeof(source)='object'),
  source_text text not null default '' check(length(source_text)<=60000),
  provider text not null check(length(provider) between 1 and 80),
  published_lesson_id uuid references public.lessons(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index ai_lesson_drafts_class on public.ai_lesson_drafts(class_id, created_at desc);
alter table public.ai_lesson_drafts enable row level security;
revoke all on public.ai_lesson_drafts from public, anon, authenticated;
grant select on public.ai_lesson_drafts to authenticated;
create policy ai_lesson_drafts_owner on public.ai_lesson_drafts for select to authenticated
  using((teacher_id=auth.uid() and private.owns_class(class_id)) or private.is_admin());

-- Lesson text students read: summary, objectives, key terms, then each section.
create function private.compose_lesson(lesson jsonb) returns text
language sql immutable set search_path='' as $$
  select concat_ws(E'\n\n',
    nullif(btrim(coalesce(lesson->>'summary','')),''),
    (select 'What you will learn:'||E'\n'||string_agg('• '||btrim(o#>>'{}'),E'\n')
       from jsonb_array_elements(coalesce(lesson->'objectives','[]')) o where btrim(o#>>'{}')<>''),
    (select 'Key terms:'||E'\n'||string_agg('• '||btrim(k->>'term')||coalesce(' — '||nullif(btrim(k->>'definition'),''),''),E'\n')
       from jsonb_array_elements(coalesce(lesson->'keyTerms','[]')) k where btrim(coalesce(k->>'term',''))<>''),
    (select string_agg(upper(btrim(s->>'heading'))||E'\n'||btrim(s->>'body'),E'\n\n' order by n)
       from jsonb_array_elements(coalesce(lesson->'sections','[]')) with ordinality as t(s,n)
       where btrim(coalesce(s->>'body',''))<>''));
$$;

create function public.save_ai_lesson_draft(draft_id uuid, lesson jsonb)
returns jsonb language plpgsql security definer set search_path='' as $$
declare d public.ai_lesson_drafts;
begin
  select * into d from public.ai_lesson_drafts x where x.id=draft_id for update;
  if not found or d.teacher_id<>auth.uid() or not private.owns_class(d.class_id) then raise exception 'Draft access denied.' using errcode='42501'; end if;
  if d.status<>'draft' then raise exception 'This lesson was already published or discarded.' using errcode='22023'; end if;
  if jsonb_typeof(lesson) is distinct from 'object' or length(lesson::text)>120000 then raise exception 'The lesson is too long.' using errcode='22023'; end if;
  update public.ai_lesson_drafts x set draft=lesson,updated_at=now() where x.id=d.id;
  return jsonb_build_object('draftId',d.id);
end;
$$;

create function public.publish_ai_lesson(draft_id uuid, lesson jsonb, status text default 'published')
returns jsonb language plpgsql security definer set search_path='' as $$
declare d public.ai_lesson_drafts; body text; result jsonb;
begin
  select * into d from public.ai_lesson_drafts x where x.id=draft_id for update;
  if not found or d.teacher_id<>auth.uid() or not private.owns_class(d.class_id) then raise exception 'Draft access denied.' using errcode='42501'; end if;
  if d.status<>'draft' then raise exception 'This lesson was already published or discarded.' using errcode='22023'; end if;
  if status not in('published','draft') then raise exception 'Choose publish or save as draft.' using errcode='22023'; end if;
  body:=private.compose_lesson(lesson);
  if length(btrim(coalesce(lesson->>'title',''))) not between 1 and 200 then raise exception 'Give the lesson a title.' using errcode='22023'; end if;
  if length(coalesce(body,''))<20 then raise exception 'Add a summary or at least one section.' using errcode='22023'; end if;
  if length(body)>100000 then raise exception 'The lesson is too long. Remove some sections.' using errcode='22023'; end if;
  -- publish_text_lesson re-checks class ownership and applies the normal lesson rules.
  result:=public.publish_text_lesson(d.class_id,btrim(lesson->>'title'),body,null,status);
  update public.ai_lesson_drafts x set status='published',draft=lesson,updated_at=now(),
    published_lesson_id=(result->>'lessonId')::uuid where x.id=d.id;
  return result||jsonb_build_object('draftId',d.id);
end;
$$;

create function public.discard_ai_lesson_draft(draft_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare d public.ai_lesson_drafts;
begin
  select * into d from public.ai_lesson_drafts x where x.id=draft_id for update;
  if not found or d.teacher_id<>auth.uid() or not private.owns_class(d.class_id) then raise exception 'Draft access denied.' using errcode='42501'; end if;
  update public.ai_lesson_drafts x set status='discarded',updated_at=now() where x.id=d.id and x.status='draft';
  return jsonb_build_object('discarded',true);
end;
$$;

---------------------------------------------------------------- 3.2 answer review queue
create table public.answer_reviews (
  id uuid primary key default gen_random_uuid(),
  work_id uuid not null references public.classwork(id) on delete cascade,
  student_id uuid not null references public.roster(id),
  attempt_number integer not null,
  question_id text not null,
  question text not null,
  expected text not null,
  response text not null,
  points integer not null check(points>0),
  status text not null default 'queued' check(status in
    ('queued','auto_accepted','auto_rejected','needs_review','accepted','rejected','superseded')),
  credited boolean not null default false,
  ai_correct boolean, confidence numeric(3,2) check(confidence between 0 and 1), rationale text,
  tries integer not null default 0, claimed_at timestamptz,
  created_at timestamptz not null default now(), decided_at timestamptz, decided_by uuid,
  constraint answer_reviews_one_per_item unique(work_id, student_id, attempt_number, question_id)
);
create index answer_reviews_queue on public.answer_reviews(status, created_at);
create index answer_reviews_work on public.answer_reviews(work_id);
alter table public.answer_reviews enable row level security;
revoke all on public.answer_reviews from public, anon, authenticated;
grant select on public.answer_reviews to authenticated;
create policy answer_reviews_teacher on public.answer_reviews for select to authenticated
  using(exists(select 1 from public.classwork w where w.id=work_id and (private.owns_class(w.class_id) or private.is_admin())));

create function private.same_answer(a text, b text) returns boolean
language sql immutable set search_path='' as $$
  select lower(normalize(btrim(coalesce(a,'')),NFKC))=lower(normalize(btrim(coalesce(b,'')),NFKC)) and btrim(coalesce(a,''))<>'';
$$;

-- Adds or removes a reviewed item's points on that attempt, then keeps the submission on the
-- learner's best attempt (same rule as submit_student_activity).
create function private.apply_review_points(review public.answer_reviews, delta integer) returns void
language plpgsql security definer set search_path='' as $$
declare attempt private.submission_attempts; sub public.submissions; old_score integer;
begin
  select * into attempt from private.submission_attempts a where a.work_id=review.work_id and a.student_id=review.student_id
    and a.number=review.attempt_number for update;
  if not found or attempt.score is null then return; end if;
  old_score:=attempt.score;
  update private.submission_attempts a set score=greatest(0,least(a.max_score,a.score+delta))
    where a.work_id=attempt.work_id and a.student_id=attempt.student_id and a.number=attempt.number returning * into attempt;
  select * into sub from public.submissions s where s.work_id=review.work_id and s.student_id=review.student_id for update;
  if not found or sub.score is null then return; end if;
  -- The submission came from this attempt, or this attempt is now the best one.
  if (sub.score=old_score and sub.max_score=attempt.max_score and sub.attempt_count=attempt.number)
     or (attempt.max_score>0 and sub.max_score>0 and attempt.score::numeric/attempt.max_score>sub.score::numeric/sub.max_score) then
    update public.submissions s set score=attempt.score,max_score=attempt.max_score where s.id=sub.id;
  end if;
end;
$$;

-- Queues identification answers that did not match exactly. Accepted variants written by the
-- teacher (or AI draft) count as exact and are credited at once. Never blocks a submission.
create function private.queue_answer_reviews() returns trigger
language plpgsql security definer set search_path='' as $$
declare work public.classwork; questions jsonb; attempt private.student_attempts; original integer; pos integer:=0;
  q jsonb; answer text; review public.answer_reviews; matched boolean; submitted private.submission_attempts;
begin
  -- Runs after the submission row is written for a new attempt, so credited points land on the
  -- final submission (submit_student_activity writes the attempt row first, then the submission).
  begin
    select * into work from public.classwork w where w.id=new.work_id;
    if work.type not in('quiz','boss') or not coalesce((work.config->>'autoGrade')::boolean,true) then return new; end if;
    select * into submitted from private.submission_attempts a where a.work_id=new.work_id and a.student_id=new.student_id and a.number=new.attempt_count;
    if submitted.work_id is null or submitted.score is null or jsonb_typeof(submitted.answers) is distinct from 'array' then return new; end if;
    select cq.questions into questions from private.classwork_questions cq where cq.work_id=new.work_id;
    select * into attempt from private.student_attempts a where a.work_id=new.work_id and a.student_id=new.student_id;
    if attempt.work_id is null or attempt.number<>new.attempt_count then return new; end if;
    for original in select jsonb_array_elements_text(attempt.question_order)::integer loop
      q:=questions->original;answer:=submitted.answers->>pos;pos:=pos+1;
      continue when q->>'type'<>'shortAnswer' or private.same_answer(answer,q->>'answer') or btrim(coalesce(answer,''))='';
      select exists(select 1 from jsonb_array_elements_text(coalesce(q->'acceptable','[]')) a where private.same_answer(answer,a)) into matched;
      insert into public.answer_reviews(work_id,student_id,attempt_number,question_id,question,expected,response,points,status,
          ai_correct,confidence,rationale,decided_at)
        values(new.work_id,new.student_id,new.attempt_count,coalesce(q->>'id','q'||original),left(q->>'text',2000),left(q->>'answer',1000),
          left(answer,1000),(q->>'points')::integer,case when matched then 'auto_accepted' else 'queued' end,
          case when matched then true end,case when matched then 1 end,
          case when matched then 'Matches an accepted answer.' end,case when matched then now() end)
        on conflict on constraint answer_reviews_one_per_item do nothing
        returning * into review;
      if matched and review.id is not null then
        perform private.apply_review_points(review,review.points);
        update public.answer_reviews r set credited=true where r.id=review.id;
      end if;
    end loop;
  exception when others then
    raise warning 'answer review queue skipped: %', sqlerrm;
  end;
  return new;
end;
$$;
create trigger submissions_answer_reviews_insert after insert on public.submissions
  for each row execute function private.queue_answer_reviews();
create trigger submissions_answer_reviews_retake after update of attempt_count on public.submissions
  for each row when (old.attempt_count is distinct from new.attempt_count) execute function private.queue_answer_reviews();

-- Worker side (service role only). Claims are re-claimable after 5 minutes.
create function public.server_claim_answer_reviews(max_count integer default 20, only_class uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare claimed jsonb;
begin
  with picked as (
    select r.id from public.answer_reviews r join public.classwork w on w.id=r.work_id
    where r.status='queued' and (r.claimed_at is null or r.claimed_at<now()-interval '5 minutes')
      and (only_class is null or w.class_id=only_class)
    order by r.created_at limit greatest(1,least(max_count,50)) for update of r skip locked),
  done as (
    update public.answer_reviews r set claimed_at=now(),tries=r.tries+1 from picked where r.id=picked.id
    returning r.id,r.question,r.expected,r.response,r.work_id)
  -- No learner identifiers leave the database: only the question, key and response text.
  select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'question',d.question,'expected',d.expected,'response',d.response,
    'acceptable',coalesce((select q->'acceptable' from private.classwork_questions cq, jsonb_array_elements(cq.questions) q
      where cq.work_id=d.work_id and q->>'text'=d.question limit 1),'[]'::jsonb),
    'teacherId',(select c.teacher_id from public.classwork w join public.classes c on c.id=w.class_id where w.id=d.work_id))),'[]')
    into claimed from done d;
  return claimed;
end;
$$;

create function public.server_finish_answer_review(review_id uuid, ai_correct boolean, confidence numeric, rationale text,
  threshold numeric default 0.85) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r public.answer_reviews; next_status text;
begin
  select * into r from public.answer_reviews x where x.id=review_id for update;
  if not found or r.status<>'queued' then return jsonb_build_object('skipped',true); end if;
  next_status:=case when confidence>=threshold then case when ai_correct then 'auto_accepted' else 'auto_rejected' end else 'needs_review' end;
  update public.answer_reviews x set status=next_status,ai_correct=server_finish_answer_review.ai_correct,
    confidence=round(least(1,greatest(0,server_finish_answer_review.confidence)),2),rationale=left(server_finish_answer_review.rationale,500),
    claimed_at=null,decided_at=case when next_status<>'needs_review' then now() end where x.id=r.id returning * into r;
  if next_status='auto_accepted' then
    perform private.apply_review_points(r,r.points);
    update public.answer_reviews x set credited=true where x.id=r.id;
  end if;
  return jsonb_build_object('status',next_status);
end;
$$;

-- Provider failure: retry later; after three failed tries the teacher decides.
create function public.server_fail_answer_review(review_id uuid) returns void
language sql security definer set search_path='' as $$
  update public.answer_reviews x set claimed_at=null,
    status=case when x.tries>=3 then 'needs_review' else x.status end,
    rationale=case when x.tries>=3 then 'The AI checker was unavailable. Please review this answer.' else x.rationale end
  where x.id=review_id and x.status='queued';
$$;

-- Teacher decision. Overrides automatic verdicts too, adjusting points exactly once.
create function public.resolve_answer_review(review_id uuid, accept boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r public.answer_reviews; w public.classwork;
begin
  select * into r from public.answer_reviews x where x.id=review_id for update;
  select * into w from public.classwork c where c.id=r.work_id;
  if r.id is null or not private.owns_class(w.class_id) then raise exception 'Review access denied.' using errcode='42501'; end if;
  if r.status in('superseded') then raise exception 'This answer was replaced by a newer attempt.' using errcode='22023'; end if;
  if accept and not r.credited then perform private.apply_review_points(r,r.points); end if;
  if not accept and r.credited then perform private.apply_review_points(r,-r.points); end if;
  update public.answer_reviews x set status=case when accept then 'accepted' else 'rejected' end,credited=accept,
    decided_at=now(),decided_by=auth.uid(),claimed_at=null where x.id=r.id;
  return jsonb_build_object('status',case when accept then 'accepted' else 'rejected' end);
end;
$$;

---------------------------------------------------------------- 3.3 explanations for missed items
-- Only after the score is visible and no retake remains, so explanations cannot be used to
-- answer a later attempt.
create function public.get_activity_feedback(work_id uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare context jsonb; student uuid; work public.classwork; sub public.submissions; attempt private.student_attempts;
  answers jsonb; questions jsonb; original integer; pos integer:=0; q jsonb; answer jsonb; missed jsonb:='[]'; correct boolean;
  choice integer; summary jsonb;
begin
  context:=private.classroom_member();student:=(context->>'studentId')::uuid;
  select * into work from public.classwork w where w.id=work_id;
  if not found or not private.work_assigned(work,student,(context->>'classId')::uuid) then raise exception 'Activity is unavailable.' using errcode='42501'; end if;
  select * into sub from public.submissions s where s.work_id=work.id and s.student_id=student;
  if sub.id is null or sub.status<>'returned' or sub.score is null or work.type not in('quiz','boss') then
    return jsonb_build_object('available',false,'reason','not_returned'); end if;
  summary:=private.work_summary(work,sub);
  if (summary->>'canRetake')::boolean then return jsonb_build_object('available',false,'reason','retake_available'); end if;
  select a.answers into answers from private.submission_attempts a where a.work_id=work.id and a.student_id=student and a.number=sub.attempt_count;
  select * into attempt from private.student_attempts a where a.work_id=work.id and a.student_id=student;
  select cq.questions into questions from private.classwork_questions cq where cq.work_id=work.id;
  if attempt.work_id is null or answers is null then return jsonb_build_object('available',false,'reason','no_attempt'); end if;
  for original in select jsonb_array_elements_text(attempt.question_order)::integer loop
    q:=questions->original;answer:=answers->pos;pos:=pos+1;
    if q->>'type'='shortAnswer' then
      correct:=private.same_answer(answer#>>'{}',q->>'answer')
        or exists(select 1 from jsonb_array_elements_text(coalesce(q->'acceptable','[]')) a where private.same_answer(answer#>>'{}',a))
        or exists(select 1 from public.answer_reviews r where r.work_id=work.id and r.student_id=student and r.attempt_number=sub.attempt_count
          and r.question_id=coalesce(q->>'id','q'||original) and r.credited);
    else
      choice:=(attempt.choice_orders->original::text->>((answer#>>'{}')::integer))::integer;
      correct:=choice=(q->>'correctIndex')::integer;
    end if;
    if not correct then
      missed:=missed||jsonb_build_array(jsonb_build_object('question',q->>'text',
        'explanation',coalesce(nullif(q->>'explanation',''),'Ask your teacher to go over this item.')));
    end if;
  end loop;
  return jsonb_build_object('available',true,'missed',missed);
end;
$$;

---------------------------------------------------------------- background dispatch
-- Where pg_cron reaches the grading and automation workers. Filled per environment by an
-- operator (URL + random secret); never in source control.
create table private.automation_dispatch (
  id text primary key check(id in('grading','automation')),
  url text not null, secret text not null
);
alter table private.automation_dispatch enable row level security;
revoke all on private.automation_dispatch from public, anon, authenticated;

create function private.dispatch_answer_grading() returns boolean
language plpgsql security definer set search_path='' as $$
declare target private.automation_dispatch;
begin
  if not exists(select 1 from pg_extension where extname='pg_net') then return false; end if;
  select * into target from private.automation_dispatch where id='grading';
  if not found then return false; end if;
  if not exists(select 1 from public.answer_reviews r where r.status='queued'
      and (r.claimed_at is null or r.claimed_at<now()-interval '5 minutes')) then return false; end if;
  execute 'select net.http_post(url:=$1, headers:=$2, body:=$3, timeout_milliseconds:=30000)'
    using target.url, jsonb_build_object('Content-Type','application/json','x-edulearn-dispatch',target.secret), '{"job":"grading"}'::jsonb;
  return true;
end;
$$;

revoke all on function public.save_ai_lesson_draft(uuid,jsonb), public.publish_ai_lesson(uuid,jsonb,text),
  public.discard_ai_lesson_draft(uuid), public.server_claim_answer_reviews(integer,uuid),
  public.server_finish_answer_review(uuid,boolean,numeric,text,numeric), public.server_fail_answer_review(uuid),
  public.resolve_answer_review(uuid,boolean), public.get_activity_feedback(uuid) from public, anon, authenticated;
revoke all on function private.compose_lesson(jsonb), private.same_answer(text,text),
  private.apply_review_points(public.answer_reviews,integer), private.queue_answer_reviews(),
  private.dispatch_answer_grading() from public, anon, authenticated;
grant execute on function public.save_ai_lesson_draft(uuid,jsonb), public.publish_ai_lesson(uuid,jsonb,text),
  public.discard_ai_lesson_draft(uuid), public.resolve_answer_review(uuid,boolean), public.get_activity_feedback(uuid) to authenticated;
grant execute on function public.server_claim_answer_reviews(integer,uuid),
  public.server_finish_answer_review(uuid,boolean,numeric,text,numeric), public.server_fail_answer_review(uuid) to service_role;

do $$ begin
  if exists(select 1 from pg_extension where extname='pg_cron') then
    perform cron.schedule('edulearn-answer-grading','* * * * *','select private.dispatch_answer_grading()');
  end if;
end $$;
commit;
