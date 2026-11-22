-- Attendance from daily quests. "The teacher always has the final say."
-- * When a learner completes a quest day (meets its objectives: every discovery claimed, then
--   "complete day"), they are marked Present for that calendar day in Asia/Manila, as a PENDING
--   record (confirmed=false, source='quest'). Starting a quest without completing it is not enough;
--   it only shows as "used the app this day".
-- * A pending mark never overwrites a teacher's mark, and nothing is ever auto-confirmed.
-- * Teachers confirm one by one (save_attendance), change the status, or confirm all pending marks
--   for a day (confirm_attendance). Only confirmed records count as final.
-- * A late make-up (completing a missed quest day on a later date) marks the day it was actually
--   played; the missed day stays for the teacher to decide (absent, excused…). The record keeps the
--   quest day ID so the teacher can see what was made up.
begin;

alter table public.attendance
  add column confirmed boolean not null default true,
  add column source text not null default 'teacher' check (source in ('teacher','quest')),
  add column quest_day_id text check (quest_day_id is null or length(quest_day_id) <= 80),
  add column detected_at timestamptz;
create index attendance_pending on public.attendance(class_id, day) where not confirmed;

-- Live updates: an attendance change bumps the class event like other classroom data.
create trigger attendance_changed after insert or update or delete on public.attendance
  for each row execute function private.classroom_changed();

-- Detects newly completed quest days from the server-computed progress summary.
create function private.quest_attendance() returns trigger
language plpgsql security definer set search_path='' as $$
declare before_ids jsonb; after_ids jsonb; new_day text; cls uuid; teacher uuid; today date;
begin
  begin
    after_ids:=coalesce(new.summary->'completedDayIds','[]'::jsonb);
    before_ids:=case when tg_op='UPDATE' then coalesce(old.summary->'completedDayIds','[]'::jsonb) else '[]'::jsonb end;
    select v into new_day from jsonb_array_elements_text(after_ids) v
      where not before_ids ? v order by v desc limit 1;
    if new_day is null then return new; end if;
    select r.class_id, c.teacher_id into cls, teacher from public.roster r join public.classes c on c.id=r.class_id
      where r.id=new.student_id and r.active and c.status='active';
    if cls is null then return new; end if;
    today:=private.school_today();
    insert into public.attendance(class_id,student_id,day,status,remark,recorded_by,updated_at,confirmed,source,quest_day_id,detected_at)
      values(cls,new.student_id,today,'present','',teacher,now(),false,'quest',new_day,now())
      on conflict (class_id,student_id,day) do nothing;   -- a teacher's mark (or an earlier pending one) wins
  exception when others then
    raise warning 'quest attendance skipped: %', sqlerrm;   -- never block a game save
  end;
  return new;
end;
$$;
create trigger student_progress_quest_attendance after insert or update of summary on public.student_progress
  for each row execute function private.quest_attendance();

-- Sheet: adds confirmation state, source and the completed quest day.
create or replace function public.attendance_sheet(target_class uuid, target_day date) returns jsonb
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
      where a.class_id=target_class and a.day=target_day and a.confirmed),
    'pending', (select count(*) from public.attendance a where a.class_id=target_class and a.day=target_day and not a.confirmed),
    'students', coalesce((select jsonb_agg(jsonb_build_object(
      'id', r.id, 'name', r.name, 'studentNumber', r.student_number,
      'status', a.status, 'remark', coalesce(a.remark, ''),
      'confirmed', coalesce(a.confirmed, false), 'source', a.source, 'questDayId', a.quest_day_id,
      'activeThatDay',
        exists(select 1 from public.lesson_reads lr where lr.student_id=r.id
          and (lr.read_at at time zone 'Asia/Manila')::date=target_day)
        or exists(select 1 from public.submissions s where s.student_id=r.id
          and (s.submitted_at at time zone 'Asia/Manila')::date=target_day)
        or exists(select 1 from public.student_progress p where p.student_id=r.id
          and (p.updated_at at time zone 'Asia/Manila')::date=target_day),
      'week', (select jsonb_agg(jsonb_build_object('day', d::date, 'status', w.status, 'confirmed', w.confirmed) order by d)
        from generate_series(monday, monday + 4, interval '1 day') d
        left join public.attendance w on w.class_id=target_class and w.student_id=r.id and w.day=d::date)
    ) order by r.name)
    from public.roster r
    left join public.attendance a on a.class_id=target_class and a.student_id=r.id and a.day=target_day
    where r.class_id=target_class and r.active), '[]'::jsonb));
end;
$$;

-- A teacher's save is always final (confirmed), whatever the previous source.
create or replace function private.confirm_on_teacher_save() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is not null and new.recorded_by=auth.uid() and private.owns_class(new.class_id) then
    new.confirmed:=true;
    if tg_op='INSERT' then new.source:='teacher'; end if;
  end if;
  return new;
end;
$$;
create trigger attendance_teacher_confirms before insert or update on public.attendance
  for each row execute function private.confirm_on_teacher_save();

-- "Confirm all": finalises every pending quest mark for one class and day.
create function public.confirm_attendance(target_class uuid, target_day date) returns jsonb
language plpgsql security definer set search_path='' as $$
declare n integer;
begin
  if not private.owns_class(target_class) then raise exception 'Class ownership required.' using errcode='42501'; end if;
  update public.attendance a set confirmed=true, recorded_by=auth.uid(), updated_at=now()
    where a.class_id=target_class and a.day=target_day and not a.confirmed;
  get diagnostics n=row_count;
  return jsonb_build_object('confirmed', n);
end;
$$;

revoke all on function private.quest_attendance(), private.confirm_on_teacher_save() from public, anon, authenticated;
revoke all on function public.confirm_attendance(uuid,date) from public, anon, authenticated;
grant execute on function public.confirm_attendance(uuid,date) to authenticated;

-- Realtime for the admin Students page (attendance embedded in the roster query).
do $$ begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime')
     and not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='attendance') then
    alter publication supabase_realtime add table public.attendance;
  end if;
end $$;
commit;
