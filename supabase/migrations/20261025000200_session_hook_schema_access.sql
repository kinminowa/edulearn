begin;
-- PostgREST resolves the pre-request hook as the request role before entering
-- its SECURITY DEFINER body. USAGE permits that lookup, without exposing any
-- private table or granting execution of other private helpers.
grant usage on schema private to anon,service_role;
notify pgrst,'reload config';
commit;
