-- Quests are played every day, so attendance covers every calendar day (Asia/Manila), weekends
-- included. A quest completed on a Saturday made a pending mark the sheet could not show: its week
-- view stopped at Friday and the page skipped weekends. The week view now spans Monday–Sunday.
begin;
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
        from generate_series(monday, monday + 6, interval '1 day') d
        left join public.attendance w on w.class_id=target_class and w.student_id=r.id and w.day=d::date)
    ) order by r.name)
    from public.roster r
    left join public.attendance a on a.class_id=target_class and a.student_id=r.id and a.day=target_day
    where r.class_id=target_class and r.active), '[]'::jsonb));
end;
$$;
commit;
