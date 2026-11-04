begin;
-- Teacher attendance and one-way student reminders for the connected classroom.
-- Both are written only through owner-checked RPCs. Students never read these
-- tables directly; reminders reach them through get_student_classroom as
-- pinned posts, which the existing mobile Classroom already displays.

create function private.school_today() returns date
language sql stable set search_path='' as $$
  select (now() at time zone 'Asia/Manila')::date;
$$;

create table public.attendance (
  class_id uuid not null references public.classes(id),
  student_id uuid not null references public.roster(id),
  day date not null,
  status text not null check (status in ('present','late','absent','excused')),
  remark text not null default '' check (length(remark) <= 200),
  recorded_by uuid not null references public.profiles(user_id),
  updated_at timestamptz not null default now(),
  primary key (class_id, student_id, day)
);
alter table public.attendance enable row level security;
revoke all on public.attendance from public,anon,authenticated;
grant select on public.attendance to authenticated;
create policy attendance_read on public.attendance for select to authenticated
  using (private.is_admin() or private.owns_class(class_id));

create table public.reminders (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.classes(id),
  student_id uuid not null references public.roster(id),
  work_id uuid references public.classwork(id),
  message text not null check (length(btrim(message)) between 1 and 500),
  sent_by uuid not null references public.profiles(user_id),
  created_at timestamptz not null default now()
);
create index reminders_student_recent on public.reminders(student_id, created_at desc);
create index reminders_class_recent on public.reminders(class_id, created_at desc);
alter table public.reminders enable row level security;
revoke all on public.reminders from public,anon,authenticated;
grant select on public.reminders to authenticated;
create policy reminders_read on public.reminders for select to authenticated
  using (private.is_admin() or private.owns_class(class_id));

-- A sent reminder bumps the class revision so open student apps refresh.
create trigger reminders_changed after insert or update or delete on public.reminders
  for each row execute function private.classroom_changed();

/** One school day for one class: saved marks, app activity hints and the week. */
create function public.attendance_sheet(target_class uuid, target_day date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare monday date;
begin
  if not private.owns_class(target_class) then
    raise exception 'Class ownership required.' using errcode='42501';
  end if;
  if target_day is null then raise exception 'Choose a day.' using errcode='22023'; end if;
  monday := target_day - (extract(isodow from target_day)::int - 1);
  return jsonb_build_object(
    'day', target_day,
    'today', private.school_today(),
    'savedAt', (select max(a.updated_at) from public.attendance a
      where a.class_id=target_class and a.day=target_day),
    'students', coalesce((select jsonb_agg(jsonb_build_object(
      'id', r.id, 'name', r.name, 'studentNumber', r.student_number,
      'status', a.status, 'remark', coalesce(a.remark, ''),
      'activeThatDay',
        exists(select 1 from public.lesson_reads lr where lr.student_id=r.id
          and (lr.read_at at time zone 'Asia/Manila')::date=target_day)
        or exists(select 1 from public.submissions s where s.student_id=r.id
          and (s.submitted_at at time zone 'Asia/Manila')::date=target_day)
        or exists(select 1 from public.student_progress p where p.student_id=r.id
          and (p.updated_at at time zone 'Asia/Manila')::date=target_day),
      'week', (select jsonb_agg(jsonb_build_object('day', d::date, 'status', w.status) order by d)
        from generate_series(monday, monday + 4, interval '1 day') d
        left join public.attendance w on w.class_id=target_class and w.student_id=r.id and w.day=d::date)
    ) order by r.name)
    from public.roster r
    left join public.attendance a on a.class_id=target_class and a.student_id=r.id and a.day=target_day
    where r.class_id=target_class and r.active), '[]'::jsonb));
end;
$$;

/** Saves marks for one day: records = [{studentId, status, remark}]. */
create function public.save_attendance(target_class uuid, target_day date, records jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare item jsonb; student uuid; mark text; note text; saved integer := 0;
begin
  if not private.owns_class(target_class) then
    raise exception 'Class ownership required.' using errcode='42501';
  end if;
  if not private.take_rate_limit('attendance:' || auth.uid()::text, 60) then
    raise exception 'Too many saves. Wait a minute and try again.' using errcode='22023';
  end if;
  if target_day is null or target_day > private.school_today() then
    raise exception 'Attendance cannot be saved for a future day.' using errcode='22023';
  end if;
  if jsonb_typeof(records) is distinct from 'array' or jsonb_array_length(records) = 0
     or jsonb_array_length(records) > 200 then
    raise exception 'Mark at least one student.' using errcode='22023';
  end if;
  for item in select value from jsonb_array_elements(records) loop
    begin
      student := (item->>'studentId')::uuid;
    exception when others then
      raise exception 'Unknown student.' using errcode='22023';
    end;
    mark := item->>'status';
    note := btrim(coalesce(item->>'remark', ''));
    if mark is null or mark not in ('present','late','absent','excused') then
      raise exception 'Choose present, late, absent or excused.' using errcode='22023';
    end if;
    if length(note) > 200 then
      raise exception 'Keep remarks under 200 characters.' using errcode='22023';
    end if;
    if not exists(select 1 from public.roster r where r.id=student and r.class_id=target_class and r.active) then
      raise exception 'That student is not on this class roster.' using errcode='22023';
    end if;
    insert into public.attendance(class_id, student_id, day, status, remark, recorded_by, updated_at)
      values (target_class, student, target_day, mark, note, auth.uid(), now())
      on conflict (class_id, student_id, day) do update
      set status=excluded.status, remark=excluded.remark,
          recorded_by=excluded.recorded_by, updated_at=excluded.updated_at;
    saved := saved + 1;
  end loop;
  return jsonb_build_object('saved', saved, 'savedAt', now());
end;
$$;

/** Sends the same one-way reminder to each listed student of the class. */
create function public.send_reminder(target_class uuid, students uuid[], message text, work uuid)
returns jsonb
language plpgsql security definer set search_path='' as $$
declare body text := btrim(coalesce(message, '')); targets uuid[];
begin
  if not private.owns_class(target_class) then
    raise exception 'Class ownership required.' using errcode='42501';
  end if;
  if not private.take_rate_limit('reminder:' || auth.uid()::text, 20) then
    raise exception 'Too many reminders at once. Wait a minute and try again.' using errcode='22023';
  end if;
  if length(body) not between 1 and 500 then
    raise exception 'Write a reminder of 1 to 500 characters.' using errcode='22023';
  end if;
  select coalesce(array_agg(distinct s), '{}') into targets from unnest(coalesce(students, '{}')) s;
  if cardinality(targets) = 0 or cardinality(targets) > 200 then
    raise exception 'Choose at least one student.' using errcode='22023';
  end if;
  if exists(select 1 from unnest(targets) s where not exists(
      select 1 from public.roster r where r.id=s and r.class_id=target_class and r.active)) then
    raise exception 'Every student must be on this class roster.' using errcode='22023';
  end if;
  if work is not null and not exists(select 1 from public.classwork w where w.id=work and w.class_id=target_class) then
    raise exception 'That classwork is not in this class.' using errcode='22023';
  end if;
  insert into public.reminders(class_id, student_id, work_id, message, sent_by)
    select target_class, s, work, body, auth.uid() from unnest(targets) s;
  return jsonb_build_object('sent', cardinality(targets));
end;
$$;

-- Unchanged except that the student's reminders from the last 14 days are
-- listed first in announcements as pinned posts.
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
      from public.announcements a where a.class_id=cls.id),'[]'));
end;
$$;

revoke all on function private.school_today(),
  public.attendance_sheet(uuid,date),public.save_attendance(uuid,date,jsonb),
  public.send_reminder(uuid,uuid[],text,uuid) from public,anon,authenticated;
grant execute on function public.attendance_sheet(uuid,date),public.save_attendance(uuid,date,jsonb),
  public.send_reminder(uuid,uuid[],text,uuid) to authenticated;
commit;
