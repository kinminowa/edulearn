# Supabase connection milestone (in progress)

This branch is not a complete migration or a production release. Firebase builds
remain the default. Supabase builds explicitly use `--dart-define=BACKEND=supabase`
and `--dart-define-from-file=../../supabase/client.local.json` from an app directory.
The ignored client file contains only a project URL and publishable key.

Implemented and deployed: profiles, classes, rosters, hashed single-use enrollment
codes, recovery, school settings/requests, transactional class reassignment,
private pinned curricula, revision-checked server game actions and action receipts.
The student-api Edge Function validates bearer tokens with Supabase Auth in its
handler. Deploy it with `--no-verify-jwt`; do not remove the handler's Auth check.

The admin app has Supabase authentication and adapters for school/roster operations.
The student app has Supabase authentication, enrollment and game progress adapters.
Both Supabase web builds compile. Teacher repositories, staff account administration,
classroom assessments/manuscripts, reports, Storage, schedules and Realtime still
require migration. Unimplemented adapters return explicit errors instead of falling
back to Firebase or fabricating successful results. No web hosting cutover has occurred.

## Verification

From this directory:

```
npm ci
npm test
node scripts/test-connected.mjs
```

`npm test` regenerates the server engine from the existing pure Firebase backend
modules and tests parity with them; generated engine code is ignored by Git and is
not a client asset. Keep the source modules until that engine is moved into a shared
server package. The embedded Postgres suite substitutes only the Auth schema/roles;
the connected test uses real hosted anonymous Auth sessions and removes only its
own synthetic records in a finally block. It requires an authenticated Supabase CLI
and the linked project. Do not run it against a project with real student data.

Hosted checks passed: class creation, student enrollment, Grade 6 curriculum,
server-validated character action, duplicate replay, denied direct progress writes,
cross-student isolation and teacher disablement. Administrator email/password login
has not been tested; the first administrator's email is still needed.

All requirements in `../docs/supabase-migration-acceptance.md` remain release gates.
