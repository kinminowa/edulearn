# Gabay language-support draft

Entry points: Home → Learn Filipino with Gabay; Classroom → expand a lesson → Chinese / English; or the translation icon in a live quest. Discovery cards also offer vocabulary chips. The current quest pauses while Gabay is open and resumes on return. Learning support does not award XP or change progression.

## Included

- Chinese (Simplified and Traditional) and English support for the five playable Venue A lesson objectives.
- 13 Filipino vocabulary entries with Chinese meaning, pinyin and syllable hints. “Baybayin” means coastline here, not the writing system.
- One real bundled pronunciation recording: “Pilipinas”. Listen, slower playback and Stop are connected to the audio player. The selected companion animates only during playback; this is a greeting/body gesture, not lip synchronisation.
- A Google Translate shortcut with Chinese → Filipino or English → Filipino. It opens Google's app or website outside EduLearn, without sending pupil details or text automatically. Availability of microphone input depends on the external app/browser/device. There is no microphone capture or speech grading in EduLearn.
- Bundled Chinese font and audio. The built-in language supports do not call a paid translation, speech or AI API. Initial app installation/update and external Google Translate still need appropriate connectivity.

## Draft limits

Translations are draft learning supports and require teacher review. These are objective explanations and vocabulary, not complete translations of every assessment or teacher manuscript. Only the Pilipinas word has recorded audio; other words explicitly say that a recording is pending. Full lesson narration, additional recordings and accurate character mouth animation are not claimed.

The sample audio is by Mlgc1998 via Lingua Libre / Wikimedia Commons, licensed CC BY-SA 4.0. Attribution, source and license are in assets/audio/gabay/ATTRIBUTION.md and in the in-app Audio credits dialog. The MP3 is unchanged from Wikimedia's transcode. Chinese font license is assets/fonts/NotoSansSC-OFL.txt.

## Checks

The focused Gabay, quest navigation, journey and saved progress suite passes 20 tests. Tests cover script switching, bundled-asset playback commands, slower playback, animation state, explicit missing-audio UI, fixed external Translate URL, current lesson coverage and unchanged progression. Widget audio is substituted; device audio and microphone behavior are separate runtime checks.

Run: flutter test test/gabay_test.dart test/quest_screens_test.dart test/journey_test.dart test/progress_test.dart
