begin;
create table public.lessons (
  id uuid primary key default gen_random_uuid(), class_id uuid not null references public.classes(id),
  title text not null check(length(btrim(title)) between 1 and 200),
  body text check(length(body)<=100000), content_type text not null default 'text/plain'
    check(content_type in('text/plain','application/pdf')),
  storage_path text unique, status text not null default 'published' check(status in('draft','published')),
  created_at timestamptz not null default now(), published_at timestamptz not null default now()
);
create index lessons_class on public.lessons(class_id);
create table public.classwork (
  id uuid primary key default gen_random_uuid(), class_id uuid not null references public.classes(id),
  title text not null check(length(btrim(title)) between 1 and 200),
  type text not null check(type in('quiz','boss','activity')),
  status text not null check(status in('draft','published','closed')),
  due_at timestamptz, points integer not null check(points between 0 and 1000),
  config jsonb not null default '{}' check(jsonb_typeof(config)='object' and length(config::text)<=100000),
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index classwork_class on public.classwork(class_id);
create table private.classwork_questions (
  work_id uuid primary key references public.classwork(id) on delete cascade,
  questions jsonb not null check(jsonb_typeof(questions)='array' and jsonb_array_length(questions)<=100)
);
create table public.submissions (
  id uuid primary key default gen_random_uuid(),work_id uuid not null references public.classwork(id),
  student_id uuid not null references public.roster(id), score integer,
  max_score integer not null, status text not null check(status in('pending','returned')),
  feedback text not null default '' check(length(feedback)<=2000),
  text_response text not null default '' check(length(text_response)<=10000),
  attempt_count integer not null default 0,extra_attempts integer not null default 0,
  submitted_at timestamptz not null default now(),returned_at timestamptz,
  check(max_score between 0 and 1000 and (score is null or score between 0 and max_score)),
  unique(work_id,student_id)
);
create index submissions_student on public.submissions(student_id);
create table private.student_attempts (
  student_id uuid not null references public.roster(id), work_id uuid not null references public.classwork(id),
  number integer not null check(number>0), started_at timestamptz not null default now(),revision text not null,
  question_order jsonb not null,choice_orders jsonb not null, primary key(student_id,work_id)
);
create table private.submission_attempts (
  student_id uuid not null references public.roster(id),work_id uuid not null references public.classwork(id),
  number integer not null, answers jsonb,score integer,max_score integer not null,
  submitted_at timestamptz not null default now(),primary key(student_id,work_id,number)
);
create table public.lesson_reads (
  student_id uuid not null references public.roster(id),lesson_id uuid not null references public.lessons(id),
  read_at timestamptz not null default now(),primary key(student_id,lesson_id)
);
create table public.announcements (
  id uuid primary key default gen_random_uuid(),class_id uuid not null references public.classes(id),
  title text not null check(length(btrim(title)) between 1 and 200),
  body text not null check(length(body)<=8000),created_at timestamptz not null default now()
);

alter table public.lessons enable row level security;
alter table public.classwork enable row level security;
alter table public.submissions enable row level security;
alter table public.lesson_reads enable row level security;
alter table public.announcements enable row level security;
alter table private.classwork_questions enable row level security;
alter table private.student_attempts enable row level security;
alter table private.submission_attempts enable row level security;
revoke all on public.lessons,public.classwork,public.submissions,public.lesson_reads,public.announcements,
  private.classwork_questions,private.student_attempts,private.submission_attempts from public,anon,authenticated;
grant select on public.lessons,public.classwork,public.submissions,public.lesson_reads,public.announcements to authenticated;
create policy lessons_read on public.lessons for select to authenticated
  using(private.is_admin() or private.owns_class(class_id) or (status='published' and private.student_in_class(class_id)));
-- Students obtain a sanitized classroom DTO, not teacher-only work/submission rows.
create policy classwork_read on public.classwork for select to authenticated
  using(private.is_admin() or private.owns_class(class_id));
create policy submissions_read on public.submissions for select to authenticated
  using(private.is_admin() or exists(select 1 from public.classwork w where w.id=work_id and private.owns_class(w.class_id)));
create policy reads_read on public.lesson_reads for select to authenticated
  using(private.is_admin() or private.owns_student(student_id) or exists(select 1 from public.roster r where r.id=student_id and private.owns_class(r.class_id)));
create policy announcements_read on public.announcements for select to authenticated
  using(private.is_admin() or private.owns_class(class_id) or private.student_in_class(class_id));

create function private.work_assigned(work public.classwork,student uuid,class_id uuid) returns boolean
language sql stable set search_path='' as $$
  select work.class_id=work_assigned.class_id and work.status='published'
    and (jsonb_array_length(coalesce(work.config->'assignedStudentIds','[]'))=0
      or coalesce(work.config->'assignedStudentIds','[]') ? student::text);
$$;
create function private.classroom_member() returns jsonb
language plpgsql security definer set search_path='' as $$
declare context jsonb;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode='42501'; end if;
  perform 1 from public.roster r join public.enrollments e on e.student_id=r.id where e.user_id=auth.uid() for update of r;
  perform 1 from public.classes c join public.enrollments e on e.class_id=c.id where e.user_id=auth.uid() for share of c;
  context:=private.context_for_actor(auth.uid());
  return context;
end;
$$;
create function private.work_summary(work public.classwork,submission public.submissions) returns jsonb
language sql stable set search_path='' as $$
  select jsonb_build_object('id',work.id,'title',work.title,'type',work.type,
    'description',coalesce(work.config->>'description',''),'instructions',coalesce(work.config->>'instructions',''),
    'topic',coalesce(work.config->>'topic',''),'topicId',null,
    'dueAt',extract(epoch from work.due_at)*1000,'postedAt',extract(epoch from work.created_at)*1000,
    'points',work.points,'timeLimitMinutes',work.config->'timeLimitMinutes',
    'status',case when submission.id is not null then case when submission.status='returned' then 'Returned' else 'Turned in' end
      when work.due_at<now() then 'Missing' else 'Assigned' end,
    'submitted',submission.id is not null,'score',case when submission.status='returned' then submission.score else null end,
    'maxScore',coalesce(submission.max_score,work.points),'feedback',case when submission.status='returned' then submission.feedback else '' end,
    'allowLate',coalesce((work.config->>'allowLate')::boolean,false),
    'attemptsUsed',coalesce(submission.attempt_count,0),
    'attemptsAllowed',coalesce((work.config->>'attempts')::integer,1)+coalesce(submission.extra_attempts,0),
    'canRetake',submission.id is not null and work.type in('quiz','boss') and coalesce((work.config->>'autoGrade')::boolean,true)
      and submission.attempt_count<coalesce((work.config->>'attempts')::integer,1)+submission.extra_attempts
      and (work.due_at is null or work.due_at>=now() or coalesce((work.config->>'allowLate')::boolean,false)));
$$;

create function public.save_classwork(class_id uuid,title text,type text,status text,config jsonb,
  questions jsonb default '[]',work_id uuid default null,due_at timestamptz default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare work public.classwork; question jsonb; points_sum integer:=0; student text;
begin
  if not private.owns_class(class_id) or not private.class_available(class_id) then raise exception 'Active class ownership required.' using errcode='42501'; end if;
  perform 1 from public.classes c where c.id=class_id for share;
  if jsonb_typeof(config)<>'object' or config is null or jsonb_typeof(questions)<>'array' then raise exception 'Invalid classwork.' using errcode='22023'; end if;
  if config-'description'-'instructions'-'topic'-'attempts'-'timeLimitMinutes'-'allowLate'-'autoGrade'-'showScoreImmediately'-'shuffleQuestions'-'shuffleChoices'-'assignedStudentIds' <> '{}'::jsonb then
    raise exception 'Unsupported work settings.' using errcode='22023'; end if;
  if length(coalesce(config->>'description',''))>8000 or length(coalesce(config->>'instructions',''))>10000
    or coalesce((config->>'attempts')::integer,1) not between 1 and 20
    or (config->>'timeLimitMinutes' is not null and (config->>'timeLimitMinutes')::integer not between 1 and 240)
    or jsonb_typeof(coalesce(config->'assignedStudentIds','[]'))<>'array' then
    raise exception 'Invalid work settings.' using errcode='22023'; end if;
  for student in select jsonb_array_elements_text(coalesce(config->'assignedStudentIds','[]')) loop
    if not exists(select 1 from public.roster r where r.id::text=student and r.class_id=class_id and r.active) then
      raise exception 'Choose students in this class.' using errcode='22023'; end if;
  end loop;
  if type in('quiz','boss') then
    if jsonb_array_length(questions) not between 1 and 100 then raise exception 'Add one to 100 questions.' using errcode='22023'; end if;
    for question in select jsonb_array_elements(questions) loop
      if length(btrim(coalesce(question->>'text',''))) not between 1 and 2000
        or (question->>'points') is null or (question->>'points')::integer not between 1 and 1000
        or coalesce(question->>'type','') not in('multipleChoice','trueFalse','shortAnswer') then
        raise exception 'Review the question text, type and points.' using errcode='22023'; end if;
      if question->>'type'='shortAnswer' then
        if length(btrim(coalesce(question->>'answer',''))) not between 1 and 1000 then raise exception 'A short answer key is required.' using errcode='22023'; end if;
      else
        if jsonb_typeof(question->'choices') is distinct from 'array' then raise exception 'Choices are required.' using errcode='22023'; end if;
        if jsonb_array_length(question->'choices') not between 2 and 8
          or (question->>'correctIndex') is null or (question->>'correctIndex')::integer not between 0 and jsonb_array_length(question->'choices')-1
          or exists(select 1 from jsonb_array_elements(question->'choices') choice where jsonb_typeof(choice)<>'string' or length(btrim(choice#>>'{}')) not between 1 and 1000) then
          raise exception 'Review the choices and answer key.' using errcode='22023'; end if;
      end if;
      points_sum:=points_sum+(question->>'points')::integer;
    end loop;
  elsif type='activity' then
    points_sum:=100;
    if jsonb_array_length(questions)<>0 then raise exception 'Text activities have no answer key.' using errcode='22023'; end if;
  end if;
  if work_id is null then
    insert into public.classwork(class_id,title,type,status,due_at,points,config)
      values(class_id,btrim(title),type,status,due_at,points_sum,config) returning * into work;
  else
    select * into work from public.classwork w where w.id=work_id for update;
    if not found or work.class_id<>class_id then raise exception 'Work not found in this class.' using errcode='42501'; end if;
    if work.type<>type and exists(select 1 from public.submissions s where s.work_id=work.id) then raise exception 'Submitted work cannot change type.' using errcode='22023'; end if;
    update public.classwork w set title=btrim(save_classwork.title),type=save_classwork.type,status=save_classwork.status,
      due_at=save_classwork.due_at,points=points_sum,config=save_classwork.config,updated_at=now() where w.id=work.id returning * into work;
  end if;
  insert into private.classwork_questions(work_id,questions) values(work.id,questions)
    on conflict on constraint classwork_questions_pkey do update set questions=excluded.questions;
  return jsonb_build_object('workId',work.id,'points',work.points);
end;
$$;

create function public.begin_student_activity(work_id uuid,retake boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare context jsonb; student uuid; work public.classwork; sub public.submissions; attempt private.student_attempts;
  questions jsonb; ordered jsonb; mapping jsonb:='{}'; public_questions jsonb:='[]'; q jsonb;
  original integer; choice integer; choices jsonb; positions jsonb; answer_revision text; next_number integer;
begin
  context:=private.classroom_member();student:=(context->>'studentId')::uuid;
  select * into work from public.classwork w where w.id=work_id for share;
  if not found or not private.work_assigned(work,student,(context->>'classId')::uuid) then raise exception 'Activity is unavailable.' using errcode='42501'; end if;
  select * into sub from public.submissions s where s.work_id=work.id and s.student_id=student for update;
  if sub.id is not null and not(retake and (private.work_summary(work,sub)->>'canRetake')::boolean) then return private.work_summary(work,sub); end if;
  if work.due_at<now() and not coalesce((work.config->>'allowLate')::boolean,false) then raise exception 'The submission deadline has passed.' using errcode='22023'; end if;
  select cq.questions into questions from private.classwork_questions cq where cq.work_id=work.id;
  questions:=coalesce(questions,'[]');answer_revision:=private.hash_text(questions::text);
  next_number:=coalesce(sub.attempt_count,0)+1;
  select * into attempt from private.student_attempts a where a.work_id=work.id and a.student_id=student for update;
  if not found or attempt.number<>next_number then
    select coalesce(jsonb_agg(n order by case when coalesce((work.config->>'shuffleQuestions')::boolean,false) then random() else n::double precision end),'[]') into ordered
      from generate_series(0,jsonb_array_length(questions)-1) n;
    for original in select jsonb_array_elements_text(ordered)::integer loop
      q:=questions->original;
      select coalesce(jsonb_agg(n order by case when coalesce((work.config->>'shuffleChoices')::boolean,false) then random() else n::double precision end),'[]') into positions
        from generate_series(0,coalesce(jsonb_array_length(q->'choices'),0)-1) n;
      mapping:=mapping||jsonb_build_object(original::text,positions);
    end loop;
    insert into private.student_attempts(student_id,work_id,number,revision,question_order,choice_orders)
      values(student,work.id,next_number,answer_revision,ordered,mapping)
      on conflict on constraint student_attempts_pkey do update set number=excluded.number,revision=excluded.revision,
        question_order=excluded.question_order,choice_orders=excluded.choice_orders,started_at=now() returning * into attempt;
  end if;
  if attempt.revision<>answer_revision then raise exception 'The teacher updated this activity. Ask them to reopen your attempt.' using errcode='22023'; end if;
  for original in select jsonb_array_elements_text(attempt.question_order)::integer loop
    q:=questions->original;choices:='[]';
    for choice in select jsonb_array_elements_text(attempt.choice_orders->original::text)::integer loop
      choices:=choices||jsonb_build_array(q->'choices'->choice);
    end loop;
    public_questions:=public_questions||jsonb_build_array(jsonb_build_object('id',q->>'id','text',q->>'text','type',q->>'type','points',q->'points','choices',choices));
  end loop;
  return private.work_summary(work,sub)||jsonb_build_object('submitted',false,'attemptNumber',attempt.number,
    'startedAt',extract(epoch from attempt.started_at)*1000,'serverNow',extract(epoch from clock_timestamp())*1000,
    'deadline',case when work.config->>'timeLimitMinutes' is null then null else extract(epoch from attempt.started_at)*1000+(work.config->>'timeLimitMinutes')::integer*60000 end,
    'questions',public_questions);
end;
$$;

create function public.submit_student_activity(work_id uuid,answers jsonb default '[]',text_response text default '') returns jsonb
language plpgsql security definer set search_path='' as $$
declare context jsonb; student uuid; work public.classwork; sub public.submissions; attempt private.student_attempts;
  questions jsonb; q jsonb; answer jsonb; original integer; position integer:=0; correct integer;
  score_total integer:=0; max_total integer:=0; visible boolean; next_number integer;
begin
  context:=private.classroom_member();student:=(context->>'studentId')::uuid;
  select * into work from public.classwork w where w.id=work_id for share;
  if not found or not private.work_assigned(work,student,(context->>'classId')::uuid) then raise exception 'Activity is unavailable.' using errcode='42501'; end if;
  select * into sub from public.submissions s where s.work_id=work.id and s.student_id=student for update;
  select * into attempt from private.student_attempts a where a.work_id=work.id and a.student_id=student for update;
  next_number:=coalesce(sub.attempt_count,0)+1;
  if sub.id is not null and (attempt.work_id is null or attempt.number<>next_number) then return private.work_summary(work,sub); end if;
  if attempt.work_id is null then raise exception 'Start the activity before submitting.' using errcode='22023'; end if;
  if sub.id is not null and not(private.work_summary(work,sub)->>'canRetake')::boolean then return private.work_summary(work,sub); end if;
  if work.due_at<now() and not coalesce((work.config->>'allowLate')::boolean,false) then raise exception 'The submission deadline has passed.' using errcode='22023'; end if;
  if work.config->>'timeLimitMinutes' is not null and now()>attempt.started_at+make_interval(mins=>(work.config->>'timeLimitMinutes')::integer) then
    raise exception 'The activity time limit has ended. Contact your teacher.' using errcode='22023'; end if;
  select cq.questions into questions from private.classwork_questions cq where cq.work_id=work.id;
  if attempt.revision<>private.hash_text(questions::text) then raise exception 'The teacher updated this activity. Ask them to reopen your attempt.' using errcode='22023'; end if;
  if work.type='activity' then
    if text_response is null or length(btrim(text_response)) not between 1 and 10000 then raise exception 'Enter your response.' using errcode='22023'; end if;
    score_total:=null;max_total:=work.points;
  else
    if jsonb_typeof(answers) is distinct from 'array' or jsonb_array_length(answers)<>jsonb_array_length(questions) then raise exception 'Answer every question.' using errcode='22023'; end if;
    for original in select jsonb_array_elements_text(attempt.question_order)::integer loop
      q:=questions->original;answer:=answers->position;max_total:=max_total+(q->>'points')::integer;
      if q->>'type'='shortAnswer' then
        if jsonb_typeof(answer) is distinct from 'string' or length(btrim(answer#>>'{}')) not between 1 and 1000 then raise exception 'Complete the short answers.' using errcode='22023'; end if;
        if lower(normalize(btrim(answer#>>'{}'),NFKC))=lower(normalize(btrim(q->>'answer'),NFKC)) then score_total:=score_total+(q->>'points')::integer; end if;
      else
        if jsonb_typeof(answer) is distinct from 'number' or (answer#>>'{}') !~ '^[0-9]+$'
          or (answer#>>'{}')::integer not between 0 and jsonb_array_length(q->'choices')-1 then raise exception 'Choose a valid answer.' using errcode='22023'; end if;
        correct:=(attempt.choice_orders->original::text->>((answer#>>'{}')::integer))::integer;
        if correct=(q->>'correctIndex')::integer then score_total:=score_total+(q->>'points')::integer; end if;
      end if;
      position:=position+1;
    end loop;
    if not coalesce((work.config->>'autoGrade')::boolean,true) then score_total:=null; end if;
  end if;
  insert into private.submission_attempts(student_id,work_id,number,answers,score,max_score)
    values(student,work.id,attempt.number,case when work.type='activity' then to_jsonb(text_response) else answers end,score_total,max_total);
  -- Preserve the highest percentage, including when a teacher revises question points.
  if sub.score is not null and score_total is not null and sub.max_score>0 and max_total>0 and sub.score::numeric/sub.max_score>score_total::numeric/max_total then
    score_total:=sub.score;max_total:=sub.max_score;
  end if;
  visible:=score_total is not null and coalesce((work.config->>'showScoreImmediately')::boolean,true);
  insert into public.submissions(work_id,student_id,score,max_score,status,text_response,attempt_count,returned_at)
    values(work.id,student,score_total,max_total,case when visible then 'returned' else 'pending' end,
      btrim(coalesce(text_response,'')),attempt.number,case when visible then now() else null end)
    on conflict on constraint submissions_work_id_student_id_key do update set score=excluded.score,max_score=excluded.max_score,
      status=excluded.status,text_response=excluded.text_response,attempt_count=excluded.attempt_count,
      submitted_at=now(),returned_at=excluded.returned_at returning * into sub;
  return private.work_summary(work,sub);
end;
$$;

create function public.reopen_student_attempt(work_id uuid,student_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare work public.classwork; sub public.submissions;
begin
  select * into work from public.classwork w where w.id=work_id for share;
  if not found or not private.owns_class(work.class_id) then raise exception 'Class access denied.' using errcode='42501'; end if;
  perform 1 from public.roster r where r.id=student_id and r.class_id=work.class_id for update;
  if not found then raise exception 'Student not in this class.' using errcode='42501'; end if;
  select * into sub from public.submissions s where s.work_id=work.id and s.student_id=reopen_student_attempt.student_id for update;
  if sub.id is not null then
    if work.type not in('quiz','boss') or not coalesce((work.config->>'autoGrade')::boolean,true) then raise exception 'This work does not support retakes.' using errcode='22023'; end if;
    update public.submissions s set extra_attempts=s.extra_attempts+1 where s.id=sub.id;
  end if;
  delete from private.student_attempts a where a.work_id=work.id and a.student_id=reopen_student_attempt.student_id;
  return jsonb_build_object('reopened',true);
end;
$$;

create function public.return_submission(submission_id uuid,score integer,feedback text default '') returns jsonb
language plpgsql security definer set search_path='' as $$
declare sub public.submissions; work public.classwork;
begin
  select * into sub from public.submissions s where s.id=submission_id for update;
  select * into work from public.classwork w where w.id=sub.work_id;
  if sub.id is null or not private.owns_class(work.class_id) then raise exception 'Submission access denied.' using errcode='42501'; end if;
  update public.submissions s set score=return_submission.score,feedback=return_submission.feedback,status='returned',returned_at=now() where s.id=sub.id;
  return '{}'::jsonb;
end;
$$;

create function public.publish_text_lesson(class_id uuid,title text,body text,lesson_id uuid default null,status text default 'published') returns jsonb
language plpgsql security definer set search_path='' as $$
declare lesson public.lessons;
begin
  if not private.owns_class(class_id) or not private.class_available(class_id) then raise exception 'Active class ownership required.' using errcode='42501'; end if;
  if body is null or length(btrim(body)) not between 1 and 100000 then raise exception 'Enter lesson text.' using errcode='22023'; end if;
  if lesson_id is null then
    insert into public.lessons(class_id,title,body,status) values(class_id,btrim(title),body,status) returning * into lesson;
  else
    update public.lessons l set title=btrim(publish_text_lesson.title),body=publish_text_lesson.body,status=publish_text_lesson.status,
      published_at=now() where l.id=lesson_id and l.class_id=publish_text_lesson.class_id and l.storage_path is null returning * into lesson;
    if not found then raise exception 'Lesson not found.' using errcode='42501'; end if;
  end if;
  return jsonb_build_object('lessonId',lesson.id);
end;
$$;
create function public.get_lesson_for_read(lesson_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare lesson public.lessons;
begin
  select * into lesson from public.lessons l where l.id=lesson_id;
  if not found or not(private.owns_class(lesson.class_id) or (lesson.status='published' and private.student_in_class(lesson.class_id))) then raise exception 'Lesson access denied.' using errcode='42501'; end if;
  return jsonb_build_object('id',lesson.id,'title',lesson.title,'body',lesson.body,'contentType',lesson.content_type,'storagePath',lesson.storage_path);
end;
$$;
create function public.record_lesson_read(lesson_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare context jsonb;
begin
  context:=private.classroom_member();perform public.get_lesson_for_read(lesson_id);
  insert into public.lesson_reads(student_id,lesson_id) values((context->>'studentId')::uuid,lesson_id)
    on conflict on constraint lesson_reads_pkey do update set read_at=now();
  return '{}'::jsonb;
end;
$$;
create function public.publish_announcement(class_id uuid,title text,body text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare id uuid;
begin
  if not private.owns_class(class_id) then raise exception 'Class ownership required.' using errcode='42501'; end if;
  insert into public.announcements(class_id,title,body) values(class_id,btrim(title),body) returning announcements.id into id;
  return jsonb_build_object('id',id);
end;
$$;

create function public.get_student_classroom() returns jsonb
language plpgsql security definer set search_path='' as $$
declare context jsonb; student uuid; cls public.classes; roster public.roster; teacher public.profiles;
begin
  context:=private.classroom_member();student:=(context->>'studentId')::uuid;
  select * into cls from public.classes c where c.id=(context->>'classId')::uuid;
  select * into roster from public.roster r where r.id=student;
  select * into teacher from public.profiles p where p.user_id=cls.teacher_id;
  return jsonb_build_object('serverNow',extract(epoch from clock_timestamp())*1000,
    'className','Grade '||cls.grade_level||' - '||cls.section,'subject',cls.subject,'gradeLevel',cls.grade_level,
    'teacherName',teacher.display_name,'studentName',roster.name,'studentNumber',roster.student_number,
    'items',coalesce((select jsonb_agg(private.work_summary(w,s) order by w.created_at desc) from public.classwork w
      left join public.submissions s on s.work_id=w.id and s.student_id=student
      where private.work_assigned(w,student,cls.id)),'[]'),
    'materials',coalesce((select jsonb_agg(jsonb_build_object('id',l.id,'title',l.title,'body',l.body,'contentType',l.content_type,
      'storagePath',l.storage_path,'postedAt',extract(epoch from l.published_at)*1000) order by l.published_at desc)
      from public.lessons l where l.class_id=cls.id and l.status='published'),'[]'),
    'topics','[]'::jsonb,
    'announcements',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'title',a.title,'body',a.body,
      'postedAt',extract(epoch from a.created_at)*1000,'pinned',false) order by a.created_at desc)
      from public.announcements a where a.class_id=cls.id),'[]'));
end;
$$;

create function public.teacher_workspace() returns jsonb
language plpgsql security definer set search_path='' as $$
begin
  if not private.is_teacher() then raise exception 'Approved teacher required.' using errcode='42501'; end if;
  return jsonb_build_object('profile',(select to_jsonb(p) from public.profiles p where p.user_id=auth.uid()),
    'classes',coalesce((select jsonb_agg(to_jsonb(c) order by c.grade_level,c.section) from public.classes c where c.teacher_id=auth.uid()),'[]'),
    'students',coalesce((select jsonb_agg(to_jsonb(r)||jsonb_build_object('summary',coalesce(
      (select p.summary from public.student_progress p where p.student_id=r.id),'{}'),
      'lessonReads',(select count(*) from public.lesson_reads l where l.student_id=r.id)))
      from public.roster r join public.classes c on c.id=r.class_id where c.teacher_id=auth.uid() and r.active),'[]'),
    'lessons',coalesce((select jsonb_agg(to_jsonb(l) order by l.created_at desc) from public.lessons l join public.classes c on c.id=l.class_id where c.teacher_id=auth.uid()),'[]'),
    'classwork',coalesce((select jsonb_agg(to_jsonb(w) order by w.created_at desc) from public.classwork w join public.classes c on c.id=w.class_id where c.teacher_id=auth.uid()),'[]'),
    'submissions',coalesce((select jsonb_agg(to_jsonb(s)||jsonb_build_object('class_id',w.class_id,'title',w.title,'student_name',r.name))
      from public.submissions s join public.classwork w on w.id=s.work_id join public.classes c on c.id=w.class_id
      join public.roster r on r.id=s.student_id where c.teacher_id=auth.uid()),'[]'));
end;
$$;

revoke all on function private.work_assigned(public.classwork,uuid,uuid),private.classroom_member(),
  private.work_summary(public.classwork,public.submissions),
  public.save_classwork(uuid,text,text,text,jsonb,jsonb,uuid,timestamptz),public.begin_student_activity(uuid,boolean),
  public.submit_student_activity(uuid,jsonb,text),public.reopen_student_attempt(uuid,uuid),public.return_submission(uuid,integer,text),
  public.publish_text_lesson(uuid,text,text,uuid,text),public.get_lesson_for_read(uuid),public.record_lesson_read(uuid),
  public.publish_announcement(uuid,text,text),public.get_student_classroom(),public.teacher_workspace() from public,anon,authenticated;
grant execute on function public.save_classwork(uuid,text,text,text,jsonb,jsonb,uuid,timestamptz),public.begin_student_activity(uuid,boolean),
  public.submit_student_activity(uuid,jsonb,text),public.reopen_student_attempt(uuid,uuid),public.return_submission(uuid,integer,text),
  public.publish_text_lesson(uuid,text,text,uuid,text),public.get_lesson_for_read(uuid),public.record_lesson_read(uuid),
  public.publish_announcement(uuid,text,text),public.get_student_classroom(),public.teacher_workspace() to authenticated;
commit;
