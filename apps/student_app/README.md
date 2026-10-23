# EduLearn — Flutter student app

Flutter implementation based on the supplied Figma screenshots, using all four characters from Chibi2_All4_Lineup1.blend.

## Run in VS Code
Open this folder in VS Code with the Flutter and Dart extensions. Run:
```sh
flutter pub get
flutter run -d chrome
```
For an Android phone or emulator, run `flutter devices`, then `flutter run -d DEVICE_ID`.
Android SDK/toolchain and an emulator or USB device must be configured. iOS builds require macOS and Xcode.

The app now defaults to Firebase enrollment with name, student number and the individual code supplied by the teacher. Cloud activation is pending the Firebase setup steps documented below. For connected local development, run the Firebase emulators and use `flutter run --dart-define-from-file=firebase/emulator.defines.json` (Android emulator). To explore the former device-only demo explicitly, use `flutter run --dart-define=LOCAL_PREVIEW=true` with code **DEMO**.
Choose Jose Rizal, Gabriela Silang, Andres Bonifacio or Melchora Aquino after login. Rotate the character by dragging, press “Say hello”, then enter the village from PLAY.

## Implemented
- Login → character selection → home → Quest dashboard → Play → journey map → Venue A’s 3D territory world. No bottom navigation.
- Real 3D GLB, steady resting pose and a Greeting animation; reduced-motion preference respected.
- Touch joystick, walking/running, following camera, baked land/sea navigation and physical NPC/object/chest discoveries.
- Five connected playable days in Venue A, with sequential unlocking, celebration/travel transitions and saved XP/coins/collectibles.
- A five-venue × five-day curriculum model; Venues B–E reserve their own separate worlds.
- Server-validated cloud progress, rewards and teacher summaries; failed cloud saves do not grant local rewards.
- Individual student-number/code enrollment, admin-to-teacher approval code structure and class-isolated access rules.
- Manuscript lesson list and text/PDF reader; teacher lesson upload/publishing APIs ready for the future dashboard.
- Separate UI, progress state, local development repository and authoritative Firebase action repository.
- Android, iOS and web project scaffolds. Web preview keeps a mobile width.

## Characters
All four active characters come from Chibi2_All4_Lineup1.blend. The original Downloads file is unchanged. Separate GLB exports use the *_lineup2.glb filenames. Each has an added basic rig and Greeting clip with facial morphs. Models remain steady until the greeting is triggered. The choice is saved with preview progress and used on home and in the village. Change character from the homepage. See docs/character-selection.md for asset mapping and limitations.

## Firebase
Project **edulearn-students-6f82** has been created, Android/web apps registered, the free-tier Firestore database created in `asia-southeast1`, and access rules deployed. The app's registered Firebase configuration is included; no private server keys are bundled.

**Production is not yet live.** Cloud Functions and file storage require the owner's Blaze billing setup. Firebase Authentication providers and App Check registration also need completion. No billing account was attached. The complete backend has been exercised locally against Firebase Authentication, Functions, Firestore and Storage emulators.

See [firebase-backend.md](docs/firebase-backend.md) for setup, callable contracts, data layout, code redemption/recovery, manuscript uploads, teacher visibility, access rules, emulator commands and current deployment limitations. No teacher/admin dashboard UI was built.

## Future architecture
See [architecture.md](docs/architecture.md) for the intended teacher/student data boundaries. No teacher or admin dashboard has been built.

## Validation
`flutter analyze`, `flutter test`, `flutter build web --no-wasm-dry-run`.
Unit tests cover level locks, duplicate rewards, saved-session restoration, failed saves, concurrent writes, and character-selection persistence.
The mobile binary still needs device testing. Questions are sample curriculum. The active scene comes from Level1_Teritoryo_ng_Pilipinas.blend. See [curriculum-engine.md](docs/curriculum-engine.md) for the current architecture, five-day flow, content editing and validation limits. The earlier village implementation is retained as inactive legacy assets.

## References
[Model viewer package](https://pub.dev/packages/model_viewer_plus)
[Firebase anonymous auth](https://firebase.google.com/docs/auth/flutter/anonymous-auth)
[Firestore security](https://firebase.google.com/docs/firestore/security/overview)


## Build the Android app
In a normal VS Code PowerShell terminal, run:
```powershell
.\Build-Android.ps1
```
The source is a Flutter mobile app. For the connected local backend use `flutter build apk --debug --dart-define-from-file=firebase/emulator.defines.json`; its backend must be running on the development computer. Production builds use the registered project and need the cloud activation steps above. See docs/verification.md for validation history and docs/firebase-backend.md for the current backend.


## Q1 and Q2 exploration additions
Automatic walk/jog follows joystick pressure, release stops, and dragging the scene provides a 360-degree camera with bounded tilt. The Run toggle is removed. Existing quests, maps, rewards and completion rules are retained.

Optional glowing lesson books follow baked walkable paths. Their facts come from the pinned lesson contexts; teacher edits regenerate the evidence layer. Collecting saves an idempotent clue ID with progress, awards no XP or coins, and cannot complete a lesson. The Explorer journal shows collected readings and a derived stamp for each complete set. Q3/Q4 mechanics are unchanged. New connected clients fetch the additive metadata through getStudentQuestTrack; restart the local Functions service to load this backend change.

Verification: 44 Flutter tests, 18 backend unit tests, connected grade/progress emulator integration, 175 reachable evidence positions across Q1/Q2 and all grades, and real WebGL renderer checks for both quarters passed. Static analysis found no errors or warnings; existing informational lint notices remain. The APK was checked against all current game source assets and the generated catalog. Comparison against the previous APK confirmed no original catalog changes after excluding additive adventure metadata.

APK: outputs/EduLearn-Q1-Q2-explorer-missions.apk (connected local emulator build; backend and USB reverse are required for sign-in/cloud saves). No Android device was detected during this build, so installation and physical-device visuals remain unverified.

## Q3 supplied Blender integration
Q3 uses design_sources/q3_integration/v001 copies of Q3_QuestMap_ThemePark.blend and Q3_Gameplay_World.blend. The supplied Downloads originals and previous quarter assets are retained. Run tools/integrate_q3_places.py with Blender, then node tools/build_school_ap6.cjs to regenerate. The whole-quarter map projects 35 daily nodes across the seven authored chapter sites; it uses the existing saved lesson IDs and global levels 51-85. Static sample progress meshes are excluded from the rendered background.

Gameplay exports the supplied terrain and scenery to quarters/q3/place_v001. The navigation bake excludes collider components separately (including joined tree trunks); exterior boundaries use the terrain coastline. All 35 Q3 lesson entry, encounter, finish and next-day routes pass navigation checks. Q3 camera clearance avoids entering hills, and obstructing landmarks fade to keep the character visible. Automatic walk/jog and 360-degree orbit continue to use the existing shared controls.

Q3 also receives lesson-context evidence books and the saved Explorer journal. No original questions, answer keys, reward grants, progression IDs or other quarter layouts change. Existing enrolled tracks receive the art-only layout refresh while retaining teacher edits and saved state. New art has been checked with the actual renderer and widget previews using synthetic progress; physical Android performance remains unverified until a phone is connected.

## Q2/Q3 preview pagination revision
The current preview UI uses one five-day chapter per page for Q2 and Q3, with Next/Previous arrows and larger level markers. Global level numbering remains continuous (Q2: 26-50; Q3: 51-85). Q2 reuses its five authored chapter crops; Q3 uses seven new chapter-camera renders from the supplied ThemePark source. Runtime metadata uses mapScope=chapter, q2-paged-v003 and q3-paged-v002. Whole-quarter renders remain preserved as source/reference assets. render_q3_chapter_maps.py regenerates the Q3 chapter previews.

Opening from the quarter list now honors the requested chapter once and allows subsequent page navigation, including following saved progression after returning from gameplay. Widget tests cover both quarters, five visible nodes, saved marker placement and navigation without changing saved progress. Final validation passed 47 Flutter tests and 20 backend unit tests. A catalog comparison against the previous APK confirms only Q2/Q3 map metadata changed; all gameplay placement, lessons, rewards, evidence and IDs remain unchanged.

## Q4 supplied Blender integration
The current Q4 preview uses Q4_QuestMap_ThemePark.blend, rendered as seven five-level chapter pages (levels 86-120). The gameplay setting uses Q4_Gameplay_World.blend, exported to quarters/q4/place_v001 with terrain navigation and per-component obstacle exclusion. Downloads originals are copied into design_sources/q4_integration/v001 and remain unchanged. Regenerate with integrate_q4_places.py, render_q4_chapter_maps.py and build_school_ap6.cjs.

Q4 retains the shared automatic walk/jog, 360-degree orbit, camera clearance, lesson evidence books and saved Explorer journal. All lesson IDs, questions, answer keys, reward grants and progression rules are preserved. Q1-Q3 catalog layouts remain unchanged. Existing enrolled students receive q4-paged-v002 through the existing pinned-layout refresh while retaining teacher edits and saved progress. Each Q4 map page has five non-overlapping markers at 360x780. Validation passed all 48 Flutter tests, 21 backend unit tests, navigation for all 160 grade-specific lessons and 408 evidence positions. Actual WebGL and evidence-card checks passed for Q4. Preview screenshots use synthetic progress; physical-device performance still needs a connected Android device.

### Q4 preview correction (current behavior)
Q4 keeps the entire Q4_QuestMap_ThemePark Blender map visible on every page. Only five level markers are shown at a time; Next/Previous changes the five-level group without cropping the map. The five marker positions are spread across the full authored map, reused per chapter page. The current revision is q4-full-background-five-levels-v003. The earlier cropped chapter previews are retained as unused reference assets. Q2 and Q3 behavior is unchanged. Eight map/navigation widget tests and three pinned-layout migration tests passed after this correction; the prior full 48-test Flutter suite and connected-backend integration passed before this map-metadata-only correction.

### Current preview requirement for ALL quarters
Every quest preview must show the entire authored Blender map background with only five level markers at a time and Next/Previous controls. Do not crop Q2 or Q3 into chapter-area views. Q2 now uses q2-whole-map-v002.png on all five pages (q2-full-background-five-levels-v004); Q3 uses q3-themepark-whole-map-v001.png on all seven pages (q3-full-background-five-levels-v003). Q4 already follows the same rule. Marker groups retain continuous lesson numbering and saved state. Regeneration scripts preserve this full-background behavior. Eight preview/navigation widget checks and four layout/background regression checks passed after this correction. Gameplay, rewards, lesson content and Q1/Q4 layouts are unchanged.
