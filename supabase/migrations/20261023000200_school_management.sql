begin;
alter table public.profiles add column email text, add column photo_url text;
alter table public.classes add column student_count integer not null default 0;
alter table public.enrollments alter constraint enrollments_student_id_class_id_fkey deferrable initially deferred;

create table public.school_settings (
  id text primary key check (id = 'school'),
  school_name text not null check (length(btrim(school_name)) between 1 and 120),
  school_year text not null default '' check (length(school_year) <= 40),
  contact_email text not null default '' check (length(contact_email) <= 254)
);
insert into public.school_settings(id,school_name) values ('school','EduLearn School');
create table public.class_requests (
  id uuid primary key default gen_random_uuid(),
  teacher_id uuid not null references public.profiles(user_id),
  grade_level integer not null check (grade_level in (4,5,6)),
  section text not null check (length(btrim(section)) between 1 and 60),
  subject text not null check (length(btrim(subject)) between 1 and 80),
  note text not null default '' check (length(note)<=1000),
  status text not null default 'pending' check (status in ('pending','approved','declined')),
  class_id uuid references public.classes(id),
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  decision_note text not null default '' check (length(decision_note)<=500)
);
create index requests_teacher on public.class_requests(teacher_id);
alter table public.school_settings enable row level security;
alter table public.class_requests enable row level security;
revoke all on public.school_settings,public.class_requests from public,anon,authenticated;
grant select on public.school_settings,public.class_requests to authenticated;
create policy school_read on public.school_settings for select to authenticated using (true);
create policy requests_read on public.class_requests for select to authenticated
  using (private.is_admin() or (private.is_teacher() and teacher_id=auth.uid()));

create function private.roster_count() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- Recompute from authoritative rows, rather than duplicating event increments.
  if tg_op <> 'INSERT' then
    update public.classes c set student_count=(select count(*) from public.roster r where r.class_id=c.id and r.active) where c.id=old.class_id;
  end if;
  if tg_op <> 'DELETE' then
    update public.classes c set student_count=(select count(*) from public.roster r where r.class_id=c.id and r.active) where c.id=new.class_id;
  end if;
  return null;
end;
$$;
revoke all on function private.roster_count() from public,anon,authenticated;
create trigger roster_count after insert or update or delete on public.roster for each row execute function private.roster_count();

create function public.save_school_settings(school_name text, school_year text, contact_email text) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Active administrator required.' using errcode='42501'; end if;
  update public.school_settings s set school_name=btrim(save_school_settings.school_name),
    school_year=btrim(save_school_settings.school_year),contact_email=btrim(save_school_settings.contact_email) where s.id='school';
  return '{}'::jsonb;
end;
$$;

create function public.request_class(grade_level integer,section text,subject text,note text default '') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare request_id uuid;
begin
  if not private.is_teacher() then raise exception 'Active teacher required.' using errcode='42501'; end if;
  if not private.take_rate_limit('class-request:'||auth.uid(),5) then return jsonb_build_object('error','rate_limited'); end if;
  insert into public.class_requests(teacher_id,grade_level,section,subject,note)
    values(auth.uid(),grade_level,btrim(section),btrim(subject),btrim(note)) returning id into request_id;
  return jsonb_build_object('requestId',request_id);
end;
$$;

create function public.approve_class_request(request_id uuid,grade_level integer default null,
  section text default null,subject text default null,teacher_id uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r public.class_requests; result jsonb;
begin
  if not private.is_admin() then raise exception 'Active administrator required.' using errcode='42501'; end if;
  select * into r from public.class_requests where id=request_id for update;
  if not found or r.status <> 'pending' then raise exception 'Request is unavailable or already handled.' using errcode='22023'; end if;
  result := public.create_class(coalesce(teacher_id,r.teacher_id),coalesce(grade_level,r.grade_level),coalesce(section,r.section),coalesce(subject,r.subject));
  update public.class_requests set status='approved',class_id=(result->>'classId')::uuid,decided_at=now() where id=request_id;
  return result;
end;
$$;

create function public.decline_class_request(request_id uuid,note text default '') returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Active administrator required.' using errcode='42501'; end if;
  update public.class_requests set status='declined',decision_note=btrim(note),decided_at=now() where id=request_id and status='pending';
  if not found then raise exception 'Request is unavailable or already handled.' using errcode='22023'; end if;
  return '{}'::jsonb;
end;
$$;

create function public.regenerate_class_code(class_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare code text;
begin
  if not(private.is_admin() or private.owns_class(class_id)) then raise exception 'Class access denied.' using errcode='42501'; end if;
  code := 'EDU-' || upper(replace(gen_random_uuid()::text,'-',''));
  update public.classes set class_code=code where id=class_id;
  if not found then raise exception 'Class not found.' using errcode='22023'; end if;
  return jsonb_build_object('classCode',code);
end;
$$;

create function public.set_class_archived(class_id uuid,archived boolean) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not(private.is_admin() or private.owns_class(class_id)) then raise exception 'Class access denied.' using errcode='42501'; end if;
  update public.classes set status=case when archived then 'archived' else 'active' end where id=class_id;
  if not found then raise exception 'Class not found.' using errcode='22023'; end if;
  return '{}'::jsonb;
end;
$$;

create function public.update_class(class_id uuid,teacher_id uuid,grade_level integer,section text,subject text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare old_class public.classes;
begin
  if not private.is_admin() then raise exception 'Active administrator required.' using errcode='42501'; end if;
  select * into old_class from public.classes where id=class_id for update;
  if not found then raise exception 'Class not found.' using errcode='22023'; end if;
  perform 1 from public.profiles p where p.user_id=teacher_id and p.role='teacher' and p.active for share;
  if not found then raise exception 'Teacher is not active.' using errcode='22023'; end if;
  update public.classes c set teacher_id=update_class.teacher_id,grade_level=update_class.grade_level,
    section=btrim(update_class.section),subject=btrim(update_class.subject) where c.id=class_id;
  if old_class.teacher_id<>teacher_id or old_class.grade_level<>grade_level then
    update public.enrollments e set active=false where e.class_id=update_class.class_id;
    update private.student_invites i set invalidated=true where i.class_id=update_class.class_id;
  end if;
  return '{}'::jsonb;
end;
$$;

create function public.update_student_roster(student_id uuid,class_id uuid,name text,student_number text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r public.roster; target_class public.classes; number text:=upper(btrim(student_number));
begin
  if not private.is_admin() then raise exception 'Active administrator required.' using errcode='42501'; end if;
  select * into r from public.roster where id=student_id for update;
  select * into target_class from public.classes where id=class_id for update;
  if r.id is null or target_class.id is null or not private.class_available(target_class.id) then
    return jsonb_build_object('error','class_unavailable');
  end if;
  if number is null or number !~ '^[A-Z0-9-]{1,20}$' or name is null or length(btrim(name)) not between 1 and 100 then
    return jsonb_build_object('error','invalid_student');
  end if;
  begin
    update public.roster set class_id=target_class.id,name=btrim(update_student_roster.name),student_number=number where id=r.id;
  exception when unique_violation then return jsonb_build_object('error','student_number_exists'); end;
  if r.class_id<>target_class.id or r.student_number<>number then
    update public.enrollments e set active=false,class_id=target_class.id where e.student_id=r.id;
    update private.student_invites i set invalidated=true where i.student_id=r.id;
  end if;
  return '{}'::jsonb;
end;
$$;

create function public.deactivate_student(student_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Active administrator required.' using errcode='42501'; end if;
  update public.roster set active=false where id=student_id;
  if not found then raise exception 'Student not found.' using errcode='22023'; end if;
  update public.enrollments e set active=false where e.student_id=deactivate_student.student_id;
  update private.student_invites i set invalidated=true where i.student_id=deactivate_student.student_id;
  return '{}'::jsonb;
end;
$$;

revoke all on function public.save_school_settings(text,text,text),public.request_class(integer,text,text,text),
  public.approve_class_request(uuid,integer,text,text,uuid),public.decline_class_request(uuid,text),
  public.regenerate_class_code(uuid),public.set_class_archived(uuid,boolean),
  public.update_class(uuid,uuid,integer,text,text),public.update_student_roster(uuid,uuid,text,text),public.deactivate_student(uuid)
  from public,anon,authenticated;
grant execute on function public.save_school_settings(text,text,text),public.request_class(integer,text,text,text),
  public.approve_class_request(uuid,integer,text,text,uuid),public.decline_class_request(uuid,text),
  public.regenerate_class_code(uuid),public.set_class_archived(uuid,boolean),
  public.update_class(uuid,uuid,integer,text,text),public.update_student_roster(uuid,uuid,text,text),public.deactivate_student(uuid)
  to authenticated;
commit;
