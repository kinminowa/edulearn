# EduLearn QA17 physical Android acceptance — 26 October 2026

**Status: PASSED physical acceptance on the tested TECNO Android14 device.** This report records the user's authorized physical-device follow-up to the [final system audit](2026-10-26-final-system-audit.md). Android is the release target; web speech/translation work is excluded.

## Device and artifact

TECNO KL5, Android14/API34, connected by authorized USB debugging. QA17 is installed as `ph.edulearn.edulearn.qa`, versionCode17/versionName0.1.0. The installed base APK hash exactly matches the signed artifact: `b34cf7daffab30c9aa1f8a7213893a52f064f23cff54475f4b562d5678ce4157`. Its certificate and all14 new bundled models/runtime were verified in the main audit.

Evidence: `work/android-final-2026-10-26/installed-identity.json`, `installed-package.log`, `install.log`; signed artifact evidence in `work/final-audit-2026-10-26`.

QA12 was upgraded in place to QA17 using `adb install -r`, without uninstalling or clearing app data. The first observed QA17 screen was login; no pre-upgrade authenticated-screen capture exists, so that observation is not attributed to the upgrade. A fresh synthetic recovery code successfully re-enrolled the same staged learner and restored saved progress. Reinstallation/session persistence is tested separately below.

## Selection, greeting and actual progression

- Selected Andres through the real Home roster and Use button. Home showed Andres after cold restart and gameplay rendered Andres with his correct model. Physical joystick input produced movement and changing poses.
- Opened the actual 3D focus view and tapped Andres. The visible greeting says “Kumusta! Ako si Andres Bonifacio.” The user confirmed the QA17 greeting was audible. The working Android speech source was not changed.
- The learner already had the two first-day discoveries from earlier testing. Moved through the real game with the joystick, tapped Finish Day1, observed Level1 complete, then tapped Next · Level2. The server recorded day1 completed with Andres; Level2 and the session restored after a cold restart. This is not represented as fresh answering of both questions in that particular run.

Evidence: selected-andres.png, andres-cold-home.png, andres-gameplay-ready.png, greeting.png, andres-q1.mp4, after-completion.json, completed-confirmed.png, level2-transition.png, level2-cold-restart.png, progression-restart.log and progression-state.json.

## Character and quarter sweep

The four environmental settings are the existing Q1–Q4 gameplay worlds. The app has no general four-toggle Settings screen; no undocumented settings were invented.

Andres was selected through the real UI. To cover locked characters and later worlds without altering real learner records, the remaining sweep uses only the backed-up synthetic Android learner in disposable staging. The fixture seeds prerequisites, sets the canonical character ID, then the actual phone app cold-starts, restores that identity on Home, opens gameplay through the real UI, and receives physical joystick input. These checks test saved-ID-to-native-gameplay routing; they are not described as 18 full manual unlock journeys.

For each model, the harness records Home identity, visible ready level/quarter, idle/moving/stopped screenshots and a seven-second physical screen recording. Cropped contact sheets aid visual review; the full original screenshots/videos remain the primary evidence. Desktop all18 weighted-deformation/animation regressions and actual Flutter bundle checks remain complementary evidence.

| Character | Environment | Home identity / native game / motion review |
|---|---|---|
| Andres Bonifacio | Q1 | Pass |
| Emilio Jacinto | Q2 | Pass |
| Emilio Aguinaldo | Q1 | Pass |
| Apolinario Mabini | Q3 | Pass |
| Antonio Luna | Q1 | Pass |
| Gregorio del Pilar | Q1 | Pass |
| Manuel L. Quezon | Q1 | Pass |
| Sergio Osmeña | Q1 | Pass |
| Josefa Llanes Escoda | Q4 | Pass |
| José Abad Santos | Q1 | Pass |
| Manuel Roxas | Q1 | Pass |
| Elpidio Quirino | Q1 | Pass |
| Ramon Magsaysay | Q1 | Pass |
| Carlos P. Garcia | Q1 | Pass |
| Diosdado Macapagal | Q1 | Pass |
| Jose Rizal | Q1 | Pass |
| Gabriela Silang | Q1 | Pass |
| Melchora Aquino | Q1 | Pass |


Evidence directory: `work/android-final-2026-10-26`; `character-device-final.json`, `character-device-results.json`, `character-sweep.log`, `pose-review-*.png`, each character's `*-home.png`, `*-qN-*.png` and `*-qN.mp4`.

## Recovery, installation and cleanup

Reinstalled the identical signed QA17 with `adb install -r`; the session remained signed in, the saved character/gameplay returned, and the server state hash was unchanged. Restored the original synthetic learner state after fixture seeding and verified the exact original state hash. The app is left with Andres selected through the real UI while retaining the original learning progress. Evidence: reinstall-results.json, restoration-results.json and final-state.json.

The staging fixture checks are guarded to project `iylqcdwiodeaamiruhtc`, named `edulearn-qa-20261025`; production is never mutated. The original synthetic state is backed up privately before scene seeding. Device stay-awake is temporarily set only for this run and restored afterward. No existing production package is uninstalled or cleared.

Android UIAutomator briefly failed during an animated loading transition; the test now retries bounded UI reads. ADB also briefly reset its connection, recovered automatically, and the sweep continued. Those tooling failures are retained in logs and do not establish an application crash. An optional local MP4 frame-extraction experiment did not complete; original captures and composed screenshots are used for review instead.

## Result and release scope

**All18 character contexts, all four quarter worlds, audible greeting, physical movement, progression/cold restart, in-place install/reinstall and synthetic-state recovery passed.** 25 device acceptance cases are recorded in device-acceptance-cases.json. This closes MAN-02/MAN-07 for QA17 on this device and supplies the final native verification for CHAR-001/AUD-013. The main audit's333 automated cases and10 Node22 integration cases remain passing; no product source change was needed during this device run.

This follow-up is physical acceptance of the exact QA17 staging build on this TECNO Android14 device. It does not turn a QA package pointing to disposable staging into the production package. Production configuration and deployment remain a separate release operation. No new web translation/speech feature, production mutation or unrequested commit was performed.
