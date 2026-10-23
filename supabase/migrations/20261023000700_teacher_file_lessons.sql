begin;
alter table public.lessons add column file_verified_at timestamptz;
create function public.get_classwork_questions(work_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare work public.classwork; questions jsonb;
begin
  select * into work from public.classwork w where w.id=work_id;
  if not found or not private.owns_class(work.class_id) then raise exception 'Work access denied.' using errcode='42501'; end if;
  select q.questions into questions from private.classwork_questions q where q.work_id=work.id;
  return jsonb_build_object('questions',coalesce(questions,'[]'));
end;
$$;
create function public.set_lesson_status(lesson_id uuid,status text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare lesson public.lessons;
begin
  select * into lesson from public.lessons l where l.id=lesson_id for update;
  if not found or not private.owns_class(lesson.class_id) then raise exception 'Lesson access denied.' using errcode='42501'; end if;
  if lesson.storage_path is not null and lesson.file_verified_at is null and status='published' then
    raise exception 'Reupload the file to publish this draft.' using errcode='22023'; end if;
  update public.lessons l set status=set_lesson_status.status where l.id=lesson.id;
  return '{}'::jsonb;
end;
$$;

create function public.server_file_lesson(actor uuid,class_id uuid,title text,content_type text,lesson_id uuid default null,publish boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare lesson public.lessons;
begin
  if not exists(select 1 from public.classes c join public.profiles p on p.user_id=c.teacher_id
    where c.id=class_id and c.teacher_id=actor and c.status='active' and p.role='teacher' and p.active) then
    raise exception 'Active class ownership required.' using errcode='42501'; end if;
  if lesson_id is null then
    insert into public.lessons(class_id,title,content_type,status) values(class_id,btrim(title),content_type,'draft') returning * into lesson;
    update public.lessons l set storage_path=class_id::text||'/'||lesson.id::text||'/source' where l.id=lesson.id returning * into lesson;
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
revoke all on function public.get_classwork_questions(uuid),public.set_lesson_status(uuid,text),
  public.server_file_lesson(uuid,uuid,text,text,uuid,boolean) from public,anon,authenticated;
grant execute on function public.get_classwork_questions(uuid),public.set_lesson_status(uuid,text) to authenticated;
grant execute on function public.server_file_lesson(uuid,uuid,text,text,uuid,boolean) to service_role;

-- Embedded SQL tests do not include the managed Storage schema. Hosted Storage
-- remains private, with no direct client policies; the authenticated Edge API owns I/O.
do $$ begin
  if to_regclass('storage.buckets') is not null then
    execute $sql$insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
      values('lesson-sources','lesson-sources',false,10485760,array['application/pdf','text/plain'])
      on conflict(id) do nothing$sql$;
  end if;
end $$;
commit;
