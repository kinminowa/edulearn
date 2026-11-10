begin;
-- Build 34 #2 (optional staff photo and bio) and #3 (optional class cover).
-- Images are written only by the media-api Edge function, which checks the
-- caller, the file type by its bytes and the size before storing. Clients
-- read them through Storage policies: staff photos by staff; a class cover by
-- that class's students, its teacher and admins.

alter table public.profiles
  add column bio text not null default '' check (length(bio) <= 300),
  add column photo_path text check (photo_path is null or photo_path ~ '^[0-9a-f-]{36}/photo-[0-9]+\.(jpg|png|webp)$'),
  add column photo_updated_at timestamptz;
alter table public.classes
  add column cover_path text check (cover_path is null or cover_path ~ '^[0-9a-f-]{36}/cover-[0-9]+\.(jpg|png|webp)$'),
  add column cover_updated_at timestamptz;

/** Staff edit their own bio only. Students have no bio. */
create function public.save_my_bio(bio text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare value text := btrim(coalesce(bio,''));
begin
  if not (private.is_teacher() or private.is_admin()) then
    raise exception 'Only active teachers and administrators have a staff profile.' using errcode='42501';
  end if;
  if length(value) > 300 then raise exception 'Keep your bio to 300 characters.' using errcode='22023'; end if;
  update public.profiles p set bio=value where p.user_id=auth.uid();
  return jsonb_build_object('bio',value);
end;
$$;

/** Service role: the caller's own photo. Returns the previous path to delete. */
create function public.server_set_staff_photo(actor uuid, path text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare previous text;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Server only.' using errcode='42501'; end if;
  if path is not null and split_part(path,'/',1) <> actor::text then raise exception 'Wrong owner.' using errcode='22023'; end if;
  select p.photo_path into previous from public.profiles p
    where p.user_id=actor and p.active and (p.role in ('teacher','admin') or p.admin) for update;
  if not found then raise exception 'Only active staff can change a profile photo.' using errcode='42501'; end if;
  update public.profiles p set photo_path=path, photo_updated_at=case when path is null then null else now() end
    where p.user_id=actor;
  return jsonb_build_object('previous',previous,'photoPath',path);
end;
$$;

/** Whether actor may change this class's cover: its active teacher, or an active admin. */
create function private.can_manage_cover(actor uuid, target uuid) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.classes c join public.profiles p on p.user_id=c.teacher_id
      where c.id=target and c.status='active' and c.teacher_id=actor and p.active and p.role='teacher')
    or exists(select 1 from public.profiles p join auth.users u on u.id=p.user_id
      where p.user_id=actor and p.active and (p.role='admin' or p.admin)
        and u.raw_app_meta_data->>'role'='admin'
        and exists(select 1 from public.classes c where c.id=target));
$$;

create function public.server_set_class_cover(actor uuid, target_class uuid, path text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare previous text;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Server only.' using errcode='42501'; end if;
  if not private.can_manage_cover(actor, target_class) then
    raise exception 'Only this class''s teacher or an administrator can change its cover.' using errcode='42501';
  end if;
  if path is not null and split_part(path,'/',1) <> target_class::text then raise exception 'Wrong class.' using errcode='22023'; end if;
  select c.cover_path into previous from public.classes c where c.id=target_class for update;
  update public.classes c set cover_path=path, cover_updated_at=case when path is null then null else now() end
    where c.id=target_class;
  return jsonb_build_object('previous',previous,'coverPath',path);
end;
$$;

create function private.can_view_cover(object_name text) returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from public.classes c where c.id::text=split_part(object_name,'/',1)
    and (private.is_admin() or private.owns_class(c.id) or private.student_in_class(c.id)));
$$;

revoke all on function public.save_my_bio(text), public.server_set_staff_photo(uuid,text),
  public.server_set_class_cover(uuid,uuid,text), private.can_manage_cover(uuid,uuid), private.can_view_cover(text)
  from public,anon,authenticated;
grant execute on function public.save_my_bio(text) to authenticated;
grant execute on function private.can_view_cover(text) to authenticated;
grant execute on function public.server_set_staff_photo(uuid,text), public.server_set_class_cover(uuid,uuid,text) to service_role;

-- The classroom DTO gains the class id and cover path (shown with a default
-- cover when null). Otherwise unchanged from 20261110000200.
create or replace function public.get_student_classroom() returns jsonb
language plpgsql security definer set search_path='' as $$
declare context jsonb; student uuid; cls public.classes; roster public.roster; teacher public.profiles;
begin
  context:=private.classroom_member();student:=(context->>'studentId')::uuid;
  select * into cls from public.classes c where c.id=(context->>'classId')::uuid;
  select * into roster from public.roster r where r.id=student;
  select * into teacher from public.profiles p where p.user_id=cls.teacher_id;
  return jsonb_build_object('serverNow',extract(epoch from clock_timestamp())*1000,
    'classId',cls.id,'coverPath',cls.cover_path,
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

-- Buckets and read policies (hosted Storage only; the embedded test database has no Storage schema).
do $$ begin
  if to_regclass('storage.buckets') is not null then
    insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values
      ('staff-media','staff-media',false,2097152,array['image/jpeg','image/png','image/webp']),
      ('class-media','class-media',false,2097152,array['image/jpeg','image/png','image/webp'])
      on conflict(id) do nothing;
    create policy staff_media_read on storage.objects for select to authenticated
      using (bucket_id='staff-media' and (private.is_teacher() or private.is_admin()));
    create policy class_media_read on storage.objects for select to authenticated
      using (bucket_id='class-media' and private.can_view_cover(name));
  end if;
end $$;
commit;
