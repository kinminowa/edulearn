# EduLearn classroom pilot candidate — 5 November 2026

## Candidate

- Source: the release branch based on `origin/main` at `85fbda0`, with `origin/supabase-migration` merged for the current teacher/admin portals and Supabase fixes. Record the final full commit SHA before building.
- Scope: the October 28 app and portal changes, the later admin roster and selected-student quiz fixes, and the connected Supabase classroom pilot. Q2 lesson placement proposals remain unchanged pending a device playthrough.
- Android version: `0.1.0+23`, package `ph.edulearn.edulearn`. Expected split version codes: ARM64 `2023`, ARMv7 `1023`.
- Tag: `classroom-pilot-v0.1.0-23`. The existing `0.1.0+4` release and live manifest are separate and must remain intact.

## Preparation sequence

1. Run `tools/verify.ps1 -Integration` with Node 22, Flutter 3.41.6, and the repository dependencies. Check the two GitHub CI jobs on the exact candidate commit.
2. Build both portal bundles from the clean commit using `node tools/build-release-web.mjs`.
3. Preserve the existing release key. Run `node tools/build-release-android.mjs` from the clean candidate commit. It binds the source, client configuration hash, build timestamp, and APK hashes in `work/android-build.json`.
4. Run `node tools/verify-android-release.mjs`. It checks package, ABI, installed codes, version name, release certificate, and SHA-256, then writes ignored `work/release-candidate.json`.
5. Run `node tools/publish-android-release.mjs --prepare` to create a draft release with only the two verified APKs. Run `node tools/stage-connected-release.mjs --preview` to create the exact `release.json`, page, redirects, and portal bundles under ignored `work/release-preview/`. Preview Hosting configuration is separate and must not be deployed.
6. Review the source commit, tests, independent Claude assessment, APK hashes, draft asset URLs, Hosting config, and remaining risks before public publication.
7. After approval, run `node tools/publish-android-release.mjs --publish`, run `node tools/stage-connected-release.mjs` again to stage the verified published assets, deploy Hosting using `work/firebase-live-hosting.json`, and run `node tools/check-connected-release.mjs --full-download`.
8. Install or upgrade the publicly downloaded ARM64 APK on a phone. Verify its hash and installed version, then sign in, open a teacher lesson, complete gameplay, save progress, and cold restart. Distribution is complete only after those checks pass.

Expected public URLs after publication:

- `https://github.com/kinminowa/edulearn-downloads/releases/tag/classroom-pilot-v0.1.0-23`
- `https://edulearn-students-6f82.web.app/downloads/edulearn-android.apk`
- `https://edulearn-students-6f82.web.app/downloads/edulearn-android-32bit.apk`
- `https://edulearn-students-6f82.web.app/release.json`

## Review follow-up for build 23

Build 22 at `b9f8f5808e5516697049a1a301ae6de7e77e8eb6` passed both GitHub CI jobs (run 41876234832), built both signed APKs and portal bundles, and upgraded the attached phone from code 2021 to 2022. Its installed ARM64 hash matched the verified local artifact. Its draft remains unpublished and is superseded by build 23.

Claude's independent review found publication blockers. Build 23 fixes selected-student audience selection and preservation in the connected teacher editor, retains successful CSV-import codes after a later failure, records planned tagged URLs separately from observed draft URLs, refreshes and verifies the published release, and checks the live version/commit against the candidate. Portal provenance hashes every bundle file and records the client configuration hash. Staging preserves the referenced game-settings assets. Planned URLs are for review until publication; they are not evidence of a working public download.

Production and disposable QA Supabase projects were found inactive and resumed using the existing CLI credential. Both now report ACTIVE_HEALTHY; the hosted QA probe passed all 20 workflow/security checks and production has all 15 migrations applied, including `20261028000300`. Evidence is in `work/acceptance-2026-10-25/staging-connected.log` and `work/production-migration-evidence.log`. The Auth settings checker now reads `external.anonymous_users`, matching the hosted API response.

Claude's third independent review returned GO on code after the fixes, while withholding release readiness until the new build, CI, public download, and phone workflow checks pass. Its full responses are stored in ignored `work/claude-readiness-review*.txt`.

The candidate source SHA and artifact hashes are recorded by the verification scripts in ignored `work/release-candidate.json`; final test evidence remains under `work/` so it does not mutate the build commit. A new build 23 commit, CI run, APKs, portal builds, independent follow-up review, and complete device workflow are required before approval. Never relabel the build 22 draft or assets as build 23.

## Earlier preparation evidence (historical; superseded where noted)

- The live `0.1.0+4` pages, manifest, GitHub asset metadata, and redirects passed the read-only checker on 5 November. The checker did not download and hash the full APKs.
- Local Node suites passed: Supabase 61 on the integrated source, student functions 37, teacher functions 7, student web logic 47, release-version 2, and Firebase compatibility 2. Firestore rules passed 11 emulator cases. The Firebase emulator integration suite passed 12 cases before the branch merge; the merge did not change either function codebase it exercised.
- Dart analysis found no issues. Flutter tests passed on the integrated source: backend 4, core 36, shared UI 6, admin 90, teacher 142, student 119. A writable SDK overlay was used because the installed SDK is outside the workspace.
- The full repository verification entry point requires Node 22; this terminal has Node 24. No build 22 APK or portal bundle has yet been verified.
- `claude -p` was invoked for an independent teacher/admin and release review but returned `ECONNREFUSED`; there is no Claude assessment.
- GitHub Actions could not be queried through the CLI because its API connection was blocked. ADB could not start its daemon, so current phone availability is unknown.
- The release scripts now refuse an older or differently labeled tag and require exact candidate hashes. No draft release, Hosting deploy, or public publication has occurred.

## Publication result for build 23 (5 November 2026)

- Source `f5c34cb0100807e10476398ec3d4fed3e3ca6958`, version `0.1.0+23`. GitHub CI run 41978611463 passed both jobs (`checks`, `integration`).
- `verify-android-release` passed for both APKs: package `ph.edulearn.edulearn`, version codes ARM64 `2023` and ARMv7 `1023`, release certificate `4c2f4651…1120a8`.
  - ARM64 SHA-256: `10a2a64b498f4f762f6358490ca3ecab8a191da2dd77920ffb6e58319140a7cd`
  - ARMv7 SHA-256: `83217fdb7e855faf172db9b3010557b238c481362c15e34fb3f52746aaa018a1`
- Both portal bundles were built from the same commit. The writable SDK overlay was missing `flutter_service_worker.js`, which was copied in from the installed Flutter 3.41.6 SDK. No source change was involved.
- Release `classroom-pilot-v0.1.0-23` is published. GitHub reported asset digests that match the verified hashes.
- Hosting was deployed from `work/live-web`. `check-connected-release --full-download` passed: `/`, `/teacher/` and `/admin/` return 200; `release.json` reports `0.1.0+23` at the candidate commit; both download redirects serve APKs whose full-download hashes match.
- The attached TECNO KL5 was upgraded in place from code 2022 to 2023 using the APK downloaded from the public GitHub URL. The installed `base.apk` hash matches the ARM64 hash above, and a cold launch reached `MainActivity` with no crash.
- **Still outstanding:** a hands-on phone check of sign-in, opening a teacher lesson, gameplay, saving progress, and a cold restart with progress intact. Distribution is not complete until that passes.
- The build 22 draft is still unpublished and has not yet been deleted.

## Physical phone acceptance follow-up (5 November 2026)

Verified on the attached TECNO KL5 running public build 23 (version code 2023):

- Re-ran the full public-download checker: both APK downloads match the candidate hashes, and the manifest, portal bundles, redirects, and game assets pass the checker.
- Enrolled an isolated synthetic learner through the released app, selected a character, and reached the home screen.
- Opened a teacher-published text lesson through Classroom. The backend recorded one active enrollment and one lesson read for the isolated fixture.
- Entered the 3D village, saved the first clue, and answered a gameplay discovery correctly. The UI awarded 15 XP and one coin and reported 1/2 discoveries.
- Force-stopped and cold-launched the app. Android reported `LaunchState: COLD`. The learner remained signed in and the home screen retained 15 XP. The saved backend state compared equal before and after restart (revision advanced from 5 to 6 on startup).
- Evidence is retained privately under ignored `work/acceptance-2026-11-05/`; no enrollment codes, tokens, or student records are included in this document.

**Still outstanding:** completion of the entire first gameplay level and its completion reward/next-level transition. The desktop mirror provides only short joystick drags; the observed test reached 1/2 discoveries. This is incomplete acceptance evidence, not a passed level-completion test. Distribution remains incomplete under the original release criteria. The isolated test fixture is retained for finishing this check and must be cleaned up afterwards.
