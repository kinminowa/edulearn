# Student foundation and future ecosystem

The Firebase backend described in [firebase-backend.md](firebase-backend.md) now supersedes the proposed collection layout and local-only defaults below. Enrollment, teacher summaries and private Manuscript APIs are implemented and emulator-tested; production activation remains pending. The sections below document the original preview foundation.

UI features live in onboarding/, character/, home/ and village/. StudentStore owns progression; ProgressRepository owns persistence. The preview uses one local learner profile per installation. Changing the display name does not create another student account.

The character renderer is isolated from lesson state. It consumes an animation state and a bundled GLB. The exploration feature uses a separate bundled Three.js renderer inside a mobile WebView (iframe in web preview); assessment and profile data remain in the Flutter store. See village-exploration.md.

Suggested production collections:
- users/{uid}: server-controlled roles and school identity, student display preferences.
- classes/{classId}: school and teacher IDs.
- classes/{classId}/members/{uid}: server-validated enrollment.
- learningActivities/{activityId}: versioned teacher-approved content and learning objectives.
- students/{uid}/attempts/{attemptId}: append-only submissions using an idempotency key.
- students/{uid}/progress/{activityId}: server-calculated mastery and unlocked stages.
- students/{uid}/preview/state: current unverified preview data only.

Class codes are invitations, not passwords. Production enrollment should be a rate-limited callable backend operation, bound to an authenticated identity. Students must not grant themselves roles, class memberships, XP or grades. The backend validates attempts and computes rewards. Teacher queries should be restricted to their server-verified class memberships. Admin privileges should be server assigned. The current deny-by-default rules intentionally do not expose these future collections.

Before school use: define account recovery for students, consent/retention requirements, curriculum and accessibility review, attempt validation, offline submission conflict behavior, security-rule emulator tests, and App Check. No production Firebase project is created or modified by this preview.



The current curriculum engine is documented in [curriculum-engine.md](curriculum-engine.md). Markahan, venue, day and interaction IDs are separate from render geometry. Venue A is implemented; B–E have their own unimplemented world slots.
