# Production release 0.1.0 build18 — 26 October 2026

## Current result

1. **Production APK build: PASS.** Signed ARM64 and ARMv7 production artifacts are ready.
2. **Production backend fixes: DEPLOYED AND VERIFIED.** Both session migrations and all three audited Edge Functions are live.
3. **Actual production APK phone smoke: PASS.** The release-signed ARM64 build is installed on the TECNO. Production enrollment, teacher lesson reading, gameplay completion and cold restart passed.

This release operation was explicitly requested after [QA17 device acceptance](../audits/2026-10-26-android-device-acceptance.md). That QA17 run passed25 device cases, all18 character contexts and all four environments; this is not substituted for a test of the new production APK.

## Production artifacts

Package: `ph.edulearn.edulearn`; versionName0.1.0; logical Flutter build18; minimum Android7/API24, target API36. No QA application suffix or EDULEARN_QA define was used. Flutter ABI splits add offsets to the installed versionCode.

| Artifact | ABI / installed versionCode | Bytes | SHA-256 |
|---|---|---:|---|
| edulearn-android-v18-arm64.apk | arm64-v8a / 2018 | 433996395 | 3a1f14b1df5a46947f440d1588a5660f4ae6dd9bccff823cab07a1ef95ef1ab3 |
| edulearn-android-v18-arm32.apk | armeabi-v7a / 1018 | 429639781 | eb9f573ed4a15597272dc08ecd45f5c9572d3f940d863688203b335872046e3e |

Files and evidence are in `work/production-release-2026-10-26`. Both signatures verify against the preserved release certificate SHA-256 `4c2f4651178cdf782c0a2dbc8715b782be1ae2dcdc61f9f76577ef93de1120a8`.

The actual compiled native libraries contain the expected production reference `lxehcxtccgjlhzovsuzz` and public client key, exclude the known production privileged key and staging reference, and bundle source-identical versions of the14 corrected gameplay models and world runtime. These are narrow, executed checks, not a universal secret-scan claim.

Build: `flutter build apk --release --no-pub --split-per-abi --target-platform android-arm,android-arm64 --build-number=18 --dart-define-from-file=../../supabase/client.local.json`. Exit0,1126.4s. Nonfatal font tree-shaking and third-party Java unchecked-operation warnings were retained. Regenerable Flutter output was cleaned to free disk space; the prior signed QA17 deliverable, signing material, source and evidence were preserved.

## Production backend rollout

Production initially had10 migrations, no active-session hook/policies, student-api6, lesson-api2 and staff-admin2. Read-only preflight and rollback snapshots were saved before rollout.

Applied exactly the contents of the two staging-tested migrations:

- `20261025000100_revoked_sessions.sql`
- `20261025000200_session_hook_schema_access.sql`

They were applied together in one database transaction, with both migration-history entries, so the new hook did not become visible before its schema-lookup grants. No application user rows were changed by these migrations. Snapshot and reviewed rollback SQL are retained under `rollback/`; rollback was not executed. This is a security-schema rollback snapshot, not a new full production database disaster-recovery rehearsal.

Verification:12 migrations recorded, both functions present, `pgrst.db_pre_request=private.enforce_active_session`, and all14 public tables protected by active-session restrictive policies.

Deployed the current tested functions with handler authentication retained (`--no-verify-jwt` disables the gateway JWT check; the handlers themselves validate Auth tokens):

| Function | Before | After | Status |
|---|---:|---:|---|
| student-api | 6 | 7 | ACTIVE |
| lesson-api | 2 | 3 | ACTIVE |
| staff-admin | 2 | 3 | ACTIVE |

Downloaded the deployed source after rollout and compared normalized source hashes: all three handlers and `_shared/engine.mjs` match the tested local source exactly. Before-source snapshots are saved for rollback. No Firebase Functions rollout, paid plan change, or public Hosting/GitHub APK publication was performed.

## Executed verification

- Fresh Node22 Supabase suite:56/56 pass, zero skips/failures.
- All three Edge Functions pass local Deno type checks.
- Live production validation:18/18 pass. Invalid JSON/container requests return400; invalid staff booleans return400; the synthetic teacher's role/status is unchanged. A still-unexpired token from a freshly revoked temporary session receives403 from the Data API and401 from student-api.
- Temporary synthetic staff and a dedicated `PROD-SMOKE-*` class/learner were prepared for actual phone enrollment. A teacher text lesson is published only to that test class. The broad disposable-staging probe was not redirected at production.
- QA17 evidence remains complementary. This production APK separately passed native enrollment, first-run Andres selection, teacher lesson reading (server read count 1), both discovery answers, Day 1 completion, advancement to Level 2 and cold restart. Production revision 10 retained Andres, both claims and completed Day 1. Full saved-state SHA-256 before and after restart: `2a6321be1bf5036315c2ee1c761a4a2fc858ec63e42a4bb043550c08f7a9932a`.

Evidence: production-artifacts.json, package/signature logs, migration-source-hashes.json, database-before/after.json, functions-before/after.json, deployed-source-comparison.json, production-backend-checks.json and build/test logs. Credentials, test codes/sessions, server keys and rollback binaries stay in ignored local files and are not included here.

## Phone installation constraint

The TECNO already contains package `ph.edulearn.edulearn`, build13, signed with Android Debug certificate SHA-256 `9dc870c5aebeb86b83d6a162f1403670dd91b9132b3a24e13442828059961cc9`. Its APK is backed up under `rollback/existing-device-production.apk`. Android reports the app is not debuggable and refuses private-data export, so the APK backup does **not** preserve its private local data.

The user explicitly approved replacing the old installation and clearing its local data. The old package was uninstalled and the verified release-signed ARM64 APK installed successfully. Its installed APK hash matches the retained artifact. The old local data was erased as approved; its binary backup does not restore that data. The separate QA17 installation was preserved.

The mismatch concerns this older development installation. The new APK preserves the existing official release certificate; it does not change the release key merely to accommodate a debug-signed app.

## Completed production phone acceptance

Enrollment used only a dedicated synthetic learner and class. The initial character setup selected Andres; Home and gameplay carried that selection. The teacher text lesson rendered in the native app and its read was saved. Both discovery questions were answered through normal phone controls, Day 1 completed and Level 2 opened. After force-stop/cold launch, login and Level 2 returned; the full server progress hash remained identical.

Cleanup ran in one guarded transaction scoped to the fixture IDs and run marker. Verification returned zero remaining fixture classes, learners or Auth actors, including the temporary staff and revoked-session probe. No real school records were modified by the smoke journey. The synthetic local app session was cleared afterward to leave a fresh login; QA17 remains installed. USB stay-awake was restored to its original value 0.

Evidence: production-smoke-result.json, enrollment-result.json, completed-state.json, restart-state.json, cold-restart.log, cleanup.log, installed-identity.json, phone-finalization.log and production screenshots under the evidence directory.

**All three requested release steps are complete.** The signed production artifacts are ready for distribution and the tested backend fixes are live. Public Hosting/GitHub download links were not changed by this operation.
