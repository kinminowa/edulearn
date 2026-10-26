# Character selection follow-up — 26 October 2026

## Cause and correction

Home's picker saved `home.character.<name>` in SharedPreferences and displayed that local choice. Gameplay independently read `StudentStore.characterId`, which could remain Rizal. The UI and the game were therefore using different selection states.

Home now displays the progress store's character and its Use action calls `chooseCharacter`. A valid, unlocked legacy Home preference migrates through that same save path and is removed after migration. Failed saves preserve the previous canonical selection and show an error. Gameplay navigation waits for initialization and avoids launching during a selection save.

The Home roster contains 18 IDs, while the older core and server accepted four. The supported core/server roster now includes all 18, with the original four onboarding choices retained. Existing standalone models remain mapped to their matching IDs. The other 14 reuse their matching Home GLBs; gameplay removes environment/shadow nodes before measuring and displaying the skinned hero. No unrelated hero fallback is used. Marker/profile assets and preview URLs preserve the full matching portrait paths. Android's local gameplay server explicitly permits these 3D assets while continuing to reject unrelated paths and traversal.

## Verification

- All 18 Home Use actions save and restore the same character ID and gameplay model mapping in a widget journey. The final targeted Flutter run passed 35/35 checks.
- Legacy Andres-over-Rizal migration and failed-save behavior are regression tested.
- Each character's gameplay model and marker exists; resolved Android asset paths are permitted.
- The Firebase engine accepts and retains all 18 IDs and rejects unknown IDs. Its complete unit suite passed 29/29, and TypeScript checking passed.
- The grade/catalog integration scenario passed independently under Node 22.23.4, followed by **10/10** complete Firebase integration scenarios with zero failures. No build jobs competed with this final run. Evidence: `work/acceptance-2026-10-25/character-fix-integration-node22.log`. The earlier concurrent-build startup failure remains in its original log; successful emulator shutdown still emits the already documented Java cleanup exception.
- The real Supabase Edge handler regression exercises all 18 selections; the complete Supabase suite passes 30/30.
- A hosted disposable-staging run selected each of the 18 characters and re-read the quest track after each selection, then passed the remaining connected-classroom checks. No production Edge deployment was performed.
- Real external Chrome loaded all 18 mapped GLBs, verified each matching hero mesh, and rendered a review sheet with zero missing assets. The actual production `TerritoryWorld.load` implementation also loaded all 18 successfully, excluded their Home environments and normalized every player to 1.65 units. Evidence: `work/acceptance-2026-10-25/character-model-verification.json`, `gameplay-loader-all-18.json` and `all-18-gameplay-characters.png`.

Android release-mode QA build **0.1.0+15** compiled successfully (365.6 seconds). Its package is `ph.edulearn.edulearn.qa`; signature verification matches the release certificate SHA-256 `4c2f4651178cdf782c0a2dbc8715b782be1ae2dcdc61f9f76577ef93de1120a8`. Artifact: `work/acceptance-2026-10-25/android-character-fix-qa-v15.apk`, SHA-256 `91af381873feef269f56beb45f527fa53746db5071f2095f7e61d6232f0ee2bd`. Physical-device installation/rechecking was explicitly deferred by the user in favor of automated/browser verification after ADB listed no connected device.

The source and staging changes do not update an already installed APK or the production backend. Release rollout must include the updated student API before enabling the expanded roster in deployed clients.

Selection/mapping checks pass within the automated/browser scope requested. Physical walk-cycle acceptance and the remaining full-system audit checks are separate from correct character identity.
