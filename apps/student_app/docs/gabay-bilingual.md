# Filipino and Mandarin Gabay

Gabay Home and gameplay share the same selected language preference (`gabay_language`). The choices are Filipino, Simplified Chinese and Traditional Chinese. The two Chinese scripts use Mandarin speech, with an available CN/TW offline Android voice selected where possible. An unavailable voice is reported without substituting English audio.

The 160 existing lessons have authored Chinese learning explanations: 120 Grade 6 lessons and 20 starter lessons each in Grades 4 and 5. These are concise learning supports, not complete translations of every reading, assessment or teacher manuscript. Both scripts and all historical explanations await human teacher/language review. The original Filipino evidence remains accessible.

`assets/village/gabay_translations.json` stores the exact source reading with each explanation. If pinned teacher evidence changes, the old Chinese explanation and narration are withheld. Updated teacher materials require a new translation and review. No student or teacher manuscript is silently sent to a translation service.

The small companion animates from actual playback state and honors reduced-motion settings. Existing game characters and quarter maps are unchanged. Word help can read Filipino and Mandarin through installed offline device voices; the original credited Pilipinas recording remains available.

## Recordings and VoiceStudio

VoiceStudio is a separate desktop authoring tool. Its models, application code and API credentials are not included in EduLearn. The Flutter player checks `assets/audio/gabay/narrations.json` for an exact text-and-locale match, plays a matching recording offline, and otherwise uses an installed device voice. A mismatched recording is never reused for changed text. Playback stops on navigation, language changes and app pause.

Run `python tools/generate_gabay_narration.py --limit 1 --voice demo0001` from student_app while the local VoiceStudio backend is ready. The script checks the API contract, generates Filipino and Mandarin lesson narration, probes WAV output, records provenance and writes the manifest after each successful clip. Use `--limit 0` only for an intentional full batch. Rebuild the APK after adding recordings. CLI model IDs must be discovered from the running backend; demo0001 was discovered as the bundled original demo voice on this installation.

The local OmniVoice model was explicitly approved for a noncommercial prototype. Its weight/component terms are separate from VoiceStudio's AGPL application license. Prototype audio is not represented as commercially cleared for Google Play. A production voice/model and the translation/pronunciation review remain release work. No paid API or live Firebase deployment was introduced.

## Local tool environment

VoiceStudio Electron 0.5.6 was installed from the verified official Windows release. Its CPU environment is isolated under outputs/voice-studio/runtime; the current official CPU dependency graph was used because the release's default graph selects CUDA. The desktop launcher in outputs/voice-studio/Start-VoiceStudio-Gabay.ps1 points the supervisor at this environment, local data and model cache. It does not change global PATH or API keys. The app's first-run analytics choice is left to the user.

Android installation and audible verification require a connected, unlocked device. The development APK still uses the project's local Firebase configuration for login. A signed production AAB and production backend configuration are separate from this debug installer.


## Verified prototype result

The model download completed. A short Filipino sample using the discovered bundled demo voice exceeded the backend's 600-second CPU compute limit and returned HTTP 503. No usable VoiceStudio audio was produced; the Mandarin generation was not started after that failure. The abandoned worker and local voice backend were stopped. This APK therefore uses installed device voices, with a validated recording import/playback path ready for future clips. The complete 120-lesson VoiceStudio narration batch has not been rendered.

Validation: 56 full Flutter tests passed, then all 11 targeted tests passed after final audio ownership/recording-player changes. The Android debug build passed and packed assets were compared with source. No Android phone was connected for installation or audible checks.
