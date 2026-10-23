# ADR 001 — One owner per backend responsibility

- **Status:** Proposed. Needs team agreement on the three open decisions in §4 before any callable is removed.
- **Date:** 2026-10-23
- **Context source:** `AI_REVIEW.md` §2.2, plus a code read of `firebase/functions/src/admin/callables.ts`, `apps/student_app/firebase/functions/src/index.js` and `teacher_bridge.js`, and of every `httpsCallable(...)` call in the three apps.

## 1. Context

Two Cloud Functions codebases are deployed to the same project (see `firebase.json`):

| Codebase | Source | Language | Main job |
|---|---|---|---|
| `teacher-portal` | `firebase/functions` | TypeScript | Admin callables, Firestore triggers, nightly rollup, scheduled posts |
| `edulearn` | `apps/student_app/firebase/functions` | JavaScript | Student enrollment, progress, quests, lessons, grading, guardian reports |

Both were written separately and then merged. Several responsibilities ended up implemented twice. Clients currently call a mix of both.

### Who calls what today

| Concept | `teacher-portal` | `edulearn` | Called by |
|---|---|---|---|
| Create a class | `createClass`, `approveClassRequest`: admin only, reserves a unique `classCodes/{code}`, notifies the teacher | `createLearningClass`: any active teacher, **no class code, no code reservation, no notification** | Admin site → `createClass`. Teacher **Student App** page → `createLearningClass` ("The admin dashboard is not required for this pilot") |
| Teacher accounts | `createTeacherAccount`: Auth user + `role:'teacher'` claim + `teachers/{uid}` + `users/{uid}` in one step | `issueTeacherCode` / `acceptTeacherCode`: invite code; writes `users/{uid}` + `teachers/{uid}` but **no claim** | Admin site → `createTeacherAccount`. **Nothing** calls the invite pair |
| Teacher approval script | — | `scripts/approve-teacher.js` | Manual only |
| First admin | `tools/admin/make_admin.mjs` | `scripts/bootstrap-admin.js` | Manual only; both write the claim + `users/{uid}` + `admins/{uid}` |
| Student roster | (legacy `students/` direct writes, now blocked by rules) | `provisionStudentAccount`, `updateStudentRoster`, `issueStudentCode`, `importClassRoster` | Admin site and teacher site → `edulearn` |
| Class code reset | `regenerateClassCode` | — | Admin and teacher sites |
| Lessons, quests, progress, grading, chapter gates, guardian reports | — | `edulearn` only | Student app, teacher Student App page |
| Triggers, rollup, reminders, messages | `teacher-portal` only | — | — |

### Role model in force

A user's access is decided by **two** records, and the merged rules (`tools/merge-rules.py`) require both:
1. The Auth custom claim `role` (`admin` or `teacher`). It is checked by `isAdmin()` and by `teacher-portal` callables.
2. `users/{uid}` with `role`, `active` and optionally `admin: true`. It is checked by `isAdmin()`, `approvedTeacher()` and every `edulearn` callable.

The rules tests in `apps/student_app/firebase/functions/rules/` (`npm run test:rules`) now pin this behaviour. For example, an admin claim without an active `users/{uid}` record is denied.

## 2. Decision (proposed)

**Rule of thumb: the `teacher-portal` codebase owns identity and the school structure (people, roles, classes, codes). The `edulearn` codebase owns everything a student does and everything a teacher publishes to students.**

| Responsibility | Canonical owner | Action |
|---|---|---|
| Teacher accounts | `createTeacherAccount`, `setTeacherStatus`, `teacherPasswordLink` | **Retire** `issueTeacherCode`, `acceptTeacherCode` and `scripts/approve-teacher.js` (no callers) |
| Admin role | `setAdminRole`; first admin via `tools/admin/make_admin.mjs` | **Retire** `scripts/bootstrap-admin.js` (duplicate) |
| Classes | `createClass` / `approveClassRequest` | See open decision **D1** for `createLearningClass` |
| Class codes | `regenerateClassCode` | **Fix:** check the active `users/{uid}` admin record like `requireAdmin` does. Today a revoked admin with a still-valid token can reset any class's code |
| Student roster and passcodes | `edulearn` roster callables | Keep. Document `students/{id}` as the official roster and `classes/{id}/students/{hash}` as the student-app record linked by `legacyStudentId` |
| Learning content, progress, grading, gates, guardian reports | `edulearn` | Keep |
| Triggers, rollup, notifications | `teacher-portal` | Keep |

**Invariants every path must keep** (to be enforced by tests):
1. Every class has `teacherId`, `gradeLevel ∈ {4,5,6}`, `status`, and a reserved `classCode`.
2. Every staff account has a claim **and** an active `users/{uid}` record that agree with each other.
3. Clients never create classes, roles, enrollments or roster entries directly. This is already covered by `rules/firestore-rules.test.js`.

## 3. Consequences

- Removing the dead invite callables and the duplicate script shrinks the attack surface and the number of ways to create a teacher from three to one.
- Every class will carry an official code, so admin pages, reports and the reassignment trigger work the same for all classes.
- Teachers lose the ability to create classes on their own *unless* D1 keeps it.
- Merging the two codebases into one TypeScript codebase (AI_REVIEW item 8) becomes a mechanical move once ownership is clear. It is **not** part of this ADR.

## 4. Open decisions for the team

- **D1 — Can teachers create classes themselves?**
  - *(a) No (recommended for production):* remove `createLearningClass`, and make the teacher **Create class** button open the existing "Request New Class" flow, which the admin approves.
  - *(b) Yes, for the pilot:* keep the button, but have `createLearningClass` call the same code-reserving logic as `createClass`, so invariant 1 holds. This means moving it into `teacher-portal` or sharing the code-reservation helper.
- **D2 — Should teachers keep a `role:'teacher'` claim?** Teachers created by `createTeacherAccount` have one; teachers created by the (to-be-retired) invite path did not. Nothing in the rules requires the teacher claim today. Recommendation: keep setting it for consistency, but rely on `users/{uid}` for authorization.
- **D3 — Class requests from non-teachers.** `classRequests` create only checks `signedIn()` and an own `teacherId`, so a student account can add requests to the admin queue (pinned as a `todo` in the rules tests). Recommendation: require `approvedTeacher()` in the rule (via `merge-rules.py`).

## 5. Follow-up work once agreed

1. Fix `regenerateClassCode` (no team decision needed; safe on its own).
2. Apply D1, D2 and D3.
3. Delete the retired callables and scripts, and the unused `apps/student_app/lib/core/teacher_gateway.dart`.
4. Add callable integration tests for invariants 1 and 2.
5. Update the README function table and data model to match.
