# Verification

## Firebase integration — 15 October 2026

- Created project `edulearn-students-6f82`, registered Android/web apps, created its free-tier Singapore Firestore database and deployed the enrollment access rules.
- Firebase Emulator Suite integration passed: admin approval, teacher/class setup, roster-bound student codes, protected progress, idempotent rewards, teacher summaries, private text/file lessons, replacement-code recovery and revocation.
- Backend progression tests pass, including the original five-day totals (195 XP, 12 coins, five collectibles). All 25 Flutter tests pass, including new cloud repository and student enrollment tests.
- Flutter web compilation and Android debug APK build pass. The APK targets the local Firebase emulators; no claim of a device playthrough of this new backend version is made here.
- Production Functions/Storage are not deployed; Firebase Authentication initialization and App Check setup remain outstanding. No billing account was attached. See [firebase-backend.md](firebase-backend.md) for activation requirements and exact commands.

Earlier validation entries below are historical.

## Forest quest screen restored — 28 September 2026

- Restored the earlier forest background, winding gold trail, ten circular weekday nodes and selected-character marker. Nodes now read curriculum progress and open the 3D world rather than the legacy quiz activity.
- Flutter analysis and web build pass. Browser check at 390×844 confirmed a locked node displays the prerequisite message and MON opens Venue A Day 1 with its correct frontier. The internal game engine and saved reward logic were unchanged.

## Curriculum engine — 28 September 2026

- Source: `Level1_Teritoryo_ng_Pilipinas.blend`, exported without modifying the original. Venue A uses its coastal terrain, island, viewpoint, territory area, harbor and pavilion.
- Flutter analyzer: no issues. All 21 Flutter tests pass. Flutter web build passes.
- `node test/journey_navigation_test.mjs` passes: all 12 learning interactions are reachable, locked frontiers and water block movement, and four transitions follow continuous paths with a single arrival event. NPCs and chests also block movement.
- Edge at 390×844: input-driven exploration completed all five Venue A days and 12 interactions, earning 195 XP, 12 coins and five treasures. An incorrect answer awarded nothing and allowed retry. Reloading during the first transition resumed the journey and retained rewards.
- Five venues and 25 day slots are defined. Only Venue A is playable; Venues B–E intentionally have no substitute worlds or lessons.
- The final browser run passed with no page errors. After completing Venue A, selecting Venue B displayed its unlocked status and unavailable-world message; saved data retained all five completions and 12 claims.
- These checks cover the browser rendering of the Flutter app and its embedded 3D runtime. Native Android/iOS execution and production Firebase integration remain unverified; the Android packaging limitation below still applies.
- Implementation and extension guide: [curriculum-engine.md](curriculum-engine.md).

## Earlier checks

- Flutter static analysis: no issues.
- Unit tests: 3 passed (quest locking, replay XP, restore, failed-save behavior).
- Flutter web build: passed.
- Browser interaction test at 390×844: direct login to home, steady 3D rest pose, triggered greeting and return to rest, next-adventure card to dashboard, Play to map, first activity completion and local persistence, back navigation and homepage Let's Go route passed.
- 3D asset: one Greeting clip with 19 channels, skeletal animation and facial morph weights.
- Firebase and native Android runtime: not yet verified against a connected backend/device.

## Android packaging result
The Android build reached Java compilation but failed in this Codex Windows sandbox with AccessDeniedException during Path.toRealPath for an existing readable dependency JAR. A standalone Java diagnostic reproduced this on JDK 21 and JDK 22. Restarting Gradle and granting SDK/ancestor access did not resolve it. No APK was produced, and native runtime behavior remains unverified.
Run .\Build-Android.ps1 in a normal VS Code PowerShell terminal from the project directory to retry outside this sandbox. The output, if successful, is build/app/outputs/flutter-apk/app-debug.apk. It is a debug/test build, not a production-signed release.

## Four-character update
Source: Chibi2_All4_Lineup1.blend. Flutter analysis is clean; all six unit tests passed; web build passed. Browser validation loaded all four 3D exports, verified steady resting poses, selected Melchora, triggered her greeting, opened the quest map, and restored the selected character after reload. Android packaging remains unverified because of the previously documented sandbox Java path error.

## Stone platform update
Both Stone_Big and Stone_Small from Props_Stones.blend are included as static meshes in all four homepage GLBs. Export checks confirmed the stones are not animation targets. Browser checks loaded all four scenes and verified the greeting on the combined Rizal scene. Flutter analysis and web build passed.

## Village exploration update — 27 September 2026
- Original Village_Level.blend exported without changing source geometry/materials.
- Flutter analyzer: no issues. 12 unit tests pass, including serialized concurrent writes.
- All six reward areas reachable in a collision flood-fill (22,320 sampled positions). Reproduce with `node test/village_logic_test.mjs`.
- Edge browser, 390×844: actual input-driven traversal collected rewards in order glade → market → house → bridge → gazebo → well; wrong answer withheld reward, correct answer opened chest, six claims awarded 60 XP/6 coins/6 treasures, and level two unlocked. Reload retained claims and active level.
- Emulated multi-touch: walking covered 2.19 world units versus 3.94 running over equivalent intervals; releasing controls stopped movement.
- All four current character GLBs loaded successfully in the village runtime.
- Browser runtime validated; native WebView performance, Android APK and iOS builds remain unverified. Firebase rules remain undeployed and untested against an emulator.
