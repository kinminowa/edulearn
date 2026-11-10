begin;
-- Alerts read "Due Thu, 5 Nov, 9:00 AM", not "05 Nov".
create or replace function private.school_due_text(due timestamptz) returns text
language sql immutable set search_path='' as $$
  select case when due is null then 'No due date'
    else 'Due '||to_char(due at time zone 'Asia/Manila','Dy, FMDD Mon, FMHH12:MI AM')||' (Philippine time)' end;
$$;
revoke all on function private.school_due_text(timestamptz) from public,anon,authenticated;
commit;
