# EduLearn classroom pilot candidate — 5 November 2026

## Candidate

- Source: the release branch based on `origin/main` at `85fbda0`, with `origin/supabase-migration` merged for the current teacher/admin portals and Supabase fixes. Record the final full commit SHA before building.
- Scope: the October 28 app and portal changes, the later admin roster and selected-student quiz fixes, and the connected Supabase classroom pilot. Q2 lesson placement proposals remain unchanged pending a device playthrough.
- Android version: `0.1.0+22`, package `ph.edulearn.edulearn`. Expected split version codes: ARM64 `2022`, ARMv7 `1022`.
- Tag: `classroom-pilot-v0.1.0-22`. The existing `0.1.0+4` release and live manifest are separate and must remain intact.

## Preparation sequence

1. Run `tools/verify.ps1 -Integration` with Node 22, Flutter 3.41.6, and the repository dependencies. Check the two GitHub CI jobs on the exact candidate commit.
2. Build both portal bundles from the clean commit using `node tools/build-release-web.mjs`.
3. Preserve the existing release key. From `apps/student_app`, run `flutter build apk --release --no-pub --split-per-abi --target-platform android-arm,android-arm64 --build-number=22 --dart-define-from-file=../../supabase/client.local.json`.
4. Run `node tools/verify-android-release.mjs`. It checks package, ABI, installed codes, version name, release certificate, and SHA-256, then writes ignored `work/release-candidate.json`.
5. Run `node tools/publish-android-release.mjs --prepare` to create a draft release with only the two verified APKs. Run `node tools/stage-connected-release.mjs` to create the exact `release.json`, page, redirects, and portal bundles under ignored `work/`.
6. Review the source commit, tests, independent Claude assessment, APK hashes, draft asset URLs, Hosting config, and remaining risks before public publication.
7. After approval, run `node tools/publish-android-release.mjs --publish`, deploy Hosting using `work/firebase-live-hosting.json`, and run `node tools/check-connected-release.mjs --full-download`.
8. Install or upgrade the publicly downloaded ARM64 APK on a phone. Verify its hash and installed version, then sign in, open a teacher lesson, complete gameplay, save progress, and cold restart. Distribution is complete only after those checks pass.

Expected public URLs after publication:

- `https://github.com/kinminowa/edulearn-downloads/releases/tag/classroom-pilot-v0.1.0-22`
- `https://edulearn-students-6f82.web.app/downloads/edulearn-android.apk`
- `https://edulearn-students-6f82.web.app/downloads/edulearn-android-32bit.apk`
- `https://edulearn-students-6f82.web.app/release.json`

## Current evidence and blockers

- The live `0.1.0+4` pages, manifest, GitHub asset metadata, and redirects passed the read-only checker on 5 November. The checker did not download and hash the full APKs.
- Local Node suites passed: Supabase 61 on the integrated source, student functions 37, teacher functions 7, student web logic 47, release-version 2, and Firebase compatibility 2. Firestore rules passed 11 emulator cases. The Firebase emulator integration suite passed 12 cases before the branch merge; the merge did not change either function codebase it exercised.
- Dart analysis found no issues. Flutter tests passed on the integrated source: backend 4, core 36, shared UI 6, admin 90, teacher 142, student 119. A writable SDK overlay was used because the installed SDK is outside the workspace.
- The full repository verification entry point requires Node 22; this terminal has Node 24. No build 22 APK or portal bundle has yet been verified.
- `claude -p` was invoked for an independent teacher/admin and release review but returned `ECONNREFUSED`; there is no Claude assessment.
- GitHub Actions could not be queried through the CLI because its API connection was blocked. ADB could not start its daemon, so current phone availability is unknown.
- The release scripts now refuse an older or differently labeled tag and require exact candidate hashes. No draft release, Hosting deploy, or public publication has occurred.
