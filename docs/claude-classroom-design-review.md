# EduLearn Classroom + Profile: critique and recommendations

The direction is sound. Below are the points where I'd tighten scope or where things are likely to break.

## Profile
- **Stats must come from the server.** Return them from the same callable as everything else. Don't compute them from local game state, or the numbers will drift between devices and reinstalls.
- **Anonymous auth is fragile.** Clearing app data or reinstalling creates a new UID, and the student looks "lost." Show a small line like "Linked to this device," and give the teacher a re-link or recovery flow. Don't put a "Sign out" button in front of a 10-year-old.
- **Keep the character choice separate from official identity.** If changing the character is allowed, put it in its own clearly labeled "Change character" action. Name, number and class stay read-only.

## Classroom structure (copy the model, not the brand)
- Say "Classroom," never "Google Classroom." No Google colors, logos or "Sync with Google" wording.
- **Put lesson manuscripts in Classwork as "Material."** That is where Google puts them. Stream then becomes announcements plus auto cards like "Teacher posted: Fractions Quiz." This avoids merging three feeds in one sorted list, which brings ordering, dedupe and pagination problems.
- **No comments or replies in v1.** Leave the control out completely, since moderation for ages 9–12 is a whole separate project.
- **People:** show the teacher, "You," and "24 classmates" as a count only. Only show a roster if the teacher turns it on, and then only first name + last initial. Never show numbers, characters or scores.

## Backend
- **`getClassroomOverview` (callable).** Returns:
  - `class{name, section, bannerColor, teacherDisplayName}`
  - `announcements[]` (newest 20 plus a cursor)
  - `classwork[]` with `{id, kind: assignment|quiz|material, title, postedAt, dueAt?, points?, timeLimitSec?, status, score?, returnedAt?}`
  - `upcoming[]`, which the server picks
- **`getActivityDetail(id)`.** Returns instructions, the attempt/timer state and the existing submission. Questions do not come back until `begin`.
- **Status is computed on the server using server time:** Assigned, Missing (past due, nothing turned in), Turned in, Late, Graded. Don't trust the device clock.
- **Sanitize explicitly.** No answer keys, teacher email, other students' UIDs or draft text. Firestore rules should deny direct client reads on classwork, submissions and announcements. Test those rules in the emulator.
- **Decide the policies up front.** Is late turn-in allowed? Can a student unsubmit? I'd say no unsubmit in v1, because it conflicts with idempotent graded submissions. Show "Turned in (final)" in the confirmation dialog.
- **Store due dates in UTC and set a class timezone.** Display "Due tomorrow, 3:00 PM" in local time.
- **Pitfall: Cloud Functions deploy requires the paid Blaze plan.** Free Spark plus the Emulator Suite is fine for testing. Use `adb reverse` on the Functions, Firestore and Auth ports, and point the app at the emulator through a build flag. Don't let that flag ship.

## The timed quiz problem
If opening the detail page calls `beginStudentActivity`, then:
- Browsing starts the clock and can burn an attempt.
- Pressing back or a poor network loses time.
- Prefetching or scrolling the list can trigger it.
- A child who peeks at a quiz before class gets "Missing" or a zero.

**Fix:**
- The detail page is read-only before starting. It shows instructions, time limit, attempts and due date.
- An explicit **Start quiz** button opens a confirm dialog: "You'll have 10 minutes. The timer keeps running if you leave."
- `begin` returns the server `startedAt` and `deadline`. The client counts down from those, not from a local start time.
- **Reopening** resumes the attempt with the remaining time from the server. The server auto-closes or grades at deadline plus a short grace period.
- **Untimed assignments** never call `begin` until the first answer or turn-in.

## Drafts
- Store drafts locally, keyed by `uid + activityId`. Label them honestly: "Draft saved on this device."
- A server `saveDraft` can come later. Don't imply cloud save before it exists.
- Clear the draft only after a confirmed submit response. Reuse the same idempotency key on retry.

## Filters and search
- The class is small, so filter on the device over the overview data. Use chips for Type (Assignment/Quiz/Material) and Status (To do/Done/Missing), plus a search box over titles.
- If there's no topic data, don't add a topic filter.

## Teacher announcements publisher
- You need it, or Stream will be empty.
- Keep it simple: title, body, optional link to an existing lesson, edit and delete. No rich text and no scheduling.
- Escape the text on render. Keep it short, kid-readable and plain text only.

## Kid UX
- Tap targets of at least 48dp. Check green-on-cream contrast against WCAG AA.
- Use amber, not red, for "Missing." Keep words short ("Turned in," "Due Friday").
- Show a loading skeleton, an empty state ("No posts yet"), and an offline banner with cached data. Disable Turn in while offline.
- Learning guide vs Classroom: label them clearly ("Adventure lessons" vs "Class lessons") so kids don't look in the wrong place.

## Achievable scope
1. **Phase 1:** profile, overview callable, Classwork tab with filters and detail, the start-quiz flow, turn-in, People (teacher + you + count).
2. **Phase 2:** Stream with announcements and the teacher publisher, plus auto "posted" cards.
3. **Later:** server drafts, opt-in roster, returned-work feedback text.

## Test cases
1. Opening a timed quiz's detail page does not create an attempt. Only Start does.
2. Kill the app mid-quiz and reopen: the remaining time matches the server.
3. Submitting after the deadline is rejected or marked late, according to the policy.
4. Double-tapping Turn in or a network retry produces exactly one submission.
5. Setting the device clock to tomorrow does not change status or due labels.
6. Student A's overview has no data about student B, and a direct Firestore read is denied.
7. The overview response has no answer keys and no teacher email.
8. A teacher posts, edits and deletes an announcement, and Stream reflects each change.
9. An unenrolled or wrong-class UID gets permission-denied, and the app shows a friendly screen.
10. Offline: cached overview shows, Turn in is disabled, and the draft survives.
11. Reinstall: new UID, and the recovery or teacher re-link path works.
12. Material items show no due date or status chip, and open in the existing lesson reader.
13. Filters combined with search return correct results, and the empty-results message shows.
