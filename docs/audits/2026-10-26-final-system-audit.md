# EduLearn final system audit — 26 October 2026

> Production follow-up: the signed production APK is now built and installed; tested backend fixes are deployed; actual production enrollment, lesson completion and cold-restart smoke checks passed. See [production release evidence](../releases/2026-10-26-production-release.md). The staging-only decision below is historical and superseded for these three release steps.


Latest follow-up: [QA17 physical Android acceptance](2026-10-26-android-device-acceptance.md) — **passed on TECNO Android14; the deferred device blocker is closed.**

## 1. Executive summary

**Decision: READY WITH CONDITIONS for controlled staging QA on the tested configuration. Production release preparation/deployment remains pending.** The character mismatch and missing locomotion have been corrected and verified across all 18 character assets. The connected browser journey demonstrates enrollment, selected-character persistence, visual greeting, movement, lesson completion and restored progress. Android remains the intended release target. Browser speech and translation work are excluded at the user's request; the working Android speech source is unchanged.

This report consolidates the [earlier system audit](2026-10-26-system-audit.md), [character mapping investigation](2026-10-26-character-selection.md), [locomotion follow-up](2026-10-26-browser-release-readiness.md) and [backend/recovery evidence](2026-10-25-acceptance-followup.md). Earlier failures remain recorded; this report distinguishes fresh reruns from retained evidence. It does not claim a bug-free system or substitute browser tests for physical Android acceptance.

Fresh verification passed all16 steps, 333 named automated cases and all10 Firebase integration scenarios. The web and signed QA17 Android builds succeeded. Production was not deployed or mutated. The existing working tree includes user-authored Home, terrain, curriculum and artwork changes; those were preserved.

## 2. Project inventory

The inventory covers **669 source/configuration/document files and 206,066 lines**, including generated curriculum data. File hashes, module counts, literal RPC resolution and tracked private-key-marker checks are recorded in `work/final-audit-2026-10-26/inventory.json`. This is an inventory, not a claim of manual review of every line.

| Module | Architecture and reviewed workflows | Evidence |
|---|---|---|
| Student app | Flutter/Dart; enrollment, StudentStore, Home selection, profile, classroom, Gabay, maps, gameplay bridge; Three.js/GLB | 107 Flutter cases; 36 JS cases; built browser journeys and APK |
| Teacher portal | Flutter/Riverpod; class, lesson, submission and grading repositories; active Supabase and legacy Firebase paths | 29 Flutter cases; hosted role/classroom workflows |
| Admin portal | Flutter/Riverpod; identity, privileged staff state and roles | 10 Flutter cases; handler and hosted authorization controls |
| Shared packages | edulearn_backend configuration/RPC/Realtime; core models; UI | 4 backend, 36 core and 3 UI cases |
| Supabase | Auth, PostgreSQL/RLS/RPC transactions, Storage, Realtime; 12 migrations; three Edge Functions | 56 local cases; Deno checks; isolated hosted probe; retained recovery rehearsals |
| Firebase | Legacy student JS and teacher TS functions; Firestore/Storage rules | 36 unit cases, type checking, 11 rule/ownership cases and separate integration suite |
| Android | Kotlin manifest, speech, WebView asset routing and signing | Source inspection, signed QA17 and fresh physical acceptance on TECNO Android14 |
| Delivery | CI, Node 22 verification, release manifest and hosting/APK scripts | Local verification and release validation; remote candidate CI/rollout not performed |

Runtime: Node 22.23.4, Flutter 3.41.6, Dart 3.11.4, local Deno 2.9.6, Blender 5.2.2. Browser verification uses isolated external Chrome 155.0.8059.85 and Edge 155.0.4283.62. Earlier hosted runtime evidence identifies Supabase Edge 1.77.8 with compatible Deno 2.1.4; the local Deno version is not the hosted version.

Review covered app entry points, configuration, dependency manifests, session/role boundaries, RLS/RPCs, chapter gating, transactions/idempotency, character selection/save/restore, model routing, native bridge, lifecycle/cleanup, tests and deployment scripts. Literal RPC names resolve to migration definitions. Grade 4/5 and other documented pilot limitations remain limitations. Payments/webhooks are not implemented integrations and are not invented acceptance requirements.

## 3. Defect register

| ID | Severity | Component / observed defect | Root cause | Fix | Status |
|---|---|---|---|---|---|
| AUD-001 | Medium | Chapter evidence gate bypass | Evidence action omitted from gated actions | Gate both backend implementations | Fixed; regressions and staging pass |
| AUD-002 | Medium | Student API malformed inputs | Invalid container/read shape reached runtime/RPC path | Validate before dispatch | Fixed; regression pass |
| AUD-003 | Medium | Analyzer polluted by archived code | Work snapshots in analysis scope | Exclude snapshots | Fixed |
| AUD-004 | Medium | Incomplete verification coverage | Current Supabase/shared suites absent | Add local/CI steps | Local checks fixed; remote CI remains not run |
| AUD-005 | Medium | Obsolete map tests | Retired terrain/layout assumptions | Assert current quarter/curriculum behavior | Fixed |
| AUD-006 | High advisory severity | Firebase dependency paths | Vulnerable transitive tooling and legacy multipart dependency | Compatible parents and scoped overrides | Three fresh npm audits report zero advisories |
| AUD-007 | High | Obscured integration failures | Stale artwork assertion, runtime/lifecycle/resource interference | Node 22, current pinned-catalog assertion, serial scenarios and bounded lifecycle | Fresh 10/10 pass on Node22 |
| AUD-008 | Low | Conflicting setup documentation | Historical Firebase instructions mixed with active pilot | Identify Supabase pilot and Node 22 requirements | Fixed |
| AUD-009 | High acceptance blocker | Blank embedded browser screenshot | Renderer/GPU environment discrepancy | Verify supported external browser/default CanvasKit | External Chrome journey passes; broader device matrix open |
| AUD-010 | Medium | Lesson/staff invalid JSON returned 503 | Missing parse/object guards | Return 400 before database work | Fixed; local tests and retained hosted negatives |
| AUD-011 | Medium | Invalid staff flags became false | Boolean coercion before privileged writes | Require actual booleans | Fixed; valid/invalid controls and role checks |
| AUD-012 | Low | Release checker rejected current release | Hardcoded older build | Read/validate manifest version | Fixed; local cases and retained read-only release check |
| AUD-013 | High | 14 characters moved without locomotion | Home assets lacked weighted limb/wheel rigs and Walk clips | Separate gameplay variants, compatible rigs/clips, distance-driven cadence | Fixed; packaged browser and all18 native device contexts pass |
| AUD-014 | Medium | Extreme initial animation speed | Spawn/teleport left previous animation position at zero | Reset animation basis | Fixed; regression and real runtime pass |
| AUD-015 | Low | Emulator cleanup could target unrelated process | Port ownership alone used | Verify Java/emulator/project identity | Fixed; ownership and real rules tests |
| CHAR-001 | High | Andres selection became Rizal in gameplay | Separate Home preference and canonical selection; four-ID lookup | Canonical persisted state, valid legacy migration, 18-ID model/marker routing | All18 mappings and native contexts pass; actual Home Use → Andres gameplay path verified |
| REG-001 | High candidate regression | New models missing from built bundle | Explicit Flutter asset declarations omitted | Declare all 14 variants; test actual rootBundle loads | Rejected intermediate build; final built models load and match source |
| REG-002 | Medium candidate regression | New exports flattened Greeting | Mixed Euler/quaternion animation modes | Preserve quaternion rotation throughout export | 4 pass/14 fail before; 18/18 pass after, actual deformation verified |

REG-001/002 were introduced and caught during this fix, not represented as pre-existing application defects. Wheelchair weights were also refined after visual rejection of chair deformation. No speculative transaction rewrite was applied to Firebase.

## 4. Test execution summary

| Category | Planned | Passed | Failed | Blocked | Not run |
|---|---:|---:|---:|---:|---:|
| flutter test packages/edulearn_backend | 4 | 4 | 0 | 0 | 0 |
| flutter test packages/edulearn_core | 36 | 36 | 0 | 0 | 0 |
| flutter test packages/edulearn_ui | 3 | 3 | 0 | 0 | 0 |
| flutter test apps/admin_web | 10 | 10 | 0 | 0 | 0 |
| flutter test apps/teacher_web | 29 | 29 | 0 | 0 | 0 |
| flutter test apps/student_app | 107 | 107 | 0 | 0 | 0 |
| student web logic tests | 36 | 36 | 0 | 0 | 0 |
| supabase backend | 56 | 56 | 0 | 0 | 0 |
| teacher-portal functions | 7 | 7 | 0 | 0 | 0 |
| edulearn functions | 29 | 29 | 0 | 0 | 0 |
| Firebase dependency compatibility | 3 | 3 | 0 | 0 | 0 |
| release manifest validation | 2 | 2 | 0 | 0 | 0 |
| firestore rules | 11 | 11 | 0 | 0 | 0 |
| **Fresh automated total** | **333** | **333** | **0** | **0** | **0** |
| Fresh Node22 Firebase integration | 10 | 10 | 0 | 0 | 0 |
| Separate acceptance workflow ledger (fresh + retained) | 29 | 24 | 0 | 0 | 5 |

The first Pub/Sub launch was blocked by an existing emulator on port8085. Its failed launch log is retained; the final compatibility run uses an isolated free port18085 and leaves the existing process alone. The web build also emitted a nonfatal Cupertino font-family warning; no direct CupertinoIcons references were found in student/shared source and the inspected pages remained usable. Neither warning is hidden or counted as a passing scenario.

Named runner cases are counted once; targeted reruns and multiple assertions do not inflate totals. Browser/hosted/recovery workflows have their own acceptance ledger. Static/build/audit checks are separate commands rather than unit cases. The default dependency compatibility run skips Pub/Sub when no emulator is present; only its real-emulator rerun can close that case.

Fresh non-case checks: inventory, analyzer, student Firebase TypeScript, three Edge Deno type checks, three npm audits, built model identity and secret-key exclusion check. Builds and integration exit codes are recorded in their logs. Prior teacher/admin builds, physical interactions, recovery and hosted negative controls are retained evidence rather than fresh reruns of unchanged code.

The physical follow-up adds25 separately recorded device acceptance cases (18 character contexts and7 workflows); these are not added to the333 named automated cases.

## 5. Detailed test results

The category-by-category plan is `work/final-audit-2026-10-26/test-plan.md`. Integration scenarios are individually recorded in `integration-cases.json`. Machine-readable cases in `work/final-audit-2026-10-26/automated-cases.json` and `acceptance-cases.json` record IDs, components, objective, preconditions, data, steps, expected/actual behavior, status, evidence and defects. Flutter named-case identities come from the earlier machine runner and are reconciled with the fresh suite's total and exit status; they are not presented as a new machine-run capture.

The final browser evidence is in `work/locomotion-release`:

- `all18-model-motion.json`: actual GLTF loads, all 18 Idle/Walk/Greeting clips, changing bones and actual mesh deformation. `locomotion-poses.png` was visually inspected, including Josefa's basket and Mabini's wheelchair.
- `world-acceptance.json`: all 18 matching model paths, Walk/Idle transitions and finite cadence; four real quarter terrains, keyboard movement and idle after release.
- `browser-candidate-manifest.json`: 258 built files, 613,914,349 bytes; source/built model and runtime identities agree. Known privileged staging key is absent from compiled client code. This is not a comprehensive secret scan.
- `browser-acceptance.log`: fresh synthetic enrollment, required-field errors, Andres selection/reload, Profile/Classroom/gameplay and 390×844 viewport, zero captured browser errors.
- `browser-greeting.json`: actual visual Greeting event. Web speech is deliberately excluded; Android speech source matches its original implementation.
- `browser-progression.json`: both first-day discoveries and lesson completion through real UI/staging API, restored after reload. The harness positions the player at activities through a test-only reference to the built world object; keyboard locomotion is tested independently. It does not claim an entirely unassisted full-curriculum journey.
- `cold-restart.json`: fresh-process session/progress restoration results. `fixture-restore.log` records restoration of the original synthetic learner state after testing.

A first connected movement sample failed to observe displacement. The repeat records direction, position and Walk state with a longer sampling interval; the separate four-environment movement suite already passed. The original failure log is retained as `browser-one-direction-before.log`; no product movement code was changed to make the harness pass. No obstacle diagnosis is asserted without proof.

Fresh hosted probe: `work/final-audit-2026-10-26/connected-staging.log` reports all 20 capabilities true: Auth/enrollment, 18 character persistence, server progress and replay, denied direct writes, role/cross-class isolation, revoked sessions, Realtime, private file round trip/outsider denial/invalid PDF rejection, lessons, submissions and grades. Only disposable staging and synthetic actors were used.

Retained recovery: 58 tables, 392 rows, one sequence and 414 effective client permission checks matched after logical PostgreSQL restore; private Storage recovery returned 404 then 200 with identical bytes. Real conflicting writes survived, duplicate replay was idempotent and altered replay returned 409. Exact logs remain in `work/acceptance-2026-10-25`; no fresh disaster rehearsal is implied.

## 6. Code changes

| Files | Reason / traceability |
|---|---|
| `apps/student_app/lib/core/characters.dart` and prior selection/store/Home files in character report | CHAR-001 canonical selection and full roster; AUD-013 separate gameplay variant paths |
| `tools/build-gameplay-locomotion.py` | Reproducible export of 13 leg rigs and Mabini wheel rig; normalized weighted mesh motion, Idle/Walk/Greeting and stride metadata |
| `apps/student_app/assets/models/*_gameplay_v1.glb` (14 files) | Gameplay variants; original Home stage assets preserved |
| `apps/student_app/assets/village/territory_world.mjs` | Distance-driven cadence from model metadata; retain spawn/teleport correction |
| `apps/student_app/pubspec.yaml` | Include all 14 variants in actual Flutter packages |
| `apps/student_app/test/character_locomotion_test.mjs` | All 18 weighted-motion, greeting, metadata and asset structure regressions |
| `apps/student_app/test/character_gameplay_mapping_test.dart` | All 18 persisted choices plus real Flutter rootBundle model loading |
| Audit reports/evidence | Reproducible commands, before/after failures, scope and readiness |

Earlier API, migration, dependency, release and cleanup fixes are itemized in the linked system/acceptance reports. The Android speech file has no diff; temporary browser speech implementations were removed. This audit does not claim ownership of unrelated pre-existing dirty files. No commit or production publication was performed. QA17 was installed and physically verified in the linked follow-up.

## 7. Security findings

Fresh full npm audits for teacher Firebase, student Firebase and Supabase report **zero vulnerabilities at every severity**, including development tooling. The legacy multipart gaxios/UUID path is distinct from CLI, gRPC and Pub/Sub development paths; compatible updates/overrides are tested rather than using `npm audit fix --force`.

Hosted checks enforce teacher/student/admin boundaries, cross-class read/write denial, revoked sessions, private Storage ownership and server-controlled progress. Malformed API containers and nonboolean admin flags are rejected before writes. AUD-011 requires an authorized admin and is not described as unauthenticated escalation.

Inventory private-key-marker and built known-key checks are narrow checks. They do not establish absence of all secrets, audit Git history, or cover Dart/Deno/vendor/artwork advisories. Bearer-based APIs reduce dependence on ambient cookies but do not establish universal CSRF immunity. No production penetration or destructive security test was performed. Aggregate workspace/receipt growth remains a capacity review item, not a reproduced outage.

## 8. Test coverage and gaps

Retained measured student Flutter line coverage: **62.49% (2,715/4,345 instrumented lines)** in `work/system-audit-2026-10-26/student-lcov.info`. It predates the latest asset follow-up and is explicitly retained, not a newly measured final-candidate percentage. No repository-wide, branch, function, native Kotlin, SQL or Three.js coverage percentage is claimed.

All 18 mappings and packaged assets are tested. Chrome receives the full synthetic enrollment/navigation/first-lesson journey and four-quarter locomotion checks; Edge receives session restoration/replay smoke checks. This does not prove every character through every lesson, complete curriculum correctness, full screen-reader accessibility, sustained performance or all browser/device/GPU combinations.

Final QA17 physical acceptance now passes on TECNO Android14, including user-confirmed audible greeting. Broader compatibility, representative capacity/SLO testing, managed infrastructure restoration and immutable remote CI remain gaps; one device is not a full supported-device matrix.

## 9. Remaining issues

1. **MAN-02/MAN-07 are closed for QA17 on TECNO Android14.** The18 character contexts, four environmental settings, greeting/audio, movement, progression/cold restart, upgrade/reinstall and recovery passed. See the device report for synthetic-fixture and question-answering scope.
2. Supported browser/device/OS/GPU matrix and full assistive-technology acceptance are incomplete. A mobile viewport is not a device test.
3. Sustained representative load and agreed latency/error targets are not run. Conflict tests are separate evidence.
4. Logical database/ACL/Storage restoration passed; managed-provider outage/recreation and production rollback are not rehearsed.
5. The tree is not an immutable released candidate. Remote CI and production rollout were not performed. Grade/pilot content limitations remain documented.

No hypothetical vulnerability has been promoted to a confirmed bug. No missing check is silently counted as passed, and broad approval language is not treated as new empirical evidence.

## 10. Deployment readiness

**READY WITH CONDITIONS for controlled staging QA on the tested configuration.** The corrected character mapping and packaged locomotion now pass all18 native contexts, with four quarter worlds, audible greeting, progression/restart and reinstall/recovery verified on TECNO Android14. The device acceptance blocker is closed. QA17 is a staging package; production package/configuration, backend rollout verification and the applicable deployment/operational conditions still need completion before production distribution.

QA artifact: `work/final-audit-2026-10-26/android-qa-v17.apk`; package `ph.edulearn.edulearn.qa`, versionCode17/versionName0.1.0. SHA-256 `b34cf7daffab30c9aa1f8a7213893a52f064f23cff54475f4b562d5678ce4157`. Certificate SHA-256 `4c2f4651178cdf782c0a2dbc8715b782be1ae2dcdc61f9f76577ef93de1120a8`. The release build succeeds, the signature verifies, and all14 new model assets plus the gameplay runtime match source. **Installed and physically tested on TECNO Android14; installed hash matches this artifact.**

Android speech remains unchanged, and no web translation or speech feature is required for this release scope. The next release operation is preparing the production package/configuration and verifying its tested backend deployment; remaining compatibility/operational checks must be applied to the agreed release scope. No claim of a completely bug-free system is made.
