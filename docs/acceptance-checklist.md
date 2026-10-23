# Acceptance checklist — browser and Android

The manual pass that automated tests can't cover (AI_REVIEW items 12 and 14). Run it against the local emulators with synthetic accounts only (START_HERE.md, Option B). Record each row as **Pass**, **Fail** (with what happened) or **Blocked**, plus the date and who ran it.

Setup: `./tools/start-local.ps1 -BuildWeb`, then `node tools/seed-demo.cjs`. Admin http://127.0.0.1:5173 · Teacher http://127.0.0.1:5174 · Student http://127.0.0.1:5175. The password is `EduLearn-demo-4821!`; the student's number and passcode are in `work/tester-credentials.json`.

| Run | Date | By | Browser / device |
|---|---|---|---|
| 1 | 2026-10-23 | Claude via adb (screenshots + taps) | TECNO Spark 30C (Android, 720×1600), debug APK over USB to the local emulators |

**Run 1 results** (student `DEMO-001` in "Grade 6 – AP6 Integrated"):
- **Pass:** D1 (install, launch), S1 (join; only after "Use another student account", see F1), character change saved to the backend, S4–S7 (the quiz detail starts no timer; attempt 1 scored 5/10; "Attempt 1 of 3 · your best score counts"; Try again led to attempt 2 at 10/10, shown as "This attempt: 10/10 · Best: 10/10"), S10 (teacher and admin both see `DEMO-001` 10/10, attempt 2 of 3).
- **Teacher → phone:** the announcement, quiz, written activity and text lesson published by the teacher all appear in the phone's Classroom.
- **Not run:** S2–S3, S8–S9, S11–S18 and D2–D7. The USB connection kept dropping (F6).

## 1. Admin website

| # | Step | Expected | Result |
|---|---|---|---|
| A1 | Sign in as `admin@edulearn.test` | Dashboard shows teacher, student and class counts | |
| A2 | Sign in as `teacher@edulearn.test` on the admin site | "This account isn't an administrator" | |
| A3 | Teachers → Add Teacher (synthetic email) | Teacher listed; a set-password link is shown | |
| A4 | Classes → Create Class (Grade 5, new section, that teacher) | Class listed with an official code (e.g. `XXXX-5A`) | |
| A5 | Students → add a student to that class | A **six-character passcode** is shown once; copy it | |
| A6 | Students → add the same student number again | Rejected as a duplicate | |
| A7 | Students → import a CSV of 3 rows | 3 students added | |
| A8 | Class Requests → approve one, decline one with a reason | Approved class appears for the teacher; the teacher is notified of both | |
| A9 | Teachers → disable the new teacher | The teacher can no longer sign in or load data | |
| A10 | Settings → change the school name | Saved; visible after reload | |
| A11 | Resize to phone width (≈390 px) | Navigation collapses to a drawer; no horizontal scrolling | |

## 2. Teacher website

| # | Step | Expected | Result |
|---|---|---|---|
| T1 | Sign in as `teacher@edulearn.test` | Dashboard loads with "Demo Rizal" | |
| T2 | Classes → Request New Class | Request appears in the admin's Class Requests | |
| T3 | Student App page → **Request New Class** button | Opens the same request dialog (no direct class creation) | |
| T4 | Student App → Write lesson (title + text) | Listed under Student manuscripts | |
| T5 | Student App → Upload PDF (< 10 MB) | Listed under Student manuscripts | |
| T6 | Classwork → create a **quiz**: 2 questions, due tomorrow, **Attempts = 3**, publish | Appears in Classwork and Stream | |
| T7 | Classwork → create a **timed quiz**: 1 minute, Attempts = 1, publish | Published | |
| T8 | Student App → lock Chapter A | Gate shown as locked | |
| T9 | Student App → set a guardian contact, generate previews | A preview is listed as `preview` (not sent) | |
| T10 | Resize to phone width | Sidebar becomes a drawer; tables scroll inside their cards | |

## 3. Student app (web at :5175, then Android)

| # | Step | Expected | Result |
|---|---|---|---|
| S1 | Sign in with the student number + passcode | Character selection, then home | |
| S2 | Sign in with a wrong passcode | Friendly error; no access | |
| S3 | Classroom → Materials → open the text lesson and the PDF | Both readable | |
| S4 | Classroom → Classwork → open the quiz detail | Shows points, due date, "Open your work"; **no timer starts** | |
| S5 | Answer one question wrong, turn in | Confirm dialog; result screen shows the score | |
| S6 | Quiz detail again | "Attempt 1 of 3 · your best score counts" and a **Try again** button | |
| S7 | Try again → answer all correctly → turn in | "This attempt: full / max · Best: full / max" | |
| S8 | Try again → answer wrongly → turn in | Best score stays at full marks | |
| S9 | Quiz detail after 3 attempts | No Try again button | |
| S10 | Teacher → Submissions / Gradebook | One row for the student with the **best** score | |
| S11 | Open the timed quiz → Start → wait > 1 minute | Timer reaches 0; Turn in disabled; "Time is up" | |
| S12 | Teacher → Student App → **Reopen an attempt** (timed quiz, this student) | "… can start this again." | |
| S13 | Student → timed quiz → Start | Fresh timer; can turn in | |
| S14 | Teacher → Reopen the 3-attempt quiz | "… can try this once more."; the student sees Try again (attempt 4 of 4) | |
| S15 | A quiz past its due date | Status "Missing" in **amber**, not red | |
| S16 | Play → in Chapter A (locked in T8) | Learning actions are rejected with a message | |
| S17 | Unlock the chapter, use a hint | One of three hints used; a retry doesn't use another | |
| S18 | Kill the app mid-quiz and reopen | Draft answers restored; remaining time matches the server | |

## 4. Android only (physical phone, `./tools/connect-android.ps1`)

| # | Step | Expected | Result |
|---|---|---|---|
| D1 | Install the debug APK, launch | Intro, then sign-in | |
| D2 | Sign in, choose a character, enter the 3D village | Character moves with the joystick; no crash | |
| D3 | Gabay → read aloud (Filipino and English) | Audible, or a clear "voice unavailable" message | |
| D4 | Play one full day in Q1 | Rewards saved; reopening the app keeps progress | |
| D5 | Navigate quickly between home, map and village 10 times | No crash or frozen 3D view | |
| D6 | Airplane mode during a quiz → Turn in | Error with "Your answers are still here"; works after reconnecting | |
| D7 | Rotate / background / resume | State kept | |

## Findings

| # | Row | Severity | What happened | Follow-up |
|---|---|---|---|---|
| F1 | S1 | High | A saved sign-in whose account no longer exists (here, older emulator data) showed "Connect to the internet and try again" forever. The phone was online; the log showed `INVALID_REFRESH_TOKEN`. | **Fixed:** the app now checks the saved sign-in and discards a stale one, so the join screen appears. Network errors still keep the session. Unit-tested and **verified on the phone**: after its account was deleted, the app opened on the join screen |
| F2 | S1 | High | Joining with that stale sign-in showed the student `java.util.concurrent.ExecutionException: 1 out of 2 underlying tasks failed` | **Fixed:** internal/unknown backend errors map to friendly text; "unauthenticated" explains how to rejoin. Unit-tested |
| F3 | D2 | Low | First-run character screen showed Jose Rizal, but Gabriela was saved. Not reproduced: a later change (Andres) saved correctly | Watch for it in the next runs |
| F4 | D2 | Low (cosmetic) | A black bar is drawn under the character on the selection screen | Check the 3D viewer / name-plate layout |
| F5 | S6 | Low (cosmetic) | "Try again" is narrower than the full-width "View submission" button above it | **Fixed:** full width |
| F6 | — | Environment | The USB link to the test laptop drops every few seconds (needed 3 install attempts) | Use a different cable/port, or Wi-Fi debugging |
