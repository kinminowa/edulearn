# Updated four-character assets

The four designs from `C:/Users/Quinjoa/Downloads/ edulearn 4 character.blend` now supply the student app's character picker, Home companion/stone platform, dashboard lineup, quest-map markers, gameplay avatar and Gabay language-buddy companion. Existing character IDs (`rizal`, `gabriela`, `andres`, `melchora`) are unchanged, so saved selections and teacher/student records need no migration.

The four figures were separated from the combined source mesh at empty spatial gaps, retaining their UVs and original painted appearance. Each mobile mesh has 24,000 triangles, a deformation skeleton and Idle/Walk/Greeting/PlayfulRun clips. One shared 2048px base-color atlas is exported with KHR_materials_unlit to preserve the illustrated colors under the different quarter lights. The source has no facial rig; these are body/head animations, not phoneme lip-sync.

The Home variants reuse the original two stone meshes. The character is raised 0.091 m to place its feet on top rather than inside the platform. Gameplay uses crossfades between exported Idle and Walk clips, while retaining the existing movement, camera, interaction and save logic. Legacy bone-based movement remains as a fallback for older assets.

New files use `*_updated_v1.glb`, `*_updated_home_v1.glb`, `dashboard_updated_lineup_v1.glb` and `*_updated_v1_marker.png`. Original models, the supplied Blender file, quarter environments, lesson catalog and progress data are preserved. The cleaned Blender project and asset report are under `outputs/character-review/mobile-v1` in the workspace.

Validation: 57 Flutter tests passed, including saved character choice and quarter map layouts. The WebGL smoke test loads all four actual GLBs, checks skinning and all four animation clips, confirms Walk changes bone transforms and verifies Home platform contact. Q1–Q4 gameplay checks passed with the updated avatar, orbit camera, Gabay route and evidence controls. APK packed-asset checks compare the exported binaries and markers against source. Physical Android performance and installation require a connected device.

Reproduction scripts are saved in the workspace's `work` directory: `build_updated_mobile_characters.py`, `finalize_mobile_characters.py`, and `fix_updated_home_platform.py`. Run them with Blender background mode; the supplied source is never saved over. The finalization script creates actual mobile-mesh renders and transparent markers.

The APK includes the existing bilingual Gabay changes. VoiceStudio's CPU model timed out during sample generation, so no VoiceStudio narration clips are represented as complete; installed offline device voices remain the playback fallback.
