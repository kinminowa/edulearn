begin;
-- Follow-up to 20261028000100_attendance_reminders.
--
-- 1. 20261025000100_revoked_sessions gave every public table a restrictive
--    active-session policy, but only tables that existed then. Data API calls
--    are already stopped by the pre-request hook; these policies cover any
--    other path that evaluates RLS directly, as on the older tables.
-- 2. A reminder shows the cited classwork's title to the student. Only allow
--    work the student can already see (published and assigned to them), so a
--    draft or another student's work cannot leak its title.

create policy active_session_required on public.attendance as restrictive for all to authenticated
  using ((select private.has_active_session())) with check ((select private.has_active_session()));
create policy active_session_required on public.reminders as restrictive for all to authenticated
  using ((select private.has_active_session())) with check ((select private.has_active_session()));

/** Sends the same one-way reminder to each listed student of the class. */
create or replace function public.send_reminder(target_class uuid, students uuid[], message text, work uuid)
returns jsonb
language plpgsql security definer set search_path='' as $$
declare body text := btrim(coalesce(message, '')); targets uuid[]; cited public.classwork;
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
  if work is not null then
    select * into cited from public.classwork w where w.id=work and w.class_id=target_class;
    if not found then
      raise exception 'That classwork is not in this class.' using errcode='22023';
    end if;
    if exists(select 1 from unnest(targets) s where not private.work_assigned(cited, s, target_class)) then
      raise exception 'Remind students only about published work assigned to them.' using errcode='22023';
    end if;
  end if;
  insert into public.reminders(class_id, student_id, work_id, message, sent_by)
    select target_class, s, work, body, auth.uid() from unnest(targets) s;
  return jsonb_build_object('sent', cardinality(targets));
end;
$$;
commit;
