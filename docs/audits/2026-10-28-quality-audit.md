# EduLearn quality audit — 28 October 2026

Follow-up to the [26 October final system audit](2026-10-26-final-system-audit.md). That audit's defect register (AUD-001 … AUD-015, CHAR-001, REG-001/002), dependency audits and hosted access-control checks stand; this round did not repeat them. It targeted the gaps that audit left open and everything changed since: 3D performance, the follow camera and walkable areas, the teacher-portal restyle and new pages, and the web portals' load performance, layout and accessibility.

This is an engineering assessment, not ISO certification or a WCAG conformance claim.

## 1. Executive summary

- **Student app:** walking in the 3D quarter worlds went from ~23 fps with frequent 50+ ms stalls (Q1) to 49–66 fps across Q1–Q4 on a TECNO KL5; idle Home CPU dropped from 185% to 50%. The camera no longer sits inside roofs or rock, and the player can no longer walk into walls or off ledges. A regression from the memory-saving change (Home blanking behind dialogs and sheets) was found and fixed.
- **Web portals:** a WebAssembly build cut the teacher login's main-thread blocking from 4.1 s to 1.8 s on a simulated phone. Layout failures on 320 px phones and with 200% text, and one contrast failure, were fixed in the connected teacher pages. Keyboard reachability passed on every testable page.
- **Remaining risks:** pinch-zoom is disabled by Flutter's web engine (WCAG 1.4.4); the portal shell and Stream page, signed-in browser journeys and screen-reader walkthroughs were not tested (no local Supabase stack); results come from one Android device.
- **Recommendation:** READY WITH CONDITIONS (section 13).

## 2. Scope and inventory

Flutter 3.41.6 / Dart 3.11; Node 22. Student app (`apps/student_app`, Android first, Three.js 3D worlds in a WebView), teacher and admin web portals (`apps/teacher_web`, `apps/admin_web`, Flutter web), shared packages (`edulearn_ui`, `edulearn_core`, `edulearn_backend`). Active backend: Supabase (Auth, Postgres, Storage, Realtime, three Edge Functions); legacy Firebase backend retained. Hosting: Firebase Hosting `edulearn-students-6f82` (static). CI: GitHub Actions `checks` and `integration`.

**Testing tools:** `flutter test`/`analyze`, `node --test`, Lighthouse 12.6.1, Chrome DevTools Protocol, `adb` (`dumpsys gfxinfo`, `SurfaceFlinger --latency`, `top`) on a TECNO KL5 (Android 14, 90 Hz).

**Not available:** Docker (so no local Supabase stack), a staging Supabase project, and authorization for any production sign-in or write. Live testing was limited to public page loads and the project's read-only release checker.

## 3. Defect register

| ID | Severity | Component | Problem | Root cause | Fix | Retest |
|---|---|---|---|---|---|---|
| AUD2-01 | High | 3D quarter worlds | Walking at ~23 fps with frequent 50–100 ms stalls | GPU overran 60 fps targets; WebGL frames copied through a Flutter texture | 30 fps cap on touch devices, adaptive resolution, hybrid-composition WebViews, decimated worlds (#1) | Q1–Q4 49–66 fps, ≤1 stall >50 ms per sample |
| AUD2-02 | Medium | Student Home | 185% CPU while idle | model-viewer redraws at 90 Hz | Cap its frames at 30 fps (#1) | 50% CPU; animation intact |
| AUD2-03 | Medium | Follow camera | Camera inside roofs or rock; player hidden | Merged quarter meshes have no named occluders to fade | Occupancy grid built in a worker; tilt before pulling in; never stop inside a surface (#1, #2) | Q2 roof spot shows player; camera-inside rate 2.4% → 0.7% |
| AUD2-04 | Medium | Walkable areas | Player could stand inside walls/rock or over nothing (13% of Q2 cells) | Navigation baked from separate walkable meshes | Trim tool removes such cells, keeps lesson paths, never disconnects areas (#2) | All Grade 4–6 lessons reachable; on-device playtest |
| AUD2-05 | Medium | Student Home / dashboard | Screen blanked behind dialogs and sheets; companion reloaded | Memory-saving check treated any covering route as hiding Home | Release only when a full-screen page covers it (#3) | Widget tests; on-device |
| AUD2-06 | Medium | Teacher/admin portals | 2–4 s main-thread blocking at startup on phones | JavaScript build compile and start-up cost | `--wasm` portal builds (#3) | TBT 4.1 → 1.8 s; first frame 6.7 → 4.6 s (local) |
| AUD2-07 | Medium | Connected teacher pages | Overflow at 320 px (Analytics) and at 200% text (Classes, Calendar, Gradebook, Analytics) | Fixed rows without narrow layouts; fixed header height | Stack or wrap when narrow for the text size; scaled header (#4) | 88-case sweep: 7 failures → 0 |
| AUD2-08 | Low | Connected teacher pages | Gradebook scores on pale red at 4.33:1 | Theme red too light for `redSoft` | `AppColors.red` B3342E (#4) | 4.99:1; guideline passes |
| AUD2-09 | Low | Teacher theme | Amber warning text at 4.03:1 | Theme amber too light | Darkened to 8A5A00 on `teacher-portal-pages` (by the teacher-portal work) | 5.27:1 (computed) |
| AUD2-10 | Low | Hosted entry page | `/favicon.ico` 404 on every visit | No icon declared | Icon link in the staged page (#3) | Verifiable after next deploy |
| AUD2-11 | Low | Release checker | Would not scan `main.dart.wasm` for leaked keys or wrong backend | Checker predates wasm builds | Scan wasm when present, detected by magic bytes (#3) | Wasm build with production-shaped defines; live read-only run passes |
| AUD2-12 | Medium (WCAG 1.4.4) | Teacher/admin portals | Pinch-zoom disabled on phones | Flutter's web engine injects `user-scalable=no` | **Open**: needs a workaround or Flutter change | — |
| AUD2-13 | Info | Teacher/admin portals | `Intl.v8BreakIterator` deprecation warning | Inside Flutter's web engine | **Open**: Flutter upgrade | — |

#N refers to GitHub pull requests: #1 merged; #2, #3 and #4 open at the time of writing.

## 4. Test execution summary

| Category | Executed | Result |
|---|---|---|
| Static analysis | `flutter analyze` on all changed packages | No issues |
| Student app unit/widget | 117 + 2 new route-cover tests | Pass |
| Student JS (3D/navigation) | 47 (incl. 10 new camera/occupancy) | Pass |
| Teacher portal widget | 136 (incl. 88-case layout/a11y sweep) | Pass |
| Admin portal / `edulearn_ui` | 10 / 3 | Pass |
| GitHub CI (`checks` + `integration`) | PRs #1, #2, #3 | Pass; #4 pending at writing |
| Device performance | SurfaceFlinger frame timing, Q1–Q4 and journey map; idle CPU | See section 8 |
| Device playtest | Scripted walk + camera sweep, Q1–Q4 (17 shots each) | Pass, Q2 gorge noted |
| Live public pages | Lighthouse (3 pages × mobile/desktop); read-only release checker | Recorded; checker passes |
| Keyboard reachability | 8 teacher pages: Tab stops vs tappable controls | Pass |
| Signed-in browser journeys, screen reader, load testing | — | **Not run**: no backend environment or tooling |

## 5. ISO/IEC 25010:2023 assessment

| Characteristic | Criteria used | Evidence | Status |
|---|---|---|---|
| Functional suitability | Lessons reachable after navigation changes; existing suites pass | All Grade 4–6 routes, entries, clues checked; suites green | PASS (changed scope) |
| Performance efficiency | Steady ≥30 fps walking without >50 ms stalls; idle CPU reduced; portal start-up blocking reduced | Section 8 | PASS (device) / PARTIAL (portals: lab only) |
| Compatibility | Wasm build renders like JS; JS fallback retained | Teacher/admin login renders identical, no console errors | PARTIAL (Chrome only) |
| Interaction capability | No overflow 320–1920 px and at 200% text; contrast ≥4.5:1; keyboard reachable | Sweep and probe pass; pinch-zoom open | PARTIAL |
| Reliability | No new failures in regression suites; camera grid failure is harmless | Suites green; worker failure falls back to old camera | PASS (scope) |
| Security | No secrets in client builds, including wasm | Release checker extended and passing | PASS (narrow check) |
| Maintainability | Tests for new behavior; repeatable navigation tool | New tests and `trim_quarter_navigation.mjs` with built-in checks | PASS |
| Flexibility | Wasm opt-in with automatic JS fallback | Documented in release guide | PASS |
| Safety | No harmful outcomes from navigation trim (stranding, lost lessons) | Connectivity preserved; lessons verified | PASS |

## 6. UI/UX and responsive design

Tested widths for the connected teacher pages: 320, 375, 390, 768, 1024, 1280, 1440 and 1920 px, plus 200% text at 390 and 1280 px. On the student app, the Home grade sheet, confirmation dialog and dashboard were checked on the device. Nothing changes at normal text size on tablet or desktop widths.

## 7. Accessibility

Flutter guideline checks (text contrast, labeled controls) pass on all eight testable teacher pages. Android's 48 px tap-size guideline is not met by the read-only class code (exempt under WCAG 2.5.8: its copy button is a full-size equivalent) and Copy CSV (40 px, meets WCAG's 24 px). Keyboard: every control is a Tab stop. Unresolved: pinch-zoom (AUD2-12); screen-reader walkthroughs and the portal shell were not tested.

## 8. Performance results

| Measurement | Before | After | Conditions |
|---|---|---|---|
| Q1 walking | ~23 fps, 37–43 frames >50 ms / 4.4 s | ~50 fps, 0–1 | TECNO KL5, SurfaceFlinger presented frames |
| Q2 / Q3 / Q4 walking | — | 49–53 / 56–61 / 59–66 fps | same |
| Journey map rotation | 31–35 fps | 77–86 fps | same |
| Home idle CPU (app / compositor) | 185% / 59% | 50% / 19% | `top`, 4 samples |
| Q1 load time | 3.5 s | 3.5 s (grid built in a worker; on the main thread it added 1.1 s) | screenshot polling |
| Teacher login TBT | 4,138 ms | 1,763 ms (wasm) | Lighthouse mobile, local gzip, median of 3 |
| Teacher login first frame | 6.7 s | 4.6 s (wasm) | Chrome 4× CPU slowdown, median of 3 |
| Live teacher / admin login (mobile) | Performance 64 / 69, a11y 92 | Wasm not yet deployed | Lighthouse, public pages |

LCP is not reported for the portals: Flutter paints into a canvas, so Lighthouse's LCP reflects the loading splash. No field (real-user) data was available.

## 9. Security

The release checker now also scans `main.dart.wasm` for service keys and service-role tokens and confirms the production backend. No new vulnerabilities were found or tested for beyond that. Cross-origin isolation headers were deliberately not added because they would break the Google sign-in popup.

## 10. Code changes

- PR #1 (merged): 3D performance — frame caps, adaptive resolution, hybrid-composition WebViews, decimated worlds, model-viewer frame cap.
- PR #2: `camera_clearance.mjs`, its worker, camera angle search in `territory_world.mjs`, `tools/trim_quarter_navigation.mjs`, trimmed `q*_gameplay_setting.navigation.json`.
- PR #3: `lib/core/route_cover.dart` and its use on Home and the dashboard; `--wasm` portal builds in the release guide; wasm scanning in `tools/check-connected-release.mjs`; entry-page icon; this report.
- PR #4 (into `teacher-portal-pages`): responsive fixes in `portal_pages.dart` and `portal_widgets.dart`, darker `AppColors.red`, `portal_audit_test.dart`.

## 11. Remaining issues and blockers

1. Pinch-zoom disabled on the portals (AUD2-12).
2. Signed-in browser journeys, the portal shell and the Stream page: need Docker or a disposable staging Supabase project.
3. Screen-reader walkthroughs and a broader browser/device matrix.
4. Seven Q2 Grade 6 lesson points sit ~0.5 m inside an object; kept so lessons still work.
5. Wasm portals, the icon fix and the release-checker change take effect only at the next deploy.

## 12. Deployment status

Committed and pushed to GitHub; PR #1 merged to `main`. Nothing from PRs #2–#4 is deployed. The live teacher portal was last deployed separately from `teacher-portal-pages` (`b570dff`). No production sign-in, data change or deploy was made by this audit.

## 13. Readiness recommendation

**READY WITH CONDITIONS.** The student-app changes are verified on device and by CI. The portal changes are verified at widget and lab level. Conditions: merge #2–#4 after their CI passes; deploy the portals with `--wasm` and run the release checker; run a signed-in browser smoke test of the teacher and admin portals on a staging or production synthetic account; decide on a pinch-zoom workaround.
