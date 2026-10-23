# Classroom and profile revision — 22 October 2026

Profile visual follow-up: the profile now uses the existing forest green, mint, cream and gold palette, a portrait of the selected character, an adventure progress card, colorful progress tiles and a learner passport. The progress animation respects reduced-motion settings; the stats switch to one column on narrow screens or large text. Profile/classroom navigation tests passed after the visual revision.

## Design basis

Google's official [student guide](https://support.google.com/edu/classroom/answer/9582544) and [teacher guide](https://support.google.com/edu/classroom/answer/9582854) distinguish Stream, Classwork and People. EduLearn uses this navigation model with its own green visual design and existing class enrollment. This is not a Google Classroom account integration.

Claude Code provided an independent critique before implementation. Its actual response is preserved in [claude-classroom-design-review.md](claude-classroom-design-review.md). The implementation follows its recommendations on explicit timed-quiz starts, private student details, device-local drafts, and avoiding accidental account switching. The existing StudentStore is backed by authoritative server progress in connected mode; profile totals use that state.

## Working student features

- Clickable profile on the home screen, quest dashboard and classroom. Shows roster name, student number, class, learning character and saved progress. Student number can be copied. Official identity is read-only.
- Stream: class banner, upcoming work, teacher announcements (including pinned and published all-class posts), published material and assignment cards. Pull to refresh, explicit refresh, and 30-second refresh while classroom is visible. An error keeps already loaded data visible for retry.
- Classwork: title search, teacher topics, status filters and materials. Assignment details show instructions, due date, points, submission state and returned feedback. PDF/TXT materials use the existing lesson reader.
- Quiz / Friday Boss / text activity: explicit opening, timed start confirmation, server-based countdown, server grading, turn-in confirmation and idempotent saved submissions. Answers restore from a local draft on the same device/account/attempt. Drafts are not cloud-synced.
- People: teacher and the student's own enrollment. Other pupils' private roster details are not exposed.
- Existing game learning guide and Gabay remain accessible from Classwork. Preview mode still works without Firebase.
- Account switching now asks for confirmation and explains that a fresh teacher code may be needed to return.

## Teacher alignment

The teacher website continues to own announcements, Classwork, topics, due dates, publication and submissions. No parallel Android-only assignment collection was introduced. Student submissions use the same roster IDs and documents that populate teacher Submissions and Gradebook. Draft teacher scores stay private; returned scores and feedback become visible to the student.

The teacher Student App page now explains this mapping and links directly to Stream, Classwork and Submissions for the selected class. The existing Classwork manuscript adapter remains in use; whole-class PDF/TXT lessons sync on save, with a retry from Student App.

Synthetic demo content: a welcome announcement, a two-question practice quiz, a written practice activity, and the previously uploaded sample manuscript. These are local test materials, not approved school curriculum.

## Validation

- 37 student Flutter tests and 28 teacher Flutter tests passed from their respective package directories.
- 9 student backend unit tests passed.
- Two backend integration workflows passed: classroom publication/visibility/targeting/timer/privacy/teacher feedback, and the existing full admin–teacher–student workflow.
- Analysis found no errors or warnings in the student changes; existing style/deprecation informational notices remain. Build/device results are recorded separately after installation.
- An initial combined Flutter test invocation from the repository root failed because app-relative assets were resolved from the wrong directory; the corrected per-app runs above passed.
- Updated USB Android APK built and installed successfully on the connected TECNO KL5 with `adb install -r`; app launch returned `Status: ok`. App data was preserved. The phone was locked during attempted screen verification; the owner chose to check the screens themselves. No completed on-phone visual walkthrough is claimed.
- Teacher and student web builds passed. Local admin, teacher and student HTTP endpoints returned 200 with their Flutter bootstrap present. This is an HTTP/build check, not a browser walkthrough.
- Teacher analysis retains two existing sealed-class test-double warnings in `student_app_test.dart`; its 28 tests and web build passed.

## Limits

This revision supports the existing quiz, Friday Boss, text-response and PDF/TXT material workflows. Android file/photo submissions, unsubmit/retake, class comments, multi-class enrollment and Google Drive integration are not implemented. The teacher page states the supported Android modes. A complete Google Classroom feature clone is not claimed.

The overview currently loads up to 100 published classwork items/materials and 100 topics; pagination is future work. Announcement attachments are not rendered in the Android stream. On-device drafts require the same app data and identity; reinstalling or switching anonymous accounts may require a new teacher-issued join code. The local test APK still requires the laptop backend and USB forwarding. This is not a production deployment.
