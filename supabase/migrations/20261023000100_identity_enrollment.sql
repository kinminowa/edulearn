-- First migration slice only. Remaining classroom/progress APIs are not yet ported.
begin;

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create table public.profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('admin', 'teacher', 'student')),
  admin boolean not null default false,
  active boolean not null default false,
  display_name text not null check (length(display_name) between 1 and 100),
  created_at timestamptz not null default now(),
  check (role <> 'student' or not admin)
);

create table public.classes (
  id uuid primary key default gen_random_uuid(),
  teacher_id uuid not null references public.profiles(user_id),
  grade_level smallint not null check (grade_level in (4, 5, 6)),
  section text not null check (length(section) between 1 and 60),
  subject text not null check (length(subject) between 1 and 80),
  class_code text not null unique,
  status text not null default 'active' check (status in ('active', 'archived')),
  created_by uuid not null references public.profiles(user_id),
  created_at timestamptz not null default now()
);
create index classes_teacher on public.classes(teacher_id);

create table public.roster (
  id uuid primary key default gen_random_uuid(),
  class_id uuid not null references public.classes(id),
  student_number text not null unique check (student_number ~ '^[A-Z0-9-]{1,20}$'),
  name text not null check (length(name) between 1 and 100),
  auth_user_id uuid unique references auth.users(id) on delete set null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (id, class_id)
);
create index roster_class on public.roster(class_id);

create table public.enrollments (
  user_id uuid primary key references auth.users(id) on delete cascade,
  student_id uuid not null,
  class_id uuid not null,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  foreign key (student_id, class_id) references public.roster(id, class_id) on update cascade
);
create index enrollments_student on public.enrollments(student_id);

create table public.student_progress (
  student_id uuid primary key references public.roster(id),
  state jsonb not null default '{}'::jsonb check (jsonb_typeof(state) = 'object'),
  revision bigint not null default 0 check (revision >= 0),
  updated_at timestamptz not null default now()
);

create table private.student_invites (
  code_hash text primary key,
  reservation_hash text not null unique,
  student_id uuid not null references public.roster(id),
  class_id uuid not null references public.classes(id),
  teacher_id uuid not null references public.profiles(user_id),
  issued_by uuid not null references public.profiles(user_id),
  expires_at timestamptz not null default now() + interval '7 days',
  consumed_by uuid references auth.users(id),
  consumed_at timestamptz,
  invalidated boolean not null default false
);
create index invites_student on private.student_invites(student_id);

create table private.rate_limits (
  key text primary key,
  started_at timestamptz not null default now(),
  count integer not null default 1
);

-- Definer helpers avoid recursive RLS while consulting live approval records.
create function private.is_admin() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles p
    where p.user_id = auth.uid() and p.active and (p.role = 'admin' or p.admin)
      and auth.jwt()->'app_metadata'->>'role' = 'admin');
$$;

create function private.is_teacher() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.profiles p
    where p.user_id = auth.uid() and p.active and p.role = 'teacher'
      and auth.jwt()->'app_metadata'->>'role' in ('teacher', 'admin'));
$$;

create function private.owns_class(target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.is_teacher() and exists
    (select 1 from public.classes c where c.id = target and c.teacher_id = auth.uid());
$$;

create function private.class_available(target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.classes c join public.profiles p
    on p.user_id = c.teacher_id where c.id = target and c.status = 'active'
    and p.active and p.role = 'teacher');
$$;

create function private.student_in_class(target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select private.class_available(target) and exists
    (select 1 from public.enrollments e join public.roster r on r.id = e.student_id
      join public.profiles p on p.user_id = e.user_id
      where e.user_id = auth.uid() and e.active and e.class_id = target
      and r.class_id = target and r.active and r.auth_user_id = auth.uid()
      and p.role = 'student' and p.active);
$$;

create function private.owns_student(target uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.roster r where r.id = target
    and r.auth_user_id = auth.uid() and r.active
    and private.student_in_class(r.class_id));
$$;

alter table public.profiles enable row level security;
alter table public.classes enable row level security;
alter table public.roster enable row level security;
alter table public.enrollments enable row level security;
alter table public.student_progress enable row level security;
alter table private.student_invites enable row level security;
alter table private.rate_limits enable row level security;

revoke all on public.profiles, public.classes, public.roster,
  public.enrollments, public.student_progress from public, anon, authenticated;
revoke all on private.student_invites, private.rate_limits from public, anon, authenticated;
grant select on public.profiles, public.classes, public.roster,
  public.enrollments, public.student_progress to authenticated;

create policy profiles_read on public.profiles for select to authenticated
  using (user_id = auth.uid() or private.is_admin());
create policy classes_read on public.classes for select to authenticated
  using (private.is_admin() or private.owns_class(id) or private.student_in_class(id));
create policy roster_read on public.roster for select to authenticated
  using (private.is_admin() or private.owns_class(class_id) or private.owns_student(id));
create policy enrollments_read on public.enrollments for select to authenticated
  using (user_id = auth.uid() or private.is_admin() or private.owns_class(class_id));
create policy progress_read on public.student_progress for select to authenticated
  using (private.is_admin() or private.owns_student(student_id) or exists
    (select 1 from public.roster r where r.id = student_id and private.owns_class(r.class_id)));

create function private.hash_text(value text) returns text
language sql immutable set search_path = '' as $$
  select encode(sha256(convert_to(value, 'UTF8')), 'hex');
$$;

create function private.take_rate_limit(target text, maximum integer) returns boolean
language plpgsql security definer set search_path = '' as $$
declare used integer;
begin
  insert into private.rate_limits(key) values (target)
  on conflict (key) do update set
    count = case when private.rate_limits.started_at < now() - interval '1 minute'
      then 1 else private.rate_limits.count + 1 end,
    started_at = case when private.rate_limits.started_at < now() - interval '1 minute'
      then now() else private.rate_limits.started_at end
  returning count into used;
  return used <= maximum;
end;
$$;

create function private.new_invite(student uuid, actor uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare
  r public.roster; c public.classes; code text; entropy bytea; i integer; tries integer;
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
begin
  select * into strict r from public.roster where id = student for update;
  select * into strict c from public.classes where id = r.class_id for update;
  update private.student_invites set invalidated = true where student_id = student;
  for tries in 1..5 loop
    code := '';
    entropy := extensions.gen_random_bytes(6);
    for i in 0..5 loop
      code := code || substr(alphabet, (get_byte(entropy, i) % 32) + 1, 1);
    end loop;
    begin
      insert into private.student_invites(code_hash, reservation_hash, student_id,
        class_id, teacher_id, issued_by)
      values (private.hash_text('passcode:v1:' || r.student_number || ':' || code),
        private.hash_text(code), r.id, c.id, c.teacher_id, actor);
      return code;
    exception when unique_violation then
      -- A collision never reuses an existing invitation or plaintext passcode.
      null;
    end;
  end loop;
  raise exception 'Could not reserve a unique code; try again.' using errcode = '40001';
end;
$$;

create function public.create_class(teacher_id uuid, grade_level integer,
  section text, subject text default 'Araling Panlipunan') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare c public.classes; base text; candidate text; suffix integer;
begin
  if not private.is_admin() then raise exception 'Active administrator required.' using errcode = '42501'; end if;
  -- Lock approval during the mutation; disabled staff cannot receive a new class.
  perform 1 from public.profiles p where p.user_id = create_class.teacher_id
    and p.role = 'teacher' and p.active for share;
  if not found then raise exception 'Teacher is not active.' using errcode = '22023'; end if;
  -- Match codes.ts: NFD, remove combining marks/nonletters, then shorten.
  base := regexp_replace(upper(regexp_replace(normalize(section, NFD),
    U&'[\0300-\036f]', '', 'g')), '[^A-Z]', '', 'g');
  if base = '' then base := 'CLASS';
  elsif length(base) > 5 then base := left(base, 4); end if;
  for suffix in 65..90 loop
    candidate := base || '-' || grade_level || chr(suffix);
    insert into public.classes(teacher_id, grade_level, section, subject, class_code, created_by)
    values (teacher_id, grade_level, btrim(section), btrim(subject), candidate, auth.uid())
    on conflict on constraint classes_class_code_key do nothing returning * into c;
    if found then
      return jsonb_build_object('classId', c.id, 'classCode', c.class_code);
    end if;
  end loop;
  raise exception 'No official codes available for this section and grade.' using errcode = '23505';
end;
$$;

create function public.provision_student(class_id uuid, name text, student_number text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r public.roster; c public.classes; number text := upper(btrim(student_number)); code text;
begin
  if not private.is_admin() then raise exception 'Active administrator required.' using errcode = '42501'; end if;
  if not private.take_rate_limit('provision:' || auth.uid(), 30) then
    return jsonb_build_object('error', 'rate_limited');
  end if;
  if number !~ '^[A-Z0-9-]{1,20}$' or name is null or length(btrim(name)) not between 1 and 100 then
    return jsonb_build_object('error', 'invalid_student');
  end if;
  select * into c from public.classes where id = class_id for update;
  if not found or not private.class_available(c.id) then
    return jsonb_build_object('error', 'class_unavailable');
  end if;
  insert into public.roster(class_id, name, student_number) values (c.id, btrim(name), number)
    on conflict on constraint roster_student_number_key do nothing returning * into r;
  if not found then return jsonb_build_object('error', 'student_number_exists'); end if;
  code := private.new_invite(r.id, auth.uid());
  return jsonb_build_object('classId', c.id, 'studentId', r.id, 'studentNumber', number,
    'teacherId', c.teacher_id, 'code', code, 'expiresInDays', 7);
end;
$$;

create function public.issue_student_code(student_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare r public.roster; c public.classes; code text;
begin
  select * into r from public.roster where id = student_id for update;
  if not found or not (private.is_admin() or private.owns_class(r.class_id)) then
    raise exception 'Roster access denied.' using errcode = '42501';
  end if;
  select * into c from public.classes where id = r.class_id for update;
  if not r.active or not private.class_available(c.id) then
    return jsonb_build_object('error', 'class_unavailable');
  end if;
  if not private.take_rate_limit('issue:' || auth.uid(), 30) then
    return jsonb_build_object('error', 'rate_limited');
  end if;
  code := private.new_invite(r.id, auth.uid());
  return jsonb_build_object('studentId', r.id, 'studentNumber', r.student_number,
    'code', code, 'expiresInDays', 7);
end;
$$;

create function public.join_student(student_number text, code text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  number text := upper(btrim(student_number)); compact text := upper(regexp_replace(code, '[\s-]', '', 'g'));
  invite private.student_invites; r public.roster; c public.classes; p public.profiles;
  e public.enrollments; actor uuid := auth.uid(); caller_limited boolean; number_limited boolean;
begin
  if actor is null then raise exception 'Sign in first.' using errcode = '42501'; end if;
  -- Returning errors keeps failed-attempt throttling in the committed transaction.
  caller_limited := not private.take_rate_limit('join:' || actor, 5);
  number_limited := not private.take_rate_limit('join-number:' || private.hash_text(coalesce(number, '')), 10);
  if caller_limited or number_limited then return jsonb_build_object('error', 'rate_limited'); end if;
  if number is null or number !~ '^[A-Z0-9-]{1,20}$' or compact is null
    or compact !~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$' then
    return jsonb_build_object('error', 'invalid_code');
  end if;
  -- Serialize all joins/recoveries of this official student, across different codes.
  select * into r from public.roster where roster.student_number = number for update;
  if not found or not r.active then return jsonb_build_object('error', 'invalid_code'); end if;
  select * into c from public.classes where id = r.class_id for update;
  select * into invite from private.student_invites
    where code_hash = private.hash_text('passcode:v1:' || number || ':' || compact) for update;
  if not found or invite.invalidated or invite.expires_at <= now()
    or invite.student_id <> r.id or invite.class_id <> c.id or invite.teacher_id <> c.teacher_id
    or (invite.consumed_by is not null and invite.consumed_by <> actor)
    or not private.class_available(c.id) then return jsonb_build_object('error', 'invalid_code'); end if;
  select * into p from public.profiles where user_id = actor for update;
  if found and (p.role <> 'student' or not p.active) then
    return jsonb_build_object('error', 'account_unavailable');
  end if;
  select * into e from public.enrollments where user_id = actor for update;
  if found and e.student_id <> r.id then return jsonb_build_object('error', 'different_student'); end if;
  if r.auth_user_id is not null and r.auth_user_id <> actor then
    update public.enrollments set active = false where user_id = r.auth_user_id;
  end if;
  insert into public.profiles(user_id, role, active, display_name)
    values (actor, 'student', true, r.name)
    on conflict (user_id) do update set display_name = excluded.display_name;
  update auth.users set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
    || '{"role":"student"}'::jsonb where id = actor;
  update public.roster set auth_user_id = actor where id = r.id;
  insert into public.enrollments(user_id, student_id, class_id) values (actor, r.id, c.id)
    on conflict (user_id) do update set active = true;
  update private.student_invites set consumed_by = actor, consumed_at = coalesce(consumed_at, now())
    where code_hash = invite.code_hash;
  -- Progress initialization belongs to the versioned curriculum engine, not to a client-supplied state.
  return jsonb_build_object('classId', c.id, 'studentId', r.id, 'studentNumber', number,
    'teacherId', c.teacher_id, 'className', 'Grade ' || c.grade_level || ' - ' || c.section, 'active', true);
end;
$$;

-- Postgres defaults functions to PUBLIC EXECUTE. Close every helper and RPC explicitly.
revoke all on function private.is_admin(), private.is_teacher(), private.owns_class(uuid),
  private.class_available(uuid), private.student_in_class(uuid), private.owns_student(uuid),
  private.hash_text(text), private.take_rate_limit(text, integer), private.new_invite(uuid, uuid)
  from public, anon, authenticated;
grant execute on function private.is_admin(), private.is_teacher(), private.owns_class(uuid),
  private.student_in_class(uuid), private.owns_student(uuid) to authenticated;

revoke all on function public.create_class(uuid, integer, text, text),
  public.provision_student(uuid, text, text), public.issue_student_code(uuid),
  public.join_student(text, text) from public, anon, authenticated;
grant execute on function public.create_class(uuid, integer, text, text),
  public.provision_student(uuid, text, text), public.issue_student_code(uuid),
  public.join_student(text, text) to authenticated;

commit;
