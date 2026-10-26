Latest follow-up: [QA17 physical Android acceptance](2026-10-26-android-device-acceptance.md) passed; statements below about device deferral describe the earlier browser-only snapshot.

# EduLearn character locomotion and browser acceptance

## Decision and scope

The user's requested work is to fix the 14 characters' missing locomotion and use a browser for visual/gameplay checks for now. **Status: all 18 packaged characters and the scoped browser journeys pass.** On the user's correction, the browser speech addition was removed and the working Android speech implementation restored exactly. The final consolidated decision is in the [final system audit](2026-10-26-final-system-audit.md); full Android production acceptance remains open.

The user explicitly deferred physical-device execution in favor of browser verification. Android installation, APK upgrades, native speech and device-specific behavior cannot be established by browser results. QA17 has been freshly built, signature-verified, and checked for matching bundled assets. The prior broad audit's capacity, managed-service recovery and immutable remote-CI gaps also do not become passing checks through approval language.

## Changes

- Added 13 standing-character gameplay rigs with weighted leg motion and a wheelchair rolling rig for Apolinario Mabini. The original art and Home stage/greeting assets remain the sources. Gameplay uses separate `assets/models/*_gameplay_v1.glb` files.
- Preserved Idle, Walk and Greeting clips. The runtime drives movement cadence from actual distance and the asset's stride or wheel circumference, then returns to Idle when movement stops.
- Updated the canonical character asset mapping for all 14 expanded-roster characters. The four original character models retain their existing paths.
- Android speech remains unchanged. A browser speech experiment was removed at the user's request; its logs are historical implementation evidence only.
- Added regression checks for all18 assets: both movement bones must have real vertex weights and changing animation tracks; Greeting must retain real rotation; weights must normalize; gameplay variants must exclude stage meshes and include movement-distance metadata.

Authoring is reproducible using `tools/build-gameplay-locomotion.py` with Blender5.2.2. It writes gameplay variants and leaves source GLBs untouched. The 14 outputs total approximately18MB; exact sizes/hashes are in the evidence.

## Verification

Evidence directory: `work/locomotion-release`.

| Check | Result and evidence |
|---|---|
| Student Flutter suite | **107/107 pass**; student-tests.log |
| Student JavaScript suite | **36/36 pass**, including18 character asset cases; student-js-final.log |
| Analyzer | No issues; ../final-audit-2026-10-26/verify-logs/verify-flutter-analyze.log |
| Web release build | Successful default CanvasKit release; ../final-audit-2026-10-26/student-web-build.log |
| All18 model deformation | Actual Chrome GLTF loads; changing bones deform mesh vertices; all18-model-motion.json |
| All18 gameplay motion | Actual TerritoryWorld switches Walk/Idle, finite distance-driven cadence, matching models; world-acceptance.json |
| Four quarter environments | Actual terrain/navigation loaded; keyboard movement and release-to-idle pass; world-acceptance.json and quarter screenshots |
| Browser greeting | Visual Greeting clip verified in the final build; browser-greeting.json explicitly excludes audio at the user’s request |
| Connected UI journey | Required fields, fresh synthetic enrollment, Andres selection/reload, Profile/Classroom/gameplay and390×844 viewport; browser-acceptance.log |
| Lesson and saved progress | Both first-lesson discoveries and completion committed through real UI/staging API, then restored on reload; browser-progression.json |
| Cold process/session recovery | New Chrome155.0.8059.85 and Edge155.0.4283.62 processes restore session, Andres and completed lesson/discoveries; cold-restart.json |
| Staging fixture cleanup | Original synthetic Browser learner progress restored after checks; fixture-restore.log |
| Built-asset identity | Pass: 258 built files hashed; all14 variants and runtime match source; browser-candidate-manifest.json |

The browser progression harness uses a test-only reference to the world object to place the learner at activities. Actual keyboard movement is independently tested. Answers and completion use the real UI and staging API; no direct progress RPC substitutes for those interactions. Tests prepare a known first-lesson fixture and preserve/restore its previous state. These are disposable staging actors, never production learners.

Chrome received connected journey and all-quarter motion checks. Edge received cold-session recovery and replay/gameplay smoke verification; that is not full Edge feature parity acceptance. A mobile viewport is not a physical Android test. The user confirmed Android speech already works; web speech is outside scope.

## Findings corrected during implementation

Visual review rejected the first wheelchair weighting because it pulled part of the chair frame into the rotation. Narrower wheel-plane/radius weights preserve the chair. Josefa's lower-limb blend was constrained to keep her basket stationary.

An additional regression caught the exporter flattening Greeting clips after mixing quaternion and Euler rotation modes: **4 pass/14 fail before**, **18/18 pass after** retaining quaternion animation consistently. The rejected outputs were replaced before accepting the candidate. See greeting-before.log and greeting-after.log.

The packaged-build check also caught missing declarations for the14 new GLBs in Flutter's explicit asset list. The pubspec now includes each variant, and the existing18 character selection/persistence tests load the models through Flutter's actual asset bundle as well as checking their source paths. Final model verification serves built files only; it does not substitute development assets.

Harness corrections are retained separately: the introduction drawer is different from the 3D focus view; Flutter semantics intercept ordinary model-viewer locator clicks; a completed lesson correctly changes its action from Continue to Replay. The tests now use the actual focus gesture and completed-state label. One suite invocation from the repository root failed a cwd-relative fixture lookup; the documented student-app invocation passed36/36. A cold-restart harness also initially read an unbound gameplay global before frame initialization; waiting on window.eduVillage corrected that test race. These are not reported as product defects.

## Release limitations and next acceptance gate

**AUD-013 and CHAR-001 pass all18 mapping/model and packaged browser checks.** Final-build gameplay, visual greeting, progression and Chrome/Edge restart evidence was rerun after the speech experiment was removed.

QA17 contains the new assets, is signed, and matches the source hashes. It has not been installed or physically tested. QA16 is an older artifact and must not be represented as this candidate. No production deployment, production data mutation, or unrequested source commit was performed.

Browser checks serve as QA evidence for the Android-targeted application; no web speech/translation release is proposed. Full production readiness still requires final supported-device acceptance  an agreed workload/capacity criterion, completion or explicit acceptance of managed-infrastructure recovery gaps, and verification of the exact approved deployment candidate. The requested full audit reran local backend/rules/security checks and staging workflows; integration results and retained recovery evidence are distinguished in the final system audit.

Related reports: [system audit](2026-10-26-system-audit.md), [character mapping](2026-10-26-character-selection.md), [backend and recovery follow-up](2026-10-25-acceptance-followup.md).
