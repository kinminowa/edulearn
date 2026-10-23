# Curriculum engine and Venue A

## Inspection and changes

| Component | Previous behavior | Current behavior |
|---|---|---|
| Architecture | Flutter host, local store, one bundled Three.js runtime | Same Flutter/mobile foundation, with separate curriculum, progression, navigation, controller, world renderer, and transition modules |
| Level system | Two sample levels reused one generic village | One Markahan → five venue definitions → exactly five days each; only Venue A has playable content |
| Quest system | Six independent chests per level | Contextual NPC/object/chest discoveries within each day; complete discoveries and reach that day's destination to progress |
| Character movement | Touch joystick, run, camera, approximate collisions | Controls and original character assets retained; baked surface navigation excludes sea, scenery, NPCs and chests |
| Scene loading | Hard-coded village.glb | Each venue supplies separate model/navigation paths; Venue A uses Level1_Teritoryo_ng_Pilipinas.blend |
| Map/navigation | Dashboard opened the village directly; old forest map inactive | Dashboard → journey map → unlocked day → its 3D venue; five circular nodes ascend bottom-to-top |
| Progress/rewards | Local claims and integer sample level | Stable interaction/day/venue IDs, sequential locks, saved completion and resumable transitions; previous preview rewards retained separately |

## Venue A implementation

1. **Baybaying pamayanan** — fisherman and shoreline treasure; land, water and coastal livelihood.
2. **Tanaw sa kapuluan** — guide and viewpoint treasure; islands and archipelago.
3. **Pulo at katubigan** — the boardwalk and small island; islands, water and connections between communities.
4. **Mapa at teritoryo** — watcher, physical map monument and treasure; land, water, airspace and maps.
5. **Daungan at huling paglalakbay** — trader at the harbor, teacher at the pavilion and final treasure; connections, care for the coast and the importance of territory.

The supplied world has six geographical zones. Harbor and pavilion form one final day, so the venue has exactly five days. It contains 12 interactions, worth 195 XP, 12 coins and five collectibles in total. Questions are sample activities for teacher review. No nationalism, revolution, or Philippine-American War content is mixed into Venue A.

The source Blender file is not modified. Geometry, layout, props and material assignments are exported to `assets/village/venues/a/world.glb`. Named markers guide placement; markers inside scenery are snapped to nearby walkable ground. NPCs, reward chests and day indicators are added by gameplay code. The overview map image is rendered from the supplied environment. The stylized archipelago is an illustration, not an official boundary map.

## Runtime modules

- `lib/features/journey/curriculum.dart`: validates the 5×5 structure and parses venue/day/interaction data; public scene data omits answer keys.
- `lib/features/journey/journey_progress.dart`: pure progression rules, correct-answer claims, locks, day completion, transition recovery and venue availability.
- `lib/core/student_store.dart`: serializes all writes and publishes a proposed state only after persistence succeeds; preserves legacy progress and character selection.
- `lib/features/journey/journey_map.dart`: bottom-to-top day map, venue availability and entering an unlocked day.
- `lib/features/village/village_screen.dart`: Flutter bridge; checks active day and interaction/destination proximity, validates answers through the store and persists arrivals.
- `assets/village/navigation.mjs`: surface queries, scenery/interaction obstacles, gated movement and connected-ground routes.
- `assets/village/touch_controller.mjs`: walking/running, keyboard alternative, camera rotation and input reset.
- `assets/village/territory_world.mjs`: supplied scene, existing selectable character GLBs, NPCs, objects, chest effects and following camera.
- `assets/village/journey_transition.mjs`: celebration jump and visible travel along a valid route, ending with a single arrival event.
- `assets/village/game.mjs`: question UI and orchestration of these components.

The existing native WebView/bundled-asset server and web iframe are retained. The `village` folder/class names remain for compatibility; the active experience is now curriculum-driven.

## Transaction and transition behavior

A correct answer is saved before its reward appears. Wrong answers grant nothing. Replays cannot duplicate a claim. Completing all interactions does not skip the destination: the player must reach its physical position. Closing the final successful question at that destination starts completion automatically; otherwise the nearby Finish Day prompt is available.

Completion saves `{from,to}` before the cinematic begins. Input is locked while the character celebrates and travels; the camera follows and the next node is highlighted. Arrival is saved before control returns. Leaving during travel resumes the saved transition on the next visit. A failed arrival save exposes a retry without awarding rewards again. Within-day position is not continuously saved; reopening an ordinary day starts at its entry point.

Day frontiers prevent entering future areas before their prerequisites are complete. Already unlocked areas remain accessible for exploration. A completed venue unlocks the next venue. Travel between different venues is initiated from the journey map and loads that venue's own environment, rather than animating between unrelated scene coordinates.

## Extending content

The student quest screen restores the original full-screen forest trail with ten weekday nodes. The first five map to Venue A and the second five to Venue B, using curriculum locks and the 3D world entry flow. The 25-day data model remains intact; when enabling Venues C–E, extend the forest trail beyond its current ten visible nodes. The previous venue-tab overview is no longer the active screen.

Edit `assets/village/curriculum.json`. Each venue has its own `environment` paths, `playable` flag and five days. Each day defines an objective, entry/destination positions, frontier and reusable interactions. Each interaction defines a unique ID, kind (`npc`, `object`, `chest`), position/radius, context, question/answers, correct index, explanation and grants.

Venues B–E currently have their specified titles and five placeholder day definitions each. They have no reused Venue A scene or unrelated filler questions. Venue B becomes visibly unlocked after Venue A; its world remains unavailable until its own asset/content are supplied. To enable a new venue, supply a distinct scene/navigation bundle, fill its five day definitions, include its asset directory in `pubspec.yaml` and set `playable: true`. The renderer and progression engine do not need a rewrite. Bundled data changes still require an app rebuild/redeployment; a future remote content repository can construct the same `Curriculum` model from downloaded JSON.

Use stable IDs. Do not reuse claimed IDs for unrelated rewards. Reward totals are currently derived from the current catalog; changing grant amounts retrospectively changes displayed balances. Content versioning and an authoritative reward ledger belong in the later school backend.

## Re-exporting the world

From the project folder, run Blender in background mode with the source file and `--python tools/export_territory.py`. This exports the scene, bakes navigation and renders the map preview without saving changes to the source `.blend`. The exporter is specific to Venue A's named meshes; other worlds should provide their own baked navigation using the same grid schema. Run the navigation tests after changing geometry or reward positions.

## Content references

Elementary geography and territory terminology were checked against the [DepEd Araling Panlipunan curriculum](https://www.deped.gov.ph/wp-content/uploads/ARALING-PANLIPUNAN-GRADES-4-7.pdf) and [1987 Constitution, Article I](https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/3/353). No exact maritime limits or disputed-boundary assessments are taught by the stylized world.

## Validation and limits

Run `flutter analyze`, `flutter test`, `node test/journey_navigation_test.mjs`, and `flutter build web --no-wasm-dry-run`. Automated checks cover sequential locks, rewards, failed writes, replay safety, old-progress preservation, transition recovery, future separate-world venue support, reachable interactions, sea exclusion and continuous transition movement.

The client bridge and local save data are preview state, not tamper-proof assessment results. Firebase remains optional and unconnected; updated preview rules are not deployed. Native Android packaging/device validation remains blocked by the previously documented Java file-access restriction in this execution environment. Browser checks are not a substitute for device performance and WebView testing.
