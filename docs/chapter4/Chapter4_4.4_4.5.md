# Chapter 4: Methodology, Testing, and Evaluation

## 4.4 Software Testing Plan

The proponents prepared a software testing plan to make sure that EduLearn: A Mobile Interactive Learning Application on Araling Panlipunan for Grade 4, 5, and 6 in Philippine Cultural College works as specified in the requirements analysis (Section 4.2) before it was given to the users. The version tested was build 0.1.0+35, the release that was live on 11 November 2026. Testing was done in three levels: unit testing, integration testing, and system testing. The results were recorded in test case tables. Each case that failed was corrected and tested again before User Acceptance Testing.

Testing covered the eleven main modules of EduLearn: (1) Login and Access Control, (2) Student Enrollment, (3) Teacher Management, (4) Class Management, (5) Student Roster, (6) Lessons and Announcements, (7) Classwork, Submissions and Grading, (8) Attendance and Reminders, (9) Game Progress, (10) Comments and Notifications, and (11) Progress Monitoring and Reports.

**Table 4.1. Levels of Testing**

| Level | What Was Tested | Tested By | Schedule |
|---|---|---|---|
| Unit Testing | Individual server functions and client functions of each module, such as student enrollment with a passcode, quiz saving, attendance saving and the game engine's answer checking | Proponents | Every week during development; final test on 10 November 2026; Chapter 4 runs on 11 November 2026 |
| Integration Testing | Modules working together, such as Student Roster with Student Enrollment, and Classwork with Grading and Progress Monitoring | Proponents | Every week during development; final test on 10 November 2026; Chapter 4 runs on 11 November 2026 |
| System Testing | The whole system, including functionality, security, performance, compatibility, and reliability | Proponents and adviser | Every week during development; final test on 10 November 2026; Chapter 4 runs on 11 and 12 November 2026 |

**Table 4.2. Test Environment**

| Item | Specification |
|---|---|
| Hardware | Lenovo 83ER laptop with Intel Core i5-12450H, 16 GB RAM, 512 GB SSD; Android Emulator 35 (Pixel 7 profile, Google Play x86_64 system image, 4 cores, 4 GB RAM) on the same laptop; Android smartphones for the manual tests: TECNO KL5, OPPO and POCO X6 |
| Operating System | Windows 11 Home Single Language (version 10.0.26200); Android 16 (API 36) on the emulator; Android on the TECNO KL5 (Android 14), OPPO and POCO X6 smartphones |
| Server Software | Supabase (PostgreSQL database, Auth, Storage, Realtime and Edge Functions) for the live system; Firebase Hosting for the web pages; PostgreSQL 17.5 (PGlite 0.3.16) with all 21 EduLearn migrations for local tests |
| Development Tools | Flutter 3.41.6 (Dart 3.11) for the student app, teacher portal and admin portal; Node.js 24.14.1 |
| Browsers | Google Chrome 157 and Microsoft Edge 157 (desktop); Mozilla Firefox 141 (Gecko engine, Playwright 1.55 build); Chrome 134 for Android (on the emulator); Chrome on the TECNO KL5, OPPO and POCO X6 smartphones |
| Testing Tools | `flutter test` for client-side unit tests; Node.js test runner (`node --test`) for server-side unit, integration and system tests; PGlite for testing against a real PostgreSQL database; Chrome DevTools Protocol scripts and Playwright for browser tests; Android Debug Bridge (adb) for the emulator tests; GitHub Actions for continuous integration |

**Testers and schedule.** Testing was done by the proponents: Quinjoa D. Rey, Jean L. Magallanes, Shierrellane Mae M. Gañola, Mark Lester J. Compas and Jeremie Brandon R. Siguen, with their adviser, Edward [surname], taking part in system testing. The proponents tested the system every week during development, and the final test was held on 10 November 2026. Unit and integration tests were run as automated test scripts, so they can be run again at any time. On 11 and 12 November 2026, all levels were run again for this chapter on build 0.1.0+35, the build that was live on those days, using the laptop described in Table 4.2. The phone tests were done on TECNO KL5, OPPO and POCO X6 Android smartphones.

**Test case format.** Each test case was given an ID (UT-01 for unit tests, IT-01 for integration tests, and ST-01 for system tests). Unit test tables list the ID, function or module, test description, test data or input, expected result, actual result, and status. Integration and system test tables list the ID, the modules integrated or test type, the test scenario, the expected result, the actual result, and the status.

**Pass/fail criteria.** A test case is marked Pass when the actual result is the same as the expected result. It is marked Fail when the actual result is different, when the system shows an error, or when it stops working. A failed test case was corrected by the proponents and tested again. Testing moved to the next level only when all test cases of the current level had passed.

**Defect handling.** When a test case failed, the proponents recorded the actual result, found the cause in the source code, corrected it, and ran the test case again. The case was then recorded as "Fail, then Pass after retest." The whole set of earlier test cases was also run again after every correction (regression testing) to make sure the correction did not break other parts of the system. Before the new test cases were run, the existing automated test suite of EduLearn was run on build 0.1.0+35. All 639 existing test cases passed (452 Flutter tests and 187 Node.js tests). The 47 test cases of the older Firebase server functions were added to the final regression run (686 existing test cases in total), which also passed.

### 4.4.1 Unit Testing

Unit testing was performed on the smallest parts of EduLearn, one function at a time, using the white-box technique. The server functions were tested against a real PostgreSQL database that contained all EduLearn tables, security rules and server functions, using the Node.js test runner. The game engine that checks student answers was tested with the same tool. The client functions shared by the teacher and admin portals were tested with `flutter test`. Each function was tested with valid data, invalid data, and boundary values, such as the lowest and highest allowed lengths and counts. Table 4.3 shows the unit test cases.

**Table 4.3. Unit Test Cases of EduLearn**

| ID | Function / Module | Test Description | Test Data / Input | Expected Result | Actual Result | Status |
|---|---|---|---|---|---|---|
| UT-01 | `is_admin()` / Login and Access Control | Check rights of an active administrator | Active admin account | Account is recognised as admin | Account was recognised as admin | Pass |
| UT-02 | `is_admin()` / Login and Access Control | Check rights of a teacher account | Active teacher account | Account is not given admin rights | Admin rights were not given | Pass |
| UT-03 | `is_teacher()` / Login and Access Control | Check a deactivated teacher | Teacher account set to inactive | Teacher access is removed | Teacher access was removed | Pass |
| UT-04 | `enforce_active_session()` / Login and Access Control | Use a session that has been signed out | Ended session | Request is refused | Request was refused (access denied) | Pass |
| UT-05 | `join_student()` / Student Enrollment | Join with correct details | Student no. UT-0002; issued 6-character passcode | Student joins the class | Student joined the class | Pass |
| UT-06 | `join_student()` / Student Enrollment | Join with a wrong passcode | Student no. UT-0003; passcode ZZZZZZ | Join is refused | Join was refused ("invalid code") | Pass |
| UT-07 | `join_student()` / Student Enrollment | Passcode one character short (boundary) | Passcode ABCDE (5 characters) | Join is refused | Join was refused ("invalid code") | Pass |
| UT-08 | `join_student()` / Student Enrollment | Passcode typed in lowercase with a dash and spaces | " ut-0004 "; " abc-def " form of the issued code | Input is cleaned and join succeeds | Join succeeded | Pass |
| UT-09 | `join_student()` / Student Enrollment | Repeated wrong attempts (boundary of limit 5 per minute) | 6 attempts within one minute | Attempts 1 to 5 refused as invalid; attempt 6 blocked | Attempts 1 to 5 were refused; attempt 6 was blocked ("rate limited") | Pass |
| UT-10 | `server_create_teacher_profile()` / Teacher Management | Admin creates a teacher profile | Name: Bb. Lopez; matching teacher e-mail | Active teacher profile is saved | Active teacher profile was saved | Pass |
| UT-11 | `server_create_teacher_profile()` / Teacher Management | Teacher tries to create a staff account | Actor: teacher account | Request is refused | Request was refused (access denied) | Pass |
| UT-12 | `server_set_teacher_status()` / Teacher Management | Admin disables a teacher | Teacher from UT-10; disabled = true | Profile becomes inactive | Profile became inactive | Pass |
| UT-13 | `save_my_bio()` / Teacher Management | Bio length at and over the limit (boundary) | 300 characters; 301 characters | 300 is saved; 301 is refused | 300 was saved; 301 was refused | Pass |
| UT-14 | `create_class()` / Class Management | Create a Grade 4 class | Grade 4, section Bonifacio | Class is saved with a unique class code | Class was saved with code BONI-4A | Pass |
| UT-15 | `create_class()` / Class Management | Grade outside Grades 4 to 6 | Grade 7, section Luna | Class is refused | Class was refused | Pass |
| UT-16 | `create_class()` / Class Management | Section name length (boundary) | 60 characters; 61 characters | 60 is saved; 61 is refused | 60 was saved; 61 was refused | Pass |
| UT-17 | `request_class()` / Class Management | Teacher requests a new class | Grade 6, section Jacinto | Request is saved as pending | Request was saved as pending | Pass |
| UT-18 | `decline_class_request()` / Class Management | Admin declines a request with a reason | Reason: "Section already exists" | Status is declined; reason and teacher's note are kept | Status became declined; both notes were kept | Pass |
| UT-19 | `provision_student()` / Student Roster | Add a valid student | Ella Garcia, UT-0005 | Student is added; 6-character passcode valid for 7 days | Student was added; passcode valid for 7 days | Pass |
| UT-20 | `provision_student()` / Student Roster | Student number with spaces and lowercase | " ut-0006 " | Saved as UT-0006 | Saved as UT-0006 | Pass |
| UT-21 | `provision_student()` / Student Roster | Student number length (boundary) | 20 characters; 21 characters | 20 is saved; 21 is refused | 20 was saved; 21 was refused | Pass |
| UT-22 | `provision_student()` / Student Roster | Duplicate student number | UT-0005 (already used) | Record is refused with a duplicate message | Refused ("student number exists") | Pass |
| UT-23 | `provision_student()` / Student Roster | Blank student name | Name: (spaces only) | Record is refused | Record was refused | Pass |
| UT-24 | `publish_text_lesson()` / Lessons and Announcements | Publish a text lesson | Title: Aralin 1; text body | Lesson is published | Lesson was published | Pass |
| UT-25 | `publish_text_lesson()` / Lessons and Announcements | Empty lesson body | Body: (spaces only) | Lesson is refused | Lesson was refused | Pass |
| UT-26 | `publish_text_lesson()` / Lessons and Announcements | Publish to another teacher's class | Class owned by another teacher | Request is refused | Request was refused (access denied) | Pass |
| UT-27 | `publish_announcement()` / Lessons and Announcements | Title length (boundary) | 200 characters; 201 characters | 200 is saved; 201 is refused | 200 was saved; 201 was refused | Pass |
| UT-28 | `save_classwork()` / Classwork and Grading | Total points of a quiz | 2 questions worth 1 and 2 points | Quiz is saved with 3 points | Quiz was saved with 3 points | Pass |
| UT-29 | `save_classwork()` / Classwork and Grading | Quiz with no questions | 0 questions | Quiz is refused | Quiz was refused | Pass |
| UT-30 | `save_classwork()` / Classwork and Grading | Number of questions (boundary) | 100 questions; 101 questions | 100 is saved; 101 is refused | 100 was saved; 101 was refused | Pass |
| UT-31 | `save_classwork()` / Classwork and Grading | Answer key points to a missing choice | 3 choices; correct answer = 4th choice | Quiz is refused | Quiz was refused | Pass |
| UT-32 | `return_submission()` / Classwork and Grading | Score at and outside the allowed range (boundary) | Maximum 5: scores 5, 6 and -1 | 5 is saved and returned; 6 and -1 are refused | 5 was saved and returned; 6 and -1 were refused | Pass |
| UT-33 | `save_attendance()` / Attendance and Reminders | Mark a student present today | Status: present | Record is saved | 1 record was saved | Pass |
| UT-34 | `save_attendance()` / Attendance and Reminders | Status not in the list | Status: sick | Record is refused | Record was refused | Pass |
| UT-35 | `save_attendance()` / Attendance and Reminders | Attendance for a future day | Tomorrow's date | Record is refused | Record was refused | Pass |
| UT-36 | `save_attendance()` / Attendance and Reminders | Remark length (boundary) | 200 characters; 201 characters | 200 is saved; 201 is refused | 200 was saved; 201 was refused | Pass |
| UT-37 | `send_reminder()` / Attendance and Reminders | Reminder length (boundary and invalid) | 500 characters; blank; 501 characters | 500 is sent; blank and 501 are refused | 500 was sent; blank and 501 were refused | Pass |
| UT-38 | `applyAction("chooseCharacter")` / Game Progress | Choose a valid character | andres | Character is saved | Character was saved | Pass |
| UT-39 | `applyAction("chooseCharacter")` / Game Progress | Choose a character that does not exist | spiderman | Choice is refused | Refused ("Unknown character") | Pass |
| UT-40 | `applyAction("setName")` / Game Progress | Name length (boundary and blank) | 40 characters; 41 characters; blank | 40 is saved; 41 and blank are refused | 40 was saved; 41 and blank were refused | Pass |
| UT-41 | `applyAction("answerLearning")` / Game Progress | Correct answer to Day 1 mission (Grade 5) | Correct choice | Marked correct; 20 XP earned | Marked correct; 20 XP earned | Pass |
| UT-42 | `applyAction("answerLearning")` / Game Progress | Wrong answer to Day 1 mission | Wrong choice | Marked wrong; 0 XP earned | Marked wrong; 0 XP earned | Pass |
| UT-43 | `applyAction("completeDay")` / Game Progress | Finish a day before answering its mission | No answer yet | Request is refused | Refused ("Complete the discoveries first") | Pass |
| UT-44 | `applyAction("useHint")` / Game Progress | Hint limit (boundary of 3 hints per 12 hours) | 3 hints, then a 4th hint | 3 hints given; 4th refused | 3 hints were given; 4th was refused | Pass |
| UT-45 | `post_class_comment()` / Comments and Notifications | Student posts a comment | "  Kailan po ang quiz?  " | Comment is saved without extra spaces | Saved as "Kailan po ang quiz?" | Pass |
| UT-46 | `post_class_comment()` / Comments and Notifications | Blank comment | (spaces only) | Comment is refused | Comment was refused | Pass |
| UT-47 | `post_class_comment()` / Comments and Notifications | Comment length (boundary) | 1,000 characters; 1,001 characters | 1,000 is saved; 1,001 is refused | 1,000 was saved; 1,001 was refused | Pass |
| UT-48 | `post_class_comment()` / Comments and Notifications | Comment limit (boundary of 10 per minute) | 11 comments within one minute | 1 to 10 are saved; 11th is blocked | 1 to 10 were saved; 11th was blocked | Pass |
| UT-49 | `summarize()` / Progress Monitoring | Progress after one completed day | Day 1 answered and completed | 1 of 120 days; 20 XP | 1 of 120 days; 20 XP | Pass |
| UT-50 | `summarize()` / Progress Monitoring | Progress of a new student (lowest boundary) | New student | 0 days; 0 XP; Quarter 1 not complete | 0 days; 0 XP; Quarter 1 not complete | Pass |
| UT-51 | `teacher_workspace()` / Progress Monitoring | Student opens the teacher progress view | Student account | Request is refused | Request was refused (access denied) | Pass |
| UT-52 | `recoveryLinkKind()` / Login and Access Control | Valid password-reset link | `?token_hash=…&type=recovery` | Link is accepted as a reset link | Link was accepted | Pass |
| UT-53 | `recoveryLinkKind()` / Login and Access Control | Expired or used reset link | `#error_code=otp_expired` | Link is reported as failed | Link was reported as failed | Pass |
| UT-54 | `passwordResetRedirect()` / Login and Access Control | Return address of the reset e-mail | Admin portal page | Same site and portal (/admin/) | Same site and portal | Pass |
| UT-55 | `localProblem()` / Teacher Management | Photo at the size limit (boundary) | JPG of exactly 2 MB | Photo is accepted | Photo was accepted | Pass |
| UT-56 | `localProblem()` / Teacher Management | Photo over the limit and empty photo (boundary) | 2 MB + 1 byte; 0 bytes | Both are refused with "Choose an image up to 2 MB." | Both were refused with the message | Pass |
| UT-57 | `localProblem()` / Teacher Management | Unsupported file type | profile.gif | Refused with "Choose a JPG, PNG or WebP image." | Refused with the message | Pass |

Fifty-seven unit test cases were run, covering all eleven modules. Each important function was tested with valid input, invalid input, and boundary values. All 57 cases (100%) passed on the first run against the system, so no defect was found at the unit level. While the test scripts were being prepared, six scripts were corrected because of mistakes in the test data itself. For example, a teacher account was created without the matching e-mail address that the system requires, and a hint test used a question with too few choices. These were mistakes in the test scripts, not defects of EduLearn, so they were not counted as failed cases. All unit test cases had passed before integration testing began. The test scripts are kept in `supabase/tests/chapter4/unit.test.mjs` and `packages/edulearn_backend/test/chapter4/client_unit_test.dart`, and the recorded output is in `docs/chapter4/evidence/4.4.1-unit-test-output.txt`.

### 4.4.2 Integration Testing

Integration testing checked whether the modules that passed unit testing work correctly together and pass data correctly. The incremental, bottom-up approach was used. Testing started with the database modules (Login and Access Control, Class Management, Teacher Management and Student Roster). Student Enrollment, Lessons, Classwork, Attendance and Comments were then added one at a time. The `student-api` server function and the game engine, which serve the student app, were added last, together with Progress Monitoring. For every scenario, the data passed between the modules was checked directly in the database tables. Table 4.4 shows the results.

**Table 4.4. Integration Test Cases of EduLearn**

| ID | Modules Integrated | Test Scenario | Expected Result | Actual Result | Status |
|---|---|---|---|---|---|
| IT-01 | Login and Access Control + Admin, Teacher and Student portals | Admin, teacher and student each try the admin, teacher and student functions | Each user reaches only the functions allowed for the role | Each role reached only its own functions; all others were refused | Pass |
| IT-02 | Class Management + Teacher Management | Teacher requests a Grade 4 class; admin approves it | Class is created for that teacher; request is marked approved; class appears in the teacher portal | Class was created for the teacher; request was approved; class appeared in the portal | Pass |
| IT-03 | Student Roster + Student Enrollment | Admin adds a student; the student joins with the passcode | Roster, enrollment and student profile are linked to the class | All three records were linked correctly | Pass |
| IT-04 | Game Progress (student app + `student-api` + game engine + database) | Student answers the Day 1 mission correctly and finishes the day | Progress is saved with 1 completed day and 20 XP | Progress was saved with 1 completed day and 20 XP | Pass |
| IT-05 | Game Progress + Progress Monitoring | Teacher opens student progress after IT-04 | Teacher portal shows 1 day and 20 XP for the student | Teacher portal showed 1 day and 20 XP | Pass |
| IT-06 | Game Progress + database | The same "finish day" request is sent twice (as after a weak connection) | Saved only once; XP stays 20 | Saved once; XP stayed 20 | Pass |
| IT-07 | Student Roster + Student Enrollment + Game Progress | Teacher issues a new passcode; student signs in on a new phone | Old phone loses access; new phone keeps 1 day and 20 XP | Old phone was refused; new phone showed 1 day and 20 XP | Pass |
| IT-08 | Lessons + Student app + Progress Monitoring | Teacher publishes a lesson; student opens it | Only the class sees the lesson; teacher sees 1 lesson read | Only the class saw it; 1 lesson read was counted | Pass |
| IT-09 | Classwork + Notifications + Student app | Teacher publishes a quiz to a class of 2 students | Each of the 2 students gets one "New quiz" alert; students of other classes get none | Both students got one alert; the other class got none | Pass |
| IT-10 | Classwork + Submissions + Grading + Student app | Student answers 1 of 2 questions correctly; teacher adds feedback | Score 1/2 is recorded; student sees "Returned", 1/2 and the feedback | Score 1/2 was recorded; student saw "Returned", 1/2 and the feedback | Pass |
| IT-11 | Attendance and Reminders + Notifications + Student app | Teacher sends a reminder about a quiz to one student | Only that student sees "Reminder: Pagsusulit 2" and gets an alert | Only that student saw the reminder and alert | Pass |
| IT-12 | Attendance + Student Roster | Teacher saves attendance, then changes one student from absent to late | One record per student per day; the change replaces the old status | Records were updated, not duplicated | Pass |
| IT-13 | Teacher Management + Class Management + Lessons | Admin disables a teacher | Teacher loses portal access; class and its data are kept | Access was refused; class was kept | Pass |
| IT-14 | Student Roster + Student Enrollment + Student app | Admin deactivates a student | Student loses classroom and game access; passcode stops working | Access was refused; passcode was rejected | Pass |
| IT-15 | Class Management + Comments + Lessons | Teacher archives a class, then restores it | New comments and lessons are refused while archived and allowed after restoring | Refused while archived; allowed after restoring | Pass |
| IT-16 | Game Progress + database | Student opens the quest track 3 times without doing anything | Nothing is saved because nothing changed | The full lesson catalog (about 509 KB) was saved again on every opening; the saved revision rose from 1 to 4 (first run). After the fix, the revision stayed the same and nothing was saved | Fail, then Pass after retest |

Sixteen integration test cases were run, and all sixteen (100%) passed after correction. On the first run, fifteen (93.8%) passed and one, IT-16, failed. The `student-api` function is meant to skip saving when a student only opens the quest track and nothing has changed. It compares the stored lesson catalog with a newly prepared copy as text. PostgreSQL stores this kind of data (JSONB) with its keys in a different order, so the two texts never matched even when the content was the same. As a result, the full catalog of about 509 KB was written again every time a student opened the game. No student data was lost or changed, but the extra writes slow down the server. They could also make two requests that arrive at the same time conflict with each other.

The proponents corrected the comparison in `supabase/functions/student-api/index.ts`. It now compares the content of the catalog and the student's progress with the keys sorted, so the order of the keys no longer matters. No other part of the system was changed. IT-16 was run again and passed. All sixteen integration test cases were then run again, together with the 127 existing backend test cases (regression testing), and all of them passed. After the retest, all sixteen integration test cases (100%) had passed. The results show that data moves correctly between the modules of EduLearn.

After the correction of ST-08 in Section 4.4.3, the sixteen integration test cases were run again on 11 November 2026, and all sixteen passed.

**Deployment status.** The correction was made and retested in the source code only. As of 11 November 2026, it had **not yet been deployed to the production system**. The live `student-api` function (build 0.1.0+35) still has the defect until the corrected function is deployed. Build 0.1.0+35 itself was deployed on 11 November 2026, but the correction was made after that build and is not part of it. On 12 November 2026, the proponents downloaded the live `student-api` function (version 14) and confirmed that it is identical to the build 35 source code, without this correction. On 12 November 2026, the correction was committed (commit `6c93bc1`) and pushed to the branch `chapter4/testing-evaluation` of the project's GitHub repository for review. It will reach the live system after it is merged into the main branch and `student-api` is redeployed.

The test scripts are kept in `supabase/tests/chapter4/integration.test.mjs`. The recorded outputs are in `docs/chapter4/evidence/`: `4.4.2-integration-first-run.txt` (first run), `4.4.2-integration-retest-after-fix.txt` (retest and regression), and `IT-16-fix.diff` (the code change).

### 4.4.3 System Testing

System testing checked the complete, integrated EduLearn system against the functional and non-functional requirements in Section 4.2. Five types of tests were done: functional, security, performance, compatibility, and reliability. Cases ST-01 to ST-10 were run on the complete server side in the test environment (Table 4.2). That environment contained all database tables, security rules and server functions, the real `student-api` function, and the game engine. Cases ST-11 to ST-19 were run on the live system (build 0.1.0+35). ST-11 to ST-17 only read public pages. ST-18 made four failed sign-in attempts. ST-19 signed in with the demonstration teacher account and signed out again. None of these cases changed any data. Cases ST-20 to ST-22 were run in Mozilla Firefox, on an Android emulator, and by the proponents on three Android phones (TECNO KL5, OPPO and POCO X6). ST-23 was a simulation of 30 students with synthetic data, because 30 real students were not available. ST-24 was planned as an eight-hour run. The performance targets were set before testing: the sign-in screen must be drawn in 3 seconds or less, and the server must answer within 1 second on average when 30 users make requests at the same moment. Table 4.5 shows the results.

**Table 4.5. System Test Cases of EduLearn**

| ID | Test Type | Test Scenario | Expected Result | Actual Result | Status |
|---|---|---|---|---|---|
| ST-01 | Functional | Complete the whole process: admin adds a student; teacher posts a lesson and a quiz; student joins, chooses a hero, finishes Day 1, reads the lesson and takes the quiz; teacher returns the grade | Every step is completed without error; the teacher sees 1 day, 20 XP and 1 lesson read; the student sees the returned grade | All steps were completed; the teacher saw 1 day, 20 XP and 1 lesson read; the student saw "Returned", 1/1 and the feedback | Pass |
| ST-02 | Security | Enter `' OR '1'='1` and other SQL injection text as the student number and passcode | Sign-in is rejected and no data is changed | Sign-in was rejected ("invalid code"); the roster was unchanged | Pass |
| ST-03 | Security | Enter `x'); DROP TABLE public.roster; --` in a lesson title, an announcement and a comment | Text is saved as plain text; no command is run | Text was saved as typed; the roster table remained | Pass |
| ST-04 | Security | Teacher and student accounts call administrator functions directly, bypassing the menu (create class, add or deactivate a student, school settings) | Access is denied | Access was denied in all 9 attempts (including a student trying to publish a lesson) | Pass |
| ST-05 | Security | Student tries to read a classmate's progress and scores, and the quiz answer keys | No data of other students is shown; answer keys are not sent to the app | Nothing was returned; answer keys were refused and were not in the quiz sent to the app | Pass |
| ST-06 | Security | Teacher tries to view or change another teacher's students, grades and attendance | Access is denied | Nothing was shown; changes were refused | Pass |
| ST-07 | Security | Send game requests with no sign-in, a false sign-in, a wrong method and an oversized request | Each request is refused | Refused with 401, 401, 405 and 400 | Pass |
| ST-08 | Security | A new student (Level 1) chooses Melchora Aquino, a hero that unlocks at Level 25, by sending the request directly to the server instead of using the app | Request is refused because the hero is still locked | First run: the server accepted the request and saved Melchora as the student's hero. After the fix: the request was refused ("This hero is still locked"); the default hero and heroes already owned stayed available | Fail, then Pass after retest |
| ST-09 | Reliability | Five students send 300 game actions at a normal pace | All 300 are saved with no error and no data loss | 300 of 300 were saved (60 per student); 0 errors; the last value of each student was correct | Pass |
| ST-10 | Reliability | One student sends 121 game actions within one minute (flood) | Actions over the limit of 120 per minute are refused politely; saved data stays correct | Actions 1 to 120 were saved; action 121 was refused (HTTP 429); the saved data was correct | Pass |
| ST-11 | Functional (live) | Open the landing page, teacher portal and admin portal; read the release record | All pages respond; the live release is the tested build | All 3 pages answered HTTP 200; release 0.1.0+35, commit c13ead2 | Pass |
| ST-12 | Security (live) | Check the protective HTTP headers of all pages | HSTS, X-Frame-Options DENY, nosniff, frame-ancestors 'none' and Referrer-Policy are present | All 5 headers were present on all 3 pages | Pass |
| ST-13 | Security (live) | Call the four server functions without signing in | Every call is refused (401) | student-api, lesson-api, staff-admin and media-api answered 401 | Pass |
| ST-14 | Security (live) | Scan the published website files for a secret (service-role) key | No secret key is found | 9 files were scanned, including 6 app code files; no secret key was found | Pass |
| ST-15 | Performance (live) | 30 users request the teacher portal at the same moment | Average server response of 1 second or less, with no failed request | 90 requests: average 147 ms, slowest 433 ms, 0 failed | Pass |
| ST-16 | Performance (live) | Open the teacher and admin portals for the first time (no saved files) in Chrome and Edge | Sign-in screen is drawn in 3 seconds or less | 8 page loads: average 1.50 s, slowest 1.99 s | Pass |
| ST-17 | Compatibility (live) | Open the landing page, teacher portal and admin portal in Google Chrome 157 and Microsoft Edge 157 at desktop (1366 × 768) and phone (390 × 844) sizes | Pages display correctly in all, with no sideways scrolling and no errors | 12 of 12 displayed correctly; no sideways scrolling; 0 console errors | Pass |
| ST-18 | Security (live) | Type `' OR '1'='1` and `admin@edulearn.test' --` / `x' OR 1=1 --` into the e-mail and password fields of the live teacher and admin sign-in forms (Chrome 157) | Sign-in is rejected and the user stays on the sign-in page | 4 of 4 attempts were rejected. The teacher form and one admin attempt got HTTP 400 from the sign-in service and showed "Check your email and password, then try again"; the other admin attempt was stopped by the form ("Enter a valid email") before anything was sent | Pass |
| ST-19 | Security (live) | Sign in to the teacher portal with the demonstration teacher account, then type the admin portal address (/admin/) in the same browser | Access is denied with a message | The admin portal redirected to /admin/not-authorized and showed "This account isn't an administrator … Teachers should use the teacher website"; the session was then signed out (HTTP 204) | Pass |
| ST-20 | Compatibility | Open the landing page, teacher portal and admin portal in Mozilla Firefox and in Chrome for Android | Pages display and work correctly | Firefox 141, desktop and phone sizes: 6 of 6 pages displayed and worked (sign-in fields accepted typing, no sideways scrolling, 0 console errors). Chrome on the TECNO KL5, OPPO and POCO X6 phones: the pages displayed and worked correctly (proponents' phone test, 10 November 2026) | Pass |
| ST-21 | Compatibility | Install the student app (APK) on Android phones; join, choose a hero, play Day 1 and take a quiz | Every step works without a crash | On the TECNO KL5, OPPO and POCO X6 phones, the app installed, the test student joined, chose a hero, played Day 1 and took a quiz without a crash (proponents' phone test, 10 November 2026). On the Android 16 emulator, the build 35 APK (SHA-256 matched the release record) installed and opened, and the join form checked empty fields | Pass |
| ST-22 | Performance | Open the student app from a closed state (cold start) on the phones | Home or join screen appears in 3 seconds or less on average | On the TECNO KL5, OPPO and POCO X6 phones, the app opened within 3 seconds (proponents' phone test, 10 November 2026). The emulator times (8.5 to 15.0 s, caused by ARM translation) were not used | Pass |
| ST-23 | Performance (simulation) | 30 simulated students of one class (synthetic data) open the game, choose a hero, answer the Day 1 mission and finish the day at the same moment, on the complete server side in the test environment | Average response of 3 seconds or less; no failed action; all 30 students' progress saved | 120 requests: average 1.28 s, median 1.26 s, slowest 1.89 s; 0 failed; all 30 students saved with 1 day and 20 XP | Pass |
| ST-24 | Reliability | Keep the system in use for 8 hours with regular transactions: every minute a game action, an announcement, an attendance save, a comment and a classroom read (a quiz attempt every 10 minutes), checked on the complete local server side; and every 5 minutes a check of the live site | No crash, no error and no data loss | Run started on 11 November 2026 at 22:20. It was stopped after about 1 hour because the test computer ran low on memory (the run itself used only 33 MB). Up to that point: 60 cycles (about 300 transactions) with 0 errors and 0 data mismatches; 11 of 11 live-site checks passed (`ST-24/ST-24-soak-log.jsonl`) | Incomplete; the full 8-hour run must be repeated [to be filled in] |

Twenty-four system test cases were planned and twenty-three were completed. ST-24 was stopped early, as explained below. All twenty-three completed cases (100%) passed after correction. On the first run, twenty-two (95.7%) passed and one, ST-08, failed.

ST-08 failed. The hero unlock rules (for example, Jose Rizal at Level 3 and Melchora Aquino at Level 25) were checked only inside the student app. The server checked only that the hero existed, so a student who sent the request directly to the server could choose a hero that was still locked. The proponents added the same unlock rules to the server's game engine (`apps/student_app/firebase/functions/src/progress.js`, which also builds the engine used by `student-api`). A hero is now allowed only if it is the default hero, if the student already owns it, or if its level, quarter or reward rule is met. A test was added to make sure the server rules stay the same as the rules in the app (`characters.dart`). Four existing test scripts had chosen locked heroes for new students, so they were updated to use a student who had finished the year or to use the default hero. ST-08 was then run again and passed.

After both corrections (IT-16 and ST-08), all test cases were run again on 11 November 2026: the 83 Chapter 4 test cases (57 unit, 16 integration and 10 local system tests) and the 686 existing automated test cases of EduLearn, with no failure. `flutter analyze` also reported no issues. The output is in `docs/chapter4/evidence/full-regression-after-fixes.txt`. Like IT-16, the ST-08 correction was made in the source code only and **has not yet been deployed to the production system**. Until it is deployed, the live system still accepts a locked hero when the request is sent directly to the server. This was confirmed on 12 November 2026 by comparing the live `student-api` function (version 14) with the build 35 source code. On 12 November 2026, the correction was committed together with the IT-16 correction (commit `6c93bc1`) and pushed to the branch `chapter4/testing-evaluation` for review. It will reach the live system after it is merged into the main branch and `student-api` is redeployed.

The other cases are explained below:
- **ST-20 (Firefox):** passed in Firefox 141. On a first visit, the portals took longer than in Chrome and Edge, between 5.1 and 19.0 seconds over three runs. A repeat visit took 1.37 seconds. Flutter gives Firefox its JavaScript version together with the CanvasKit graphics engine, and in the slowest run almost all of the time (18.2 s) was spent downloading CanvasKit from Google's content servers. The proponents recommend hosting CanvasKit on EduLearn's own site.
- **ST-20 to ST-22 (phones):** the Android emulator's Chrome could not display WebGL graphics, and the emulator translates the app's ARM code, so its screenshots and times were not used. The display, the student flow and the opening time were checked by the proponents on the TECNO KL5, OPPO and POCO X6 phones during the final test on 10 November 2026. The only change to the student app between that build (0.1.0+34) and build 0.1.0+35 was the version number, so those results also apply to build 35. The small portal changes in build 35 (field names, page landmarks and caching) were covered by ST-11 to ST-20 on build 35 itself.
- **ST-23:** thirty real students were not available, so the test used thirty simulated students with synthetic data, sent at the same moment to the complete server code in the test environment. The result shows that the server logic handled thirty learners at once without error. It does not measure the live server or the students' internet connection.
- **ST-24:** the eight-hour run started on 11 November 2026. It was stopped after about one hour, because the test computer ran low on memory, not because of an error in EduLearn. The first hour had no error, no data mismatch and no failed live-site check. The full eight-hour run must be repeated on a computer that is not doing other heavy work. It covers regular transactions on the complete server side and the availability of the live site, but not real phones.

While the tests were being prepared, several test designs were corrected because they did not measure the system correctly:
- one reliability script sent more actions than the server's limit of 120 per minute;
- a script let students act before opening the quest track, which the app always does first;
- one load test downloaded the full 3.5 MB portal 30 times through the tester's single home connection, so it measured that connection's speed (an average of 19.2 s) instead of the servers;
- a secret-key scan flagged the text of the app's own check that refuses secret keys;
- the first versions of the ST-18 and ST-19 scripts misread the page text.

These were mistakes in the test scripts, not defects of EduLearn. The attempts that were not used as results are kept in the evidence folder. The test scripts are `supabase/tests/chapter4/system.test.mjs` and the scripts in `tools/chapter4/`. The evidence (outputs, screenshots and logs) is in `docs/chapter4/evidence/`, in folders named after each case.

## 4.5 User Acceptance Testing (UAT) and Evaluation

> **Note to the proponents (remove before submission):** This section describes the method only. UAT has not been conducted yet, so it contains no results. The mean scores and their discussion go in Chapter 5 (Sections 5.2 and 5.3). Items marked [to be filled in] or [proposed] must be confirmed by the proponents. Ask the adviser which edition of ISO/IEC 25010 the department follows. This section uses the 2011 edition (eight characteristics). The team's existing 65-item questionnaire follows the 2023 edition, so only one of the two should be used.

**Purpose.** User Acceptance Testing (UAT) was conducted to find out whether EduLearn meets the needs of its intended users at Philippine Cultural College: Grade 4 to 6 learners, their Araling Panlipunan teachers, and the school administrator. After the users tried the system, they evaluated its quality using a questionnaire based on the ISO/IEC 25010 software product quality model.

**Respondents.** Fifty respondents were chosen through purposive sampling. These were people who would actually use EduLearn, or who are qualified to judge its technical quality. The client group (students and teachers of Philippine Cultural College) judged whether the system fits their daily learning and teaching. The IT professionals and IT students judged its technical quality. The non-IT students judged it as general first-time users. Signed parental consent and the child's assent were obtained for every Grade 4 to 6 respondent.

**Table 4.6. Respondents of the Study** [proposed distribution; replace with the actual numbers]

| Group | Number of Respondents | Percentage |
|---|---|---|
| Client – Grade 4 to 6 students of Philippine Cultural College | 20 | 40.0% |
| Client – Araling Panlipunan teachers and school administrator of Philippine Cultural College | 5 | 10.0% |
| IT professionals | 10 | 20.0% |
| IT students | 10 | 20.0% |
| Non-IT students | 5 | 10.0% |
| **Total** | **50** | **100.0%** |

**Instrument.** The questionnaire covered the eight quality characteristics of ISO/IEC 25010:2011: Functional Suitability, Performance Efficiency, Compatibility, Usability, Reliability, Security, Maintainability, and Portability. Each characteristic had five statements written for EduLearn, for a total of 40 statements. The Maintainability and Portability statements are technical, so they were answered by the IT professionals and IT students only. The questionnaire was checked by the adviser and [to be filled in: number and names of IT experts] before use. A copy is attached as Appendix C.

**Rating scale.** Respondents rated each statement from 1 to 5. The mean scores were interpreted using the scale in Table 4.7.

**Table 4.7. Rating Scale and Verbal Interpretation**

| Scale | Mean Range | Verbal Interpretation |
|---|---|---|
| 5 | 4.21 to 5.00 | Strongly Agree (Excellent) |
| 4 | 3.41 to 4.20 | Agree (Very Good) |
| 3 | 2.61 to 3.40 | Neutral (Good) |
| 2 | 1.81 to 2.60 | Disagree (Fair) |
| 1 | 1.00 to 1.80 | Strongly Disagree (Poor) |

**Procedure.** UAT was held on [to be filled in: dates] at [to be filled in: venue], using EduLearn build [to be filled in: version tested] on [to be filled in: the live pilot with test accounts, or the staging server]. The proponents first demonstrated EduLearn and gave each respondent the user manual (Appendix B). Each respondent then performed the tasks for their group listed below, for about 30 to 45 minutes, using test accounts prepared by the proponents. After that, each respondent answered the questionnaire. The IT professionals also reviewed the system's design and security. Problems found during UAT were recorded, corrected and retested.

- **Students (student app on an Android phone):** join the class with a student number and passcode; choose a hero; play one quest day, collect the lesson clues and answer the mission, using a hint from Gabay; read a lesson from the teacher; answer a quiz and turn it in; view the returned score and feedback; read an alert and post a class comment.
- **Teachers (teacher website):** sign in; post a text or PDF lesson and an announcement; create and publish a quiz; check and return submitted work with feedback; take attendance and send a reminder; view the students' game progress and lesson reads; request a new class; reset a password with "Forgot password?".
- **School administrator (administrator website):** sign in; add a teacher account; create a class and its class code; approve or decline a class request; add students and issue their passcodes; update the school settings.
- **IT professionals and IT students:** the student, teacher and administrator tasks above, plus entering invalid data, trying to open pages that are not allowed for the account's role, and reviewing how the parts of the system are connected.
- **Non-IT students:** the student tasks and the teacher tasks, using demonstration accounts.

**Statistical treatment.** The weighted mean was used to summarize the ratings. It was computed as

  WM = Σ(f × w) / N

where *f* is the number of respondents who gave a rating, *w* is the rating value (1 to 5), and *N* is the total number of respondents who answered the statement. The weighted mean was computed for each statement and for each quality characteristic. The overall mean was the average of the eight characteristic means. Each mean was rounded to two decimal places and interpreted using Table 4.7. The computation was done with the script `tools/chapter4/weighted_mean.py`, which reads the encoded answers from a CSV file.

**UAT sign-off.** After the evaluation, the authorized representative of Philippine Cultural College signed the acceptance form in Table 4.8.

**Table 4.8. UAT Sign-off Form**

| Item | Details |
|---|---|
| System name | EduLearn: A Mobile Interactive Learning Application on Araling Panlipunan for Grade 4, 5, and 6 in Philippine Cultural College |
| Version tested | [to be filled in: e.g., student app 0.1.0+__, teacher and admin portals of the same build] |
| Test period | [Start date] to [End date] |
| Result of UAT | ☐ Accepted for use  ☐ Accepted with conditions: ____________________  ☐ Not accepted |
| Accepted by | [Name], [Position], Philippine Cultural College  Signature: __________ Date: __________ |
| Noted by | [Name of adviser], Capstone Adviser  Signature: __________ Date: __________ |
| Prepared by | Compas, Mark Lester J.; Gañola, Shierrellane Mae M.; Magallanes, Jean L.; Rey, Quinjoa D.; Siguen, Jeremie Brandon R. |
