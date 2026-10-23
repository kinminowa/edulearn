begin;
-- Payload-free invalidations let mobile clients refresh private DTOs without
-- publishing teacher-only submissions or answer keys to student subscriptions.
create table public.classroom_events (
  class_id uuid primary key references public.classes(id) on delete cascade,
  revision bigint not null default 1,updated_at timestamptz not null default now()
);
alter table public.classroom_events enable row level security;
revoke all on public.classroom_events from public,anon,authenticated;
grant select on public.classroom_events to authenticated;
create policy events_read on public.classroom_events for select to authenticated
  using(private.is_admin() or private.owns_class(class_id) or private.student_in_class(class_id));

create function private.bump_classroom_event(target uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
  if target is null or not exists(select 1 from public.classes where id=target) then return; end if;
  insert into public.classroom_events(class_id) values(target)
    on conflict(class_id) do update set revision=public.classroom_events.revision+1,updated_at=clock_timestamp();
end;
$$;
create function private.classroom_changed() returns trigger
language plpgsql security definer set search_path='' as $$
declare doc jsonb; previous jsonb; target uuid;
begin
  if tg_op='DELETE' then doc:=to_jsonb(old);else doc:=to_jsonb(new);end if;
  if tg_op='UPDATE' then previous:=to_jsonb(old);end if;
  if tg_table_name='profiles' then
    for target in select id from public.classes where teacher_id=(doc->>'user_id')::uuid order by id loop
      perform private.bump_classroom_event(target);
    end loop;
  elsif tg_table_name='student_progress' then
    select class_id into target from public.roster where id=(doc->>'student_id')::uuid;
    perform private.bump_classroom_event(target);
  elsif tg_table_name='submissions' then
    select class_id into target from public.classwork where id=(doc->>'work_id')::uuid;
    perform private.bump_classroom_event(target);
  elsif tg_table_name='lesson_reads' then
    select class_id into target from public.lessons where id=(doc->>'lesson_id')::uuid;
    perform private.bump_classroom_event(target);
  else
    for target in select distinct value::uuid from jsonb_array_elements_text(jsonb_build_array(doc->>'class_id',previous->>'class_id')) value where value is not null order by value::uuid loop
      perform private.bump_classroom_event(target);
    end loop;
  end if;
  return null;
end;
$$;
revoke all on function private.bump_classroom_event(uuid),private.classroom_changed() from public,anon,authenticated;
create trigger lessons_changed after insert or update or delete on public.lessons for each row execute function private.classroom_changed();
create trigger work_changed after insert or update or delete on public.classwork for each row execute function private.classroom_changed();
create trigger submissions_changed after insert or update or delete on public.submissions for each row execute function private.classroom_changed();
create trigger roster_changed after insert or update or delete on public.roster for each row execute function private.classroom_changed();
create trigger progress_changed after insert or update or delete on public.student_progress for each row execute function private.classroom_changed();
create trigger reads_changed after insert or update or delete on public.lesson_reads for each row execute function private.classroom_changed();
create trigger posts_changed after insert or update or delete on public.announcements for each row execute function private.classroom_changed();
create trigger profiles_changed after update on public.profiles for each row execute function private.classroom_changed();

do $$ declare item text;begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime') then
    foreach item in array array['classroom_events','classes','roster','profiles','enrollments','lessons'] loop
      if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename=item) then
        execute format('alter publication supabase_realtime add table public.%I',item);
      end if;
    end loop;
  end if;
end $$;
commit;
