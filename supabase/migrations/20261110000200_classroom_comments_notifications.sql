begin;
-- Build 34: classroom comments (#6) and student notifications with an email
-- outbox (#4). Students, the class teacher and admins can read a class's
-- comments. Notifications are created only by the server: when classwork is
-- published, when a teacher sends a reminder, and when a due date is near.
-- (student_id, dedupe_key) is unique, so retries and repeated saves never
-- create a second alert or a second email.

---------------------------------------------------------------- comments
create table public.class_comments (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.classes(id),
  author_id uuid not null references auth.users(id) on delete cascade,
  author_role text not null check (author_role in ('student','teacher','admin')),
  author_name text not null check (length(author_name) between 1 and 100),
  body text not null check (length(btrim(body)) between 1 and 1000),
  client_id uuid,
  created_at timestamptz not null default now(),
  unique (author_id, client_id)
);
create index class_comments_recent on public.class_comments(class_id, created_at desc);
alter table public.class_comments enable row level security;
revoke all on public.class_comments from public,anon,authenticated;
grant select on public.class_comments to authenticated;
create policy class_comments_read on public.class_comments for select to authenticated
  using (private.is_admin() or private.owns_class(class_id) or private.student_in_class(class_id));
create trigger comments_changed after insert or update or delete on public.class_comments
  for each row execute function private.classroom_changed();

create function private.comment_json(c public.class_comments) returns jsonb
language sql stable set search_path='' as $$
  select jsonb_build_object('id',c.id,'authorName',c.author_name,'authorRole',c.author_role,
    'body',c.body,'postedAt',extract(epoch from c.created_at)*1000,'mine',c.author_id=auth.uid());
$$;

/** Students pass null for target_class: their own class is used. */
create function public.post_class_comment(target_class uuid, body text, client_id uuid default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare context jsonb; role text; name text; text_body text := btrim(coalesce(body,'')); saved public.class_comments;
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode='42501'; end if;
  if target_class is null then
    context := private.classroom_member();
    target_class := (context->>'classId')::uuid;
  end if;
  if private.student_in_class(target_class) then
    role := 'student';
    select r.name into name from public.roster r where r.auth_user_id=auth.uid() and r.class_id=target_class;
  elsif private.owns_class(target_class) and private.class_available(target_class) then
    role := 'teacher';
  elsif private.is_admin() then
    role := 'admin';
  else
    raise exception 'Only this class can comment here.' using errcode='42501';
  end if;
  if role <> 'student' then select p.display_name into name from public.profiles p where p.user_id=auth.uid(); end if;
  if not exists(select 1 from public.classes c where c.id=target_class and c.status='active') then
    raise exception 'This class is archived.' using errcode='42501';
  end if;
  if text_body = '' then raise exception 'Write a comment first.' using errcode='22023'; end if;
  if length(text_body) > 1000 then raise exception 'Comments can be up to 1,000 characters.' using errcode='22023'; end if;
  if client_id is not null then
    select * into saved from public.class_comments c where c.author_id=auth.uid() and c.client_id=post_class_comment.client_id;
    if found then return private.comment_json(saved) || jsonb_build_object('duplicate',true); end if;
  end if;
  if not private.take_rate_limit('comment:'||auth.uid(), 10) then
    raise exception 'You are commenting too fast. Wait a minute and try again.' using errcode='53400';
  end if;
  insert into public.class_comments(class_id,author_id,author_role,author_name,body,client_id)
    values (target_class,auth.uid(),role,coalesce(name,'Member'),text_body,post_class_comment.client_id)
    on conflict on constraint class_comments_author_id_client_id_key do nothing
    returning * into saved;
  if saved.id is null then
    select * into saved from public.class_comments c where c.author_id=auth.uid() and c.client_id=post_class_comment.client_id;
  end if;
  return private.comment_json(saved);
end;
$$;

/** Newest first, at most 100. Students pass null for their own class. */
create function public.list_class_comments(target_class uuid, max_count integer default 50) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null then raise exception 'Sign in first.' using errcode='42501'; end if;
  if target_class is null then target_class := (private.classroom_member()->>'classId')::uuid; end if;
  if not (private.is_admin() or private.owns_class(target_class) or private.student_in_class(target_class)) then
    raise exception 'Only this class can read these comments.' using errcode='42501';
  end if;
  return coalesce((select jsonb_agg(private.comment_json(c) order by c.created_at desc) from
    (select * from public.class_comments c where c.class_id=target_class
      order by c.created_at desc limit least(greatest(coalesce(max_count,50),1),100)) c),'[]');
end;
$$;

/** Authors remove their own comment; the class teacher and admins moderate. */
create function public.delete_class_comment(comment_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare target public.class_comments;
begin
  select * into target from public.class_comments c where c.id=comment_id;
  if not found then raise exception 'That comment is gone.' using errcode='22023'; end if;
  if not (target.author_id=auth.uid() or private.is_admin() or private.owns_class(target.class_id)) then
    raise exception 'You cannot remove this comment.' using errcode='42501';
  end if;
  delete from public.class_comments c where c.id=comment_id;
  return jsonb_build_object('deleted',true);
end;
$$;

----------------------------------------------------------- notifications
alter table public.school_settings add column student_email_template text not null default ''
  check (student_email_template = '' or (length(student_email_template) <= 200
    and student_email_template like '%{student_number}%@%'
    and student_email_template !~ '\s'));

create table public.student_notifications (
  id uuid primary key default gen_random_uuid(),
  student_id uuid not null references public.roster(id),
  class_id uuid not null references public.classes(id),
  kind text not null check (kind in ('new_quiz','new_activity','new_game','due_soon','reminder')),
  work_id uuid references public.classwork(id),
  title text not null check (length(title) between 1 and 220),
  body text not null default '' check (length(body) <= 600),
  dedupe_key text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  unique (student_id, dedupe_key)
);
create index student_notifications_recent on public.student_notifications(student_id, created_at desc);
alter table public.student_notifications enable row level security;
revoke all on public.student_notifications from public,anon,authenticated;
grant select on public.student_notifications to authenticated;
create policy student_notifications_read on public.student_notifications for select to authenticated
  using (private.is_admin() or private.owns_class(class_id) or exists
    (select 1 from public.roster r where r.id=student_id and r.auth_user_id=auth.uid() and r.active));
create trigger notifications_changed after insert or update or delete on public.student_notifications
  for each row execute function private.classroom_changed();

create table private.notification_emails (
  notification_id uuid primary key references public.student_notifications(id) on delete cascade,
  recipient text not null,
  status text not null default 'pending' check (status in ('pending','sending','sent','failed')),
  attempts integer not null default 0,
  last_error text not null default '',
  next_attempt_at timestamptz not null default now(),
  claimed_at timestamptz,
  sent_at timestamptz,
  created_at timestamptz not null default now()
);
create index notification_emails_due on private.notification_emails(status, next_attempt_at);
alter table private.notification_emails enable row level security;

-- Where the scheduler reaches the notify-email function. Filled per
-- environment by an operator; never in source control.
create table private.notification_dispatch (
  id text primary key check (id='default'),
  url text not null,
  secret text not null
);
alter table private.notification_dispatch enable row level security;
revoke all on private.notification_emails, private.notification_dispatch from public,anon,authenticated;

create function private.school_due_text(due timestamptz) returns text
language sql immutable set search_path='' as $$
  select case when due is null then 'No due date'
    else 'Due '||to_char(due at time zone 'Asia/Manila','Dy, DD Mon, FMHH12:MI AM')||' (Philippine time)' end;
$$;

create function private.student_email(student_number text) returns text
language sql stable security definer set search_path='' as $$
  select nullif(replace(s.student_email_template,'{student_number}',lower(student_number)),'')
  from public.school_settings s where s.id='school' and s.student_email_template<>'';
$$;

create function private.queue_notification_email() returns trigger
language plpgsql security definer set search_path='' as $$
declare address text;
begin
  select private.student_email(r.student_number) into address from public.roster r where r.id=new.student_id;
  if address is not null then
    insert into private.notification_emails(notification_id,recipient) values (new.id,address)
      on conflict (notification_id) do nothing;
  end if;
  return null;
end;
$$;
create trigger notification_email after insert on public.student_notifications
  for each row execute function private.queue_notification_email();

create function private.notify_published_work() returns trigger
language plpgsql security definer set search_path='' as $$
declare label text; kind text;
begin
  if new.status <> 'published' then return null; end if;
  kind := case new.type when 'quiz' then 'new_quiz' when 'boss' then 'new_game' else 'new_activity' end;
  label := case new.type when 'quiz' then 'New quiz' when 'boss' then 'New game' else 'New activity' end;
  insert into public.student_notifications(student_id,class_id,kind,work_id,title,body,dedupe_key)
    select r.id, new.class_id, kind, new.id, left(label||': '||new.title,220),
      c.subject||' · '||private.school_due_text(new.due_at), 'work:'||new.id
    from public.roster r join public.classes c on c.id=new.class_id
    where r.class_id=new.class_id and r.active and c.status='active'
      and private.work_assigned(new, r.id, new.class_id)
    on conflict (student_id,dedupe_key) do nothing;
  return null;
end;
$$;
create trigger work_notify after insert or update of status, config on public.classwork
  for each row execute function private.notify_published_work();

create function private.notify_reminder() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  insert into public.student_notifications(student_id,class_id,kind,work_id,title,body,dedupe_key)
    select new.student_id, new.class_id, 'reminder', new.work_id,
      left(coalesce('Reminder: '||w.title,'Reminder from your teacher'),220), left(new.message,600),
      'reminder:'||new.id
    from (select 1) one left join public.classwork w on w.id=new.work_id
    on conflict (student_id,dedupe_key) do nothing;
  return null;
end;
$$;
create trigger reminder_notify after insert on public.reminders
  for each row execute function private.notify_reminder();

/** Due within 24 hours and not yet turned in: one alert per student per due time. */
create function private.queue_due_reminders() returns integer
language plpgsql security definer set search_path='' as $$
declare added integer;
begin
  insert into public.student_notifications(student_id,class_id,kind,work_id,title,body,dedupe_key)
    select r.id, w.class_id, 'due_soon', w.id, left('Due soon: '||w.title,220),
      c.subject||' · '||private.school_due_text(w.due_at),
      'due:'||w.id||':'||extract(epoch from w.due_at)::bigint
    from public.classwork w join public.classes c on c.id=w.class_id and c.status='active'
    join public.roster r on r.class_id=w.class_id and r.active
    where w.status='published' and w.due_at > now() and w.due_at <= now() + interval '24 hours'
      and private.work_assigned(w, r.id, w.class_id)
      and not exists(select 1 from public.submissions s where s.work_id=w.id and s.student_id=r.id)
    on conflict (student_id,dedupe_key) do nothing;
  get diagnostics added = row_count;
  return added;
end;
$$;

/** Calls notify-email when emails are waiting. Needs pg_net and a dispatch row. */
create function private.dispatch_notification_emails() returns boolean
language plpgsql security definer set search_path='' as $$
declare target private.notification_dispatch;
begin
  if not exists(select 1 from pg_extension where extname='pg_net') then return false; end if;
  select * into target from private.notification_dispatch where id='default';
  if not found then return false; end if;
  if not exists(select 1 from private.notification_emails e where (e.status='pending' and e.next_attempt_at<=now())
      or (e.status='sending' and e.claimed_at < now() - interval '10 minutes')) then return false; end if;
  execute 'select net.http_post(url:=$1, headers:=$2, body:=$3, timeout_milliseconds:=20000)'
    using target.url, jsonb_build_object('Content-Type','application/json','x-edulearn-dispatch',target.secret), '{}'::jsonb;
  return true;
end;
$$;

---------------------------------------------------- student-facing RPCs
create function public.get_my_notifications() returns jsonb
language plpgsql security definer set search_path='' as $$
declare student uuid;
begin
  student := (private.classroom_member()->>'studentId')::uuid;
  return jsonb_build_object(
    'unread',(select count(*) from public.student_notifications n where n.student_id=student and n.read_at is null),
    'items',coalesce((select jsonb_agg(jsonb_build_object('id',n.id,'kind',n.kind,'title',n.title,'body',n.body,
      'workId',n.work_id,'createdAt',extract(epoch from n.created_at)*1000,'read',n.read_at is not null)
      order by n.created_at desc) from (select * from public.student_notifications n where n.student_id=student
        order by n.created_at desc limit 50) n),'[]'));
end;
$$;

/** Marks one notification, or all of them when notification_id is null. */
create function public.mark_notification_read(notification_id uuid default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare student uuid;
begin
  student := (private.classroom_member()->>'studentId')::uuid;
  if notification_id is not null and not exists(select 1 from public.student_notifications n
      where n.id=notification_id and n.student_id=student) then
    raise exception 'That notification is not yours.' using errcode='42501';
  end if;
  update public.student_notifications n set read_at=now()
    where n.student_id=student and n.read_at is null and (notification_id is null or n.id=notification_id);
  return jsonb_build_object('unread',(select count(*) from public.student_notifications n
    where n.student_id=student and n.read_at is null));
end;
$$;

create function public.save_student_email_template(template text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare value text := btrim(coalesce(template,''));
begin
  if not private.is_admin() then raise exception 'Active administrator required.' using errcode='42501'; end if;
  if value <> '' and (value not like '%{student_number}%@%' or value ~ '\s' or length(value) > 200) then
    raise exception 'Use a pattern like {student_number}@school.edu.ph.' using errcode='22023';
  end if;
  update public.school_settings s set student_email_template=value where s.id='school';
  return jsonb_build_object('template',value,
    'example',nullif(replace(value,'{student_number}','2026-0001'),''));
end;
$$;

------------------------------------------------- server (service role)
create function public.server_claim_notification_emails(max_count integer default 20) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Server only.' using errcode='42501'; end if;
  with picked as (
      select e.notification_id from private.notification_emails e
      where e.attempts < 5 and ((e.status='pending' and e.next_attempt_at<=now())
        or (e.status='sending' and e.claimed_at < now() - interval '10 minutes'))
      order by e.created_at limit least(greatest(coalesce(max_count,20),1),50)
      for update skip locked),
    claimed as (
      update private.notification_emails e set status='sending', attempts=e.attempts+1, claimed_at=now()
      from picked where e.notification_id=picked.notification_id returning e.*)
  select jsonb_agg(jsonb_build_object('id',n.id,'recipient',claimed.recipient,'attempt',claimed.attempts,
      'kind',n.kind,'title',n.title,'body',n.body,'workId',n.work_id,'studentName',r.name,
      'subject',c.subject,'className','Grade '||c.grade_level||' - '||c.section,'school',s.school_name))
    from claimed join public.student_notifications n on n.id=claimed.notification_id
    join public.roster r on r.id=n.student_id join public.classes c on c.id=n.class_id
    cross join public.school_settings s where s.id='school'
    into result;
  return coalesce(result,'[]');
end;
$$;

create function public.server_finish_notification_email(notification_id uuid, delivered boolean, error text default '') returns jsonb
language plpgsql security definer set search_path='' as $$
declare row private.notification_emails;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Server only.' using errcode='42501'; end if;
  update private.notification_emails e set
    status = case when delivered then 'sent' when e.attempts >= 5 then 'failed' else 'pending' end,
    sent_at = case when delivered then now() else e.sent_at end,
    last_error = case when delivered then '' else left(coalesce(error,''),500) end,
    next_attempt_at = case when delivered then e.next_attempt_at else now() + make_interval(mins => 2 * e.attempts) end
  where e.notification_id=server_finish_notification_email.notification_id and e.status='sending'
  returning * into row;
  if not found then return jsonb_build_object('updated',false); end if;
  return jsonb_build_object('updated',true,'status',row.status);
end;
$$;

---------------------------------------- classroom DTO: comments and unread
create or replace function public.get_student_classroom() returns jsonb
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
    'announcements',
      coalesce((select jsonb_agg(jsonb_build_object('id',m.id,
        'title',case when w.title is not null then 'Reminder: '||w.title
          else 'Reminder from '||coalesce(teacher.display_name,'your teacher') end,
        'body',m.message,'postedAt',extract(epoch from m.created_at)*1000,'pinned',true,'reminder',true)
        order by m.created_at desc)
        from public.reminders m left join public.classwork w on w.id=m.work_id
        where m.student_id=student and m.class_id=cls.id and m.created_at > now() - interval '14 days'),'[]')
      || coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'title',a.title,'body',a.body,
      'postedAt',extract(epoch from a.created_at)*1000,'pinned',false) order by a.created_at desc)
      from public.announcements a where a.class_id=cls.id),'[]'),
    'comments',coalesce((select jsonb_agg(private.comment_json(c) order by c.created_at desc) from
      (select * from public.class_comments c where c.class_id=cls.id order by c.created_at desc limit 50) c),'[]'),
    'unreadNotifications',(select count(*) from public.student_notifications n where n.student_id=student and n.read_at is null));
end;
$$;

-------------------------------------------------------------- privileges
revoke all on function private.comment_json(public.class_comments), private.school_due_text(timestamptz),
  private.student_email(text), private.queue_notification_email(), private.notify_published_work(),
  private.notify_reminder(), private.queue_due_reminders(), private.dispatch_notification_emails()
  from public,anon,authenticated;
revoke all on function public.post_class_comment(uuid,text,uuid), public.list_class_comments(uuid,integer),
  public.delete_class_comment(uuid), public.get_my_notifications(), public.mark_notification_read(uuid),
  public.save_student_email_template(text), public.server_claim_notification_emails(integer),
  public.server_finish_notification_email(uuid,boolean,text) from public,anon,authenticated;
grant execute on function public.post_class_comment(uuid,text,uuid), public.list_class_comments(uuid,integer),
  public.delete_class_comment(uuid), public.get_my_notifications(), public.mark_notification_read(uuid),
  public.save_student_email_template(text) to authenticated;
grant execute on function public.server_claim_notification_emails(integer),
  public.server_finish_notification_email(uuid,boolean,text) to service_role;

-- Scheduling: due-date alerts every 15 minutes, the email sender every minute.
-- Skipped where pg_cron is unavailable (local tests).
do $$ begin
  if exists(select 1 from pg_available_extensions where name='pg_cron') then
    create extension if not exists pg_cron;
    if exists(select 1 from pg_available_extensions where name='pg_net') then
      create extension if not exists pg_net with schema extensions;
    end if;
    perform cron.schedule('edulearn-due-reminders','*/15 * * * *','select private.queue_due_reminders()');
    perform cron.schedule('edulearn-notify-email','* * * * *','select private.dispatch_notification_emails()');
  end if;
end $$;
commit;
