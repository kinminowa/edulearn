-- Build 34: declining a class request failed with 42702 because the parameter
-- "note" shares its name with class_requests.note. Qualify the parameter so the
-- decision note is stored and the teacher's original note is left untouched.
create or replace function public.decline_class_request(request_id uuid,note text default '') returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_admin() then raise exception 'Active administrator required.' using errcode='42501'; end if;
  update public.class_requests r
     set status='declined',
         decision_note=btrim(coalesce(decline_class_request.note,'')),
         decided_at=now()
   where r.id=decline_class_request.request_id and r.status='pending';
  if not found then raise exception 'Request is unavailable or already handled.' using errcode='22023'; end if;
  return '{}'::jsonb;
end;
$$;
