begin;
-- JWT signatures remain valid after logout. Consult the live Auth session for
-- Data API RPCs and RLS reads, including Realtime authorization.
create function private.has_active_session() returns boolean
language sql stable security definer set search_path='' as $$
  select exists(select 1 from auth.sessions s
    where s.id::text=auth.jwt()->>'session_id' and s.user_id=auth.uid()
      and (s.not_after is null or s.not_after>now()));
$$;
revoke all on function private.has_active_session() from public,anon,authenticated;
grant execute on function private.has_active_session() to authenticated;

create function private.enforce_active_session() returns void
language plpgsql security definer set search_path='' as $$
begin
  if auth.jwt()->>'role'='authenticated' and not private.has_active_session() then
    raise exception 'Session has ended. Sign in again.' using errcode='42501';
  end if;
end;
$$;
revoke all on function private.enforce_active_session() from public,anon,authenticated;
grant execute on function private.enforce_active_session() to anon,authenticated,service_role;

do $$ declare item record; existing_hook text; begin
  select split_part(setting,'=',2) into existing_hook from pg_roles r,
    lateral unnest(r.rolconfig) setting
    where r.rolname='authenticator' and setting like 'pgrst.db_pre_request=%';
  if coalesce(existing_hook,'') not in ('','private.enforce_active_session') then
    raise exception 'Existing Data API pre-request hook must be composed with the session check before migrating.';
  end if;
  for item in select tablename from pg_tables where schemaname='public' loop
    execute format('create policy active_session_required on public.%I as restrictive for all to authenticated using ((select private.has_active_session())) with check ((select private.has_active_session()))',item.tablename);
  end loop;
end $$;
alter role authenticator set pgrst.db_pre_request='private.enforce_active_session';
notify pgrst,'reload config';
commit;
