# Supabase connected classroom pilot

Supabase is the active backend for the connected pilot. See
[release scope](../docs/connected-pilot-release.md) and the
[current audit](../docs/audits/2026-10-26-system-audit.md).
Teacher classroom work, private Storage, Realtime and staff administration are
implemented; broader portal parity remains explicitly out of scope for this pilot.

Use Node 22. Run `npm ci && npm test` here for the real engine, Edge-handler
and embedded PostgreSQL suites. For hosted synthetic tests, set
`EDULEARN_TEST_WORKDIR`, `EDULEARN_TEST_CONFIG` and
`EDULEARN_TEST_PROJECT_REF` to a disposable linked staging project before
running `node scripts/test-connected.mjs`. It refuses to run without that
explicit scope. Never target production school data.

Build client apps with `--dart-define-from-file=../../supabase/client.local.json`
from their app directories. Keep server keys out of that client file. Apply
versioned migrations and deploy the three Edge handlers to disposable staging
first; successful local tests do not authorize a production rollout.

## Historical migration milestone (superseded)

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
was subsequently verified for synthetic demo staff accounts (see below).

## Demo accounts

`node scripts/seed-demo.mjs` seeds only a fresh, empty application. It refuses to
run when app accounts/data or Storage objects exist. It removes stale test counters
only while no accounts or roster entries exist, then creates a confirmed synthetic
administrator, a confirmed synthetic teacher and one class/learner for each of
Grades 4, 5 and 6. Passwords are generated randomly; no email is sent.

The script obtains an administrative API key through the authenticated CLI and
keeps it in memory only. The generated demo passwords and fresh seven-day student
codes are written to ignored `../work/edulearn-demo-accounts.json`, never the repo.
Student Auth accounts are created on first join; the seed leaves all three codes
unused. Student sign-in requires the student number and join code, not class code.
Teacher Auth and class-read checks pass, but the teacher portal itself is still on
the Firebase path until its repositories are migrated. Do not broadly reset a
populated database to rerun this seed; review the intended cleanup scope first.

All requirements in `../docs/supabase-migration-acceptance.md` remain release gates.
