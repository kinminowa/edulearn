# Village exploration

The active flow is Login → Character selection → Home → Quest dashboard → PLAY → 3D village. The former sequential map and matching screens remain as inactive legacy source.

## Preserved assets
`assets/village/village.glb` is exported from the user's `Downloads/Village_Level.blend`, keeping its mesh geometry, transforms, and materials. The source `.blend` is unchanged. Existing landmarks and six discovery anchors are reused. Chests, effects, movement, and collision metadata are gameplay additions. Characters use the existing four `*_lineup2.glb` exports from `Chibi2_All4_Lineup1.blend`.

## Playing
Drag the bottom-left joystick to walk; hold RUN with another finger to run. Drag the world to turn the camera. On desktop use WASD/arrows, Shift to run, and E to interact. Enter a chest's radius to reveal Open. Answer correctly to unlock it, or close the popup and continue exploring. Wrong answers allow retries without granting anything. Six discoveries unlock the next sample learning level, which reuses this same village with new questions. Returning to the village starts at its entrance; collected rewards and the active level persist.

## Reusable data
Edit `assets/village/rewards.json`. Each reward has a unique stable ID, level, world position `{x,z}`, interaction radius, label, question prompt and answer choices, `correctIndex`, and a generic integer `grants` map. Current grants are XP, coins, and collectibles. Additional grant keys can represent item or badge inventory, with corresponding UI added when needed. The level's `required` count controls unlocking. Existing IDs must not be reused for unrelated content because claims persist by ID.

Blender uses Z-up; runtime coordinates are `(Blender x, Blender z, -Blender y)`. Reward positions use the horizontal runtime `x,z`; terrain height is resolved by raycasting. The collision file contains conservative scenery bounds, tree trunks, river limits, and the bridge's oriented crossing. These are a lightweight movement approximation, not a full physics engine. Trees/houses/gazebo fade when they obscure the player. Character gait is basic procedural rig animation; the original models are unchanged.

## Boundaries
- `reward_catalog.dart`: reusable content validation and public question data.
- `student_store.dart`: serialized writes, answer validation, idempotent claims, derived balances and level unlocking. Legacy progress is retained.
- `village_screen.dart`: Flutter host and question/reward bridge.
- `village_surface_mobile.dart`: native Android/iOS WebView with a loopback server serving only bundled village/model assets.
- `village_surface_web.dart`: same local runtime in an iframe for preview.
- `assets/village/game.mjs`: renderer, camera, joystick, animation and question UI.
- `assets/village/logic.mjs`: movement, collisions and proximity, separate from visual assets.

Three.js 0.180.0 is bundled with its MIT license. No CDN is needed by the village at runtime. Native WebView must support WebGL2 and JavaScript modules/import maps. Device compatibility and performance still require native testing.

Progress is local preview data. The client answer validator and bridge are not an authoritative assessment service; a production school backend must validate attempts and issue rewards. Firebase remains optional and unconnected. Questions are sample content for review, not an approved curriculum. One installation currently stores one learner profile.

## Verification
Flutter analyzer and unit tests cover incorrect/correct answers, duplicates, save failure, character persistence, level requirements, restoration, and concurrent writes. A traversal flood-fill verifies all six reward areas are reachable. Browser QA uses real movement inputs and checks proximity, retries, chest unlocking, out-of-order discoveries, level advancement, and persisted state. Native APK/device verification remains blocked by the previously documented Android Java-path sandbox issue.
