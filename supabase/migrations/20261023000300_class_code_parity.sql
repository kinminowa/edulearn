-- Forward migration: migration 001 was deployed before class-code parity was added.
begin;
create or replace function public.create_class(teacher_id uuid, grade_level integer,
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
commit;
