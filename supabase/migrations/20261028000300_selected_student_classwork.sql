-- Resolve the save_classwork class_id parameter in selected-student validation.
create or replace function public.save_classwork(class_id uuid,title text,type text,status text,config jsonb,
  questions jsonb default '[]',work_id uuid default null,due_at timestamptz default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare work public.classwork; question jsonb; points_sum integer:=0; student text;
begin
  if not private.owns_class(class_id) or not private.class_available(class_id) then raise exception 'Active class ownership required.' using errcode='42501'; end if;
  perform 1 from public.classes c where c.id=class_id for share;
  if jsonb_typeof(config)<>'object' or config is null or jsonb_typeof(questions)<>'array' then raise exception 'Invalid classwork.' using errcode='22023'; end if;
  if config-'description'-'instructions'-'topic'-'attempts'-'timeLimitMinutes'-'allowLate'-'autoGrade'-'showScoreImmediately'-'shuffleQuestions'-'shuffleChoices'-'assignedStudentIds' <> '{}'::jsonb then
    raise exception 'Unsupported work settings.' using errcode='22023'; end if;
  if length(coalesce(config->>'description',''))>8000 or length(coalesce(config->>'instructions',''))>10000
    or coalesce((config->>'attempts')::integer,1) not between 1 and 20
    or (config->>'timeLimitMinutes' is not null and (config->>'timeLimitMinutes')::integer not between 1 and 240)
    or jsonb_typeof(coalesce(config->'assignedStudentIds','[]'))<>'array' then
    raise exception 'Invalid work settings.' using errcode='22023'; end if;
  for student in select jsonb_array_elements_text(coalesce(config->'assignedStudentIds','[]')) loop
    if not exists(select 1 from public.roster r where r.id::text=student and r.class_id=save_classwork.class_id and r.active) then
      raise exception 'Choose students in this class.' using errcode='22023'; end if;
  end loop;
  if type in('quiz','boss') then
    if jsonb_array_length(questions) not between 1 and 100 then raise exception 'Add one to 100 questions.' using errcode='22023'; end if;
    for question in select jsonb_array_elements(questions) loop
      if length(btrim(coalesce(question->>'text',''))) not between 1 and 2000
        or (question->>'points') is null or (question->>'points')::integer not between 1 and 1000
        or coalesce(question->>'type','') not in('multipleChoice','trueFalse','shortAnswer') then
        raise exception 'Review the question text, type and points.' using errcode='22023'; end if;
      if question->>'type'='shortAnswer' then
        if length(btrim(coalesce(question->>'answer',''))) not between 1 and 1000 then raise exception 'A short answer key is required.' using errcode='22023'; end if;
      else
        if jsonb_typeof(question->'choices') is distinct from 'array' then raise exception 'Choices are required.' using errcode='22023'; end if;
        if jsonb_array_length(question->'choices') not between 2 and 8
          or (question->>'correctIndex') is null or (question->>'correctIndex')::integer not between 0 and jsonb_array_length(question->'choices')-1
          or exists(select 1 from jsonb_array_elements(question->'choices') choice where jsonb_typeof(choice)<>'string' or length(btrim(choice#>>'{}')) not between 1 and 1000) then
          raise exception 'Review the choices and answer key.' using errcode='22023'; end if;
      end if;
      points_sum:=points_sum+(question->>'points')::integer;
    end loop;
  elsif type='activity' then
    points_sum:=100;
    if jsonb_array_length(questions)<>0 then raise exception 'Text activities have no answer key.' using errcode='22023'; end if;
  end if;
  if work_id is null then
    insert into public.classwork(class_id,title,type,status,due_at,points,config)
      values(class_id,btrim(title),type,status,due_at,points_sum,config) returning * into work;
  else
    select * into work from public.classwork w where w.id=work_id for update;
    if not found or work.class_id<>class_id then raise exception 'Work not found in this class.' using errcode='42501'; end if;
    if work.type<>type and exists(select 1 from public.submissions s where s.work_id=work.id) then raise exception 'Submitted work cannot change type.' using errcode='22023'; end if;
    update public.classwork w set title=btrim(save_classwork.title),type=save_classwork.type,status=save_classwork.status,
      due_at=save_classwork.due_at,points=points_sum,config=save_classwork.config,updated_at=now() where w.id=work.id returning * into work;
  end if;
  insert into private.classwork_questions(work_id,questions) values(work.id,questions)
    on conflict on constraint classwork_questions_pkey do update set questions=excluded.questions;
  return jsonb_build_object('workId',work.id,'points',work.points);
end;
$$;
