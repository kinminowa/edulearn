-- Phase 4: class insights and admin automation.
--  * class_insights: weak topics, inactive learners and most-missed items, computed from real
--    records (quiz answers, AI-checked answers, game progress, lesson reads). No AI needed.
--  * Weekly AI summaries per class are drafts the teacher approves. The AI only ever sees
--    anonymous aggregates ("Learner 3"), never names.
--  * School reports (weekly activity, top performers, inactive users) are built in SQL every
--    Monday morning by pg_cron, or on demand by an administrator, and exported as PDF/Excel.
begin;

---------------------------------------------------------------- per-item results
-- One row per answered quiz item on each learner's latest attempt.
create function private.item_results(target_class uuid)
returns table(work_id uuid, title text, student_id uuid, item_key text, question text, topic text, correct boolean, explanation text)
language plpgsql stable security definer set search_path='' as $$
declare sub record; questions jsonb; attempt private.student_attempts; answers jsonb; original integer; pos integer; q jsonb; a jsonb; choice integer;
begin
  for sub in select s.work_id, s.student_id, s.attempt_count, w.title as work_title from public.submissions s
      join public.classwork w on w.id=s.work_id
      where w.class_id=target_class and w.type in('quiz','boss') and s.attempt_count>0 loop
    select cq.questions into questions from private.classwork_questions cq where cq.work_id=sub.work_id;
    select * into attempt from private.student_attempts x where x.work_id=sub.work_id and x.student_id=sub.student_id;
    select sa.answers into answers from private.submission_attempts sa where sa.work_id=sub.work_id and sa.student_id=sub.student_id and sa.number=sub.attempt_count;
    continue when attempt.work_id is null or attempt.number<>sub.attempt_count or jsonb_typeof(answers) is distinct from 'array' or questions is null;
    pos:=0;
    for original in select jsonb_array_elements_text(attempt.question_order)::integer loop
      q:=questions->original;a:=answers->pos;pos:=pos+1;
      work_id:=sub.work_id;title:=sub.work_title;student_id:=sub.student_id;
      item_key:=coalesce(q->>'id','q'||original);question:=q->>'text';
      topic:=coalesce(nullif(btrim(q->>'topic'),''),sub.work_title);explanation:=q->>'explanation';
      begin
        if q->>'type'='shortAnswer' then
          correct:=private.same_answer(a#>>'{}',q->>'answer')
            or exists(select 1 from jsonb_array_elements_text(coalesce(q->'acceptable','[]')) v where private.same_answer(a#>>'{}',v))
            or exists(select 1 from public.answer_reviews r where r.work_id=sub.work_id and r.student_id=sub.student_id
              and r.attempt_number=sub.attempt_count and r.question_id=item_key and r.credited);
        else
          choice:=(attempt.choice_orders->original::text->>((a#>>'{}')::integer))::integer;
          correct:=choice=(q->>'correctIndex')::integer;
        end if;
      exception when others then correct:=false;
      end;
      return next;
    end loop;
  end loop;
end;
$$;

-- Insights for one class. Names are included for the teacher's own screen only.
create function private.build_class_insights(target_class uuid, inactive_days integer default 7) returns jsonb
language sql stable security definer set search_path='' as $$
  with learners as (
    select r.id, r.name, coalesce((p.summary->>'xp')::numeric,0) as xp,
      greatest(p.updated_at,
        (select max(s.submitted_at) from public.submissions s where s.student_id=r.id),
        (select max(l.read_at) from public.lesson_reads l where l.student_id=r.id)) as last_active
    from public.roster r left join public.student_progress p on p.student_id=r.id
    where r.class_id=target_class and r.active),
  items as (select * from private.item_results(target_class)),
  topics as (select topic, avg(case when correct then 1.0 else 0 end) as accuracy, count(*) as attempts
    from items group by topic having count(*)>=2),
  missed as (select work_id, min(title) as title, item_key, min(question) as question, min(explanation) as explanation,
      avg(case when correct then 0.0 else 1 end) as miss_rate, count(*) as attempts
    from items group by work_id, item_key having count(*)>=2)
  select jsonb_build_object(
    'className',(select c.grade_level||' – '||c.section from public.classes c where c.id=target_class),
    'students',(select count(*) from learners),
    'activeLast7Days',(select count(*) from learners where last_active>=now()-interval '7 days'),
    'averageXp',(select coalesce(round(avg(xp),1),0) from learners),
    'inactiveDays',inactive_days,
    'inactive',coalesce((select jsonb_agg(jsonb_build_object('studentId',id,'name',name,
        'daysIdle',case when last_active is null then null else extract(day from now()-last_active)::integer end) order by last_active nulls first)
      from learners where last_active is null or last_active<now()-make_interval(days=>inactive_days)),'[]'),
    'weakTopics',coalesce((select jsonb_agg(jsonb_build_object('topic',topic,'accuracy',round(accuracy,2),'attempts',attempts) order by accuracy, attempts desc)
      from (select * from topics where accuracy<0.75 order by accuracy limit 8) t),'[]'),
    'missedItems',coalesce((select jsonb_agg(jsonb_build_object('workId',work_id,'title',title,'question',question,'explanation',explanation,
        'missRate',round(miss_rate,2),'attempts',attempts) order by miss_rate desc, attempts desc)
      from (select * from missed where miss_rate>=0.5 order by miss_rate desc, attempts desc limit 10) m),'[]'));
$$;

create function public.class_insights(class_id uuid, inactive_days integer default 7) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
  if not (private.owns_class(class_id) or private.is_admin()) then raise exception 'Class access denied.' using errcode='42501'; end if;
  if inactive_days not between 1 and 60 then raise exception 'Choose 1 to 60 days.' using errcode='22023'; end if;
  return private.build_class_insights(class_id,inactive_days);
end;
$$;

create function public.server_class_insights(class_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$ select private.build_class_insights(class_id,7); $$;

---------------------------------------------------------------- weekly AI summaries (drafts)
create table public.ai_class_summaries (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.classes(id),
  week_start date not null,
  insight jsonb not null check(jsonb_typeof(insight)='object'),
  stats jsonb not null default '{}' check(jsonb_typeof(stats)='object'),
  status text not null default 'draft' check(status in('draft','approved','dismissed')),
  generated_by text not null check(generated_by in('teacher','schedule')),
  provider text not null default '',
  created_at timestamptz not null default now(),
  decided_at timestamptz, decided_by uuid
);
create index ai_class_summaries_class on public.ai_class_summaries(class_id, created_at desc);
alter table public.ai_class_summaries enable row level security;
revoke all on public.ai_class_summaries from public, anon, authenticated;
grant select on public.ai_class_summaries to authenticated;
create policy ai_class_summaries_owner on public.ai_class_summaries for select to authenticated
  using(private.owns_class(class_id) or private.is_admin());

create function public.decide_class_summary(summary_id uuid, approve boolean, insight jsonb default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare s public.ai_class_summaries;
begin
  select * into s from public.ai_class_summaries x where x.id=summary_id for update;
  if not found or not private.owns_class(s.class_id) then raise exception 'Summary access denied.' using errcode='42501'; end if;
  if insight is not null and (jsonb_typeof(insight)<>'object' or length(insight::text)>20000) then
    raise exception 'Invalid summary.' using errcode='22023'; end if;
  update public.ai_class_summaries x set status=case when approve then 'approved' else 'dismissed' end,
    insight=coalesce(decide_class_summary.insight,x.insight),decided_at=now(),decided_by=auth.uid() where x.id=s.id;
  return jsonb_build_object('status',case when approve then 'approved' else 'dismissed' end);
end;
$$;

-- Classes due a scheduled summary this week (for the automation worker).
create function public.server_classes_due_summary() returns jsonb
language sql stable security definer set search_path='' as $$
  select coalesce(jsonb_agg(jsonb_build_object('classId',c.id,'teacherId',c.teacher_id)),'[]') from public.classes c
  join public.profiles p on p.user_id=c.teacher_id and p.active
  where c.status='active' and not exists(select 1 from public.ai_class_summaries s where s.class_id=c.id
    and s.generated_by='schedule' and s.week_start=date_trunc('week',(now() at time zone 'Asia/Manila'))::date);
$$;

---------------------------------------------------------------- school reports
create table public.school_reports (
  id uuid primary key default gen_random_uuid(),
  kind text not null check(kind in('weekly_activity','top_performers','inactive_users')),
  period_start date not null, period_end date not null,
  data jsonb not null check(jsonb_typeof(data)='object'),
  generated_by text not null check(generated_by in('admin','schedule')),
  created_at timestamptz not null default now(),
  constraint school_reports_one_per_period unique(kind, period_start, period_end)
);
alter table public.school_reports enable row level security;
revoke all on public.school_reports from public, anon, authenticated;
grant select on public.school_reports to authenticated;
create policy school_reports_admin on public.school_reports for select to authenticated using(private.is_admin());

create function private.build_school_report(kind text, period_start date, period_end date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare since timestamptz:=(period_start::timestamp at time zone 'Asia/Manila');
  until timestamptz:=((period_end+1)::timestamp at time zone 'Asia/Manila');
begin
  if kind='weekly_activity' then
    return jsonb_build_object('columns',jsonb_build_array('Class','Teacher','Learners','Active learners','Quiz/activity submissions','Lessons read','Average XP'),
      'rows',coalesce((select jsonb_agg(jsonb_build_array(c.grade_level||' – '||c.section,coalesce(t.display_name,'—'),
        (select count(*) from public.roster r where r.class_id=c.id and r.active),
        (select count(distinct r.id) from public.roster r left join public.student_progress p on p.student_id=r.id
          where r.class_id=c.id and r.active and (p.updated_at between since and until
            or exists(select 1 from public.submissions s where s.student_id=r.id and s.submitted_at between since and until)
            or exists(select 1 from public.lesson_reads l where l.student_id=r.id and l.read_at between since and until))),
        (select count(*) from public.submissions s join public.classwork w on w.id=s.work_id where w.class_id=c.id and s.submitted_at between since and until),
        (select count(*) from public.lesson_reads l join public.lessons x on x.id=l.lesson_id where x.class_id=c.id and l.read_at between since and until),
        (select coalesce(round(avg((p.summary->>'xp')::numeric)),0) from public.roster r join public.student_progress p on p.student_id=r.id where r.class_id=c.id and r.active))
        order by c.grade_level, c.section)
      from public.classes c left join public.profiles t on t.user_id=c.teacher_id where c.status='active'),'[]'));
  elsif kind='top_performers' then
    return jsonb_build_object('columns',jsonb_build_array('Rank','Learner','Class','Game XP','Quest days completed','Average quiz score'),
      'rows',coalesce((select jsonb_agg(jsonb_build_array(rank,name,class_name,xp,days,score) order by rank) from (
        select row_number() over(order by coalesce((p.summary->>'xp')::numeric,0) desc, r.name) as rank, r.name,
          c.grade_level||' – '||c.section as class_name, coalesce(round((p.summary->>'xp')::numeric)::integer,0) as xp,
          coalesce(round((p.summary->>'completedDays')::numeric)::integer,0) as days,
          coalesce((select round(100*avg(s.score::numeric/nullif(s.max_score,0)))||'%' from public.submissions s
            where s.student_id=r.id and s.score is not null),'—') as score
        from public.roster r join public.classes c on c.id=r.class_id and c.status='active'
        left join public.student_progress p on p.student_id=r.id where r.active
        order by coalesce((p.summary->>'xp')::numeric,0) desc, r.name limit 10) top),'[]'));
  elsif kind='inactive_users' then
    return jsonb_build_object('columns',jsonb_build_array('Type','Name','Class / email','Last activity'),
      'rows',coalesce((select jsonb_agg(x order by x->>0, x->>3 nulls first) from (
        select jsonb_build_array('Learner',r.name,c.grade_level||' – '||c.section,
          coalesce(to_char(greatest(p.updated_at,(select max(s.submitted_at) from public.submissions s where s.student_id=r.id))
            at time zone 'Asia/Manila','YYYY-MM-DD'),'Never')) as x
        from public.roster r join public.classes c on c.id=r.class_id and c.status='active'
        left join public.student_progress p on p.student_id=r.id
        where r.active and coalesce(greatest(p.updated_at,(select max(s.submitted_at) from public.submissions s where s.student_id=r.id)),'-infinity')<since
        union all
        select jsonb_build_array('Teacher',t.display_name,coalesce(t.email,''),
          coalesce(to_char(u.last_sign_in_at at time zone 'Asia/Manila','YYYY-MM-DD'),'Never'))
        from public.profiles t join auth.users u on u.id=t.user_id
        where t.role='teacher' and t.active and coalesce(u.last_sign_in_at,'-infinity')<since) rows),'[]'));
  end if;
  raise exception 'Unknown report.' using errcode='22023';
end;
$$;

-- Builds (or refreshes) all three reports for the week ending period_end. Idempotent.
create function private.store_school_reports(period_end date, generated_by text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare k text; start_day date:=period_end-6; ids jsonb:='[]'; rid uuid;
begin
  foreach k in array array['weekly_activity','top_performers','inactive_users'] loop
    insert into public.school_reports(kind,period_start,period_end,data,generated_by)
      values(k,start_day,period_end,private.build_school_report(k,start_day,period_end),generated_by)
      on conflict on constraint school_reports_one_per_period do update set data=excluded.data,generated_by=excluded.generated_by,created_at=now()
      returning id into rid;
    ids:=ids||to_jsonb(rid);
  end loop;
  return jsonb_build_object('reports',ids,'periodStart',start_day,'periodEnd',period_end);
end;
$$;

create function public.generate_school_reports(period_end date default null) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
  if not private.is_admin() then raise exception 'Administrator access required.' using errcode='42501'; end if;
  return private.store_school_reports(coalesce(period_end,(now() at time zone 'Asia/Manila')::date),'admin');
end;
$$;

-- Monday 06:00 Asia/Manila: last week's reports, no button needed.
create function private.scheduled_school_reports() returns jsonb
language sql security definer set search_path='' as $$
  select private.store_school_reports((now() at time zone 'Asia/Manila')::date-1,'schedule');
$$;

create function private.dispatch_weekly_summaries() returns boolean
language plpgsql security definer set search_path='' as $$
declare target private.automation_dispatch;
begin
  if not exists(select 1 from pg_extension where extname='pg_net') then return false; end if;
  select * into target from private.automation_dispatch where id='automation';
  if not found then return false; end if;
  execute 'select net.http_post(url:=$1, headers:=$2, body:=$3, timeout_milliseconds:=60000)'
    using target.url, jsonb_build_object('Content-Type','application/json','x-edulearn-dispatch',target.secret), '{"job":"weekly_summaries"}'::jsonb;
  return true;
end;
$$;

revoke all on function private.item_results(uuid), private.build_class_insights(uuid,integer), private.build_school_report(text,date,date),
  private.store_school_reports(date,text), private.scheduled_school_reports(), private.dispatch_weekly_summaries() from public, anon, authenticated;
revoke all on function public.class_insights(uuid,integer), public.server_class_insights(uuid), public.decide_class_summary(uuid,boolean,jsonb),
  public.server_classes_due_summary(), public.generate_school_reports(date) from public, anon, authenticated;
grant execute on function public.class_insights(uuid,integer), public.decide_class_summary(uuid,boolean,jsonb),
  public.generate_school_reports(date) to authenticated;
grant execute on function public.server_class_insights(uuid), public.server_classes_due_summary() to service_role;

-- Private bucket for exported reports: administrators only, short-lived signed links.
do $$ begin
  if to_regclass('storage.buckets') is not null then
    insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
      ('school-reports','school-reports',false,10485760,array['application/pdf','text/csv',
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'])
      on conflict(id) do nothing;
    create policy school_reports_admin_write on storage.objects for insert to authenticated
      with check (bucket_id='school-reports' and private.is_admin() and (storage.foldername(name))[1]=auth.uid()::text);
    create policy school_reports_admin_read on storage.objects for select to authenticated
      using (bucket_id='school-reports' and private.is_admin());
  end if;
end $$;

-- Weekly schedules (UTC): reports Sunday 22:00 = Monday 06:00 Manila; AI summaries 30 min later.
do $$ begin
  if exists(select 1 from pg_extension where extname='pg_cron') then
    perform cron.schedule('edulearn-school-reports','0 22 * * 0','select private.scheduled_school_reports()');
    perform cron.schedule('edulearn-weekly-summaries','30 22 * * 0','select private.dispatch_weekly_summaries()');
  end if;
end $$;
commit;
