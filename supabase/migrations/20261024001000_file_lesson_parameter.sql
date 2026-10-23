begin;
create or replace function public.server_file_lesson(actor uuid,class_id uuid,title text,content_type text,lesson_id uuid default null,publish boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare lesson public.lessons;
begin
  if not exists(select 1 from public.classes c join public.profiles p on p.user_id=c.teacher_id
    where c.id=class_id and c.teacher_id=actor and c.status='active' and p.role='teacher' and p.active) then
    raise exception 'Active class ownership required.' using errcode='42501'; end if;
  if lesson_id is null then
    insert into public.lessons(class_id,title,content_type,status) values(class_id,btrim(title),content_type,'draft') returning * into lesson;
    update public.lessons l set storage_path=server_file_lesson.class_id::text||'/'||lesson.id::text||'/source' where l.id=lesson.id returning * into lesson;
  else
    select * into lesson from public.lessons l where l.id=lesson_id and l.class_id=server_file_lesson.class_id for update;
    if not found then raise exception 'Lesson not found.' using errcode='42501'; end if;
    if publish then
      -- The Edge handler has validated and stored the bytes; clients cannot invoke this server-only RPC.
      update public.lessons l set status='published',published_at=now(),file_verified_at=now() where l.id=lesson.id returning * into lesson;
    end if;
  end if;
  return jsonb_build_object('lessonId',lesson.id,'storagePath',lesson.storage_path,'classId',lesson.class_id);
end;
$$;
commit;
