// Section 4.4.1 Unit Testing (server side). Run from supabase/: npm run test:chapter4
// Each test is one row of the unit test table. Test names start with the case ID.
import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { createDatabase, rejectsWith, tf, mc } from './harness.mjs';
import { createEngine, catalogForGrade } from '../../functions/_shared/engine.mjs';

let h, classA, classB;
before(async () => {
  h = await createDatabase([['Admin', 'admin'], ['Teacher', 'teacher'], ['OtherTeacher', 'teacher']]);
  classA = await h.createClass('Teacher', 5, 'Rizal');
  classB = await h.createClass('OtherTeacher', 6, 'Mabini');
  await h.enrollStudent('Ana', classA.classId, 'UT-0001');
});
after(() => h.close());

// ---------- Module 1: Login and Access Control ----------
test('UT-01 private.is_admin(): active administrator account is recognised as admin', async () => {
  const value = await h.as('Admin', async () => (await h.query('select private.is_admin() as v'))[0].v);
  assert.equal(value, true);
});
test('UT-02 private.is_admin(): teacher account is not given admin rights', async () => {
  const value = await h.as('Teacher', async () => (await h.query('select private.is_admin() as v'))[0].v);
  assert.equal(value, false);
});
test('UT-03 private.is_teacher(): deactivated teacher account loses teacher access', async () => {
  await h.addUser('Disabled', 'teacher');
  await h.query('update public.profiles set active=false where user_id=$1', [h.ids.Disabled]);
  const value = await h.as('Disabled', async () => (await h.query('select private.is_teacher() as v'))[0].v);
  assert.equal(value, false);
});
test('UT-04 private.enforce_active_session(): signed-out (ended) session is refused', async () => {
  await h.addUser('Ended', 'teacher');
  await h.as('Ended', async () => {
    await db_reset(); await h.query('delete from auth.sessions where id=$1', [h.ids.Ended]);
    await h.db.exec('set role authenticated');
    await rejectsWith(h.query('select private.enforce_active_session()'), '42501');
  });
});
async function db_reset() { await h.db.exec('reset role'); }

// ---------- Module 2: Student Enrollment ----------
test('UT-05 join_student(): correct student number and 6-character passcode joins the class', async () => {
  await h.addUser('Ben', 'student');
  const issued = await h.as('Admin', () => h.rpc('provision_student', [classA.classId, 'Ben Santos', 'UT-0002']));
  const joined = await h.as('Ben', () => h.rpc('join_student', ['UT-0002', issued.code]));
  assert.equal(joined.error, undefined, JSON.stringify(joined));
  assert.equal(joined.classId, classA.classId);
});
test('UT-06 join_student(): wrong passcode is refused', async () => {
  await h.addUser('Carlo', 'student');
  await h.as('Admin', () => h.rpc('provision_student', [classA.classId, 'Carlo Reyes', 'UT-0003']));
  const joined = await h.as('Carlo', () => h.rpc('join_student', ['UT-0003', 'ZZZZZZ']));
  assert.equal(joined.error, 'invalid_code');
});
test('UT-07 join_student(): 5-character passcode (one below the required 6) is refused', async () => {
  const joined = await h.as('Carlo', () => h.rpc('join_student', ['UT-0003', 'ABCDE']));
  assert.equal(joined.error, 'invalid_code');
});
test('UT-08 join_student(): passcode typed in lowercase with a dash and spaces is still accepted', async () => {
  await h.addUser('Dina', 'student');
  const issued = await h.as('Admin', () => h.rpc('provision_student', [classA.classId, 'Dina Cruz', 'UT-0004']));
  const typed = ` ${issued.code.slice(0, 3).toLowerCase()}-${issued.code.slice(3).toLowerCase()} `;
  const joined = await h.as('Dina', () => h.rpc('join_student', [' ut-0004 ', typed]));
  assert.equal(joined.error, undefined, JSON.stringify(joined));
});
test('UT-09 join_student(): 6th join attempt within one minute is blocked (limit is 5)', async () => {
  await h.addUser('Guesser', 'student');
  const results = [];
  for (let i = 0; i < 6; i++) results.push((await h.as('Guesser', () => h.rpc('join_student', ['UT-0003', 'QQQQQQ']))).error);
  assert.deepEqual(results, ['invalid_code', 'invalid_code', 'invalid_code', 'invalid_code', 'invalid_code', 'rate_limited']);
});

// ---------- Module 3: Teacher Management ----------
test('UT-10 server_create_teacher_profile(): administrator creates a teacher profile', async () => {
  // The staff-admin Edge Function first creates the Auth account (role teacher); this function adds the profile.
  await h.addUser('NewTeacher', 'teacher');
  await h.query('delete from public.profiles where user_id=$1', [h.ids.NewTeacher]);
  await h.server(() => h.rpc('server_create_teacher_profile', [h.ids.Admin, h.ids.NewTeacher, 'Bb. Lopez', 'newteacher@example.test']));
  const [row] = await h.query('select role, active, display_name from public.profiles where user_id=$1', [h.ids.NewTeacher]);
  assert.deepEqual(row, { role: 'teacher', active: true, display_name: 'Bb. Lopez' });
});
test('UT-11 server_create_teacher_profile(): a teacher cannot create staff accounts', async () => {
  await h.addUser('Target', 'teacher');
  await h.query('delete from public.profiles where user_id=$1', [h.ids.Target]);
  await rejectsWith(h.server(() => h.rpc('server_create_teacher_profile', [h.ids.Teacher, h.ids.Target, 'X', 'target@example.test'])), '42501');
});
test('UT-12 server_set_teacher_status(): disabling a teacher marks the profile inactive', async () => {
  await h.server(() => h.rpc('server_set_teacher_status', [h.ids.Admin, h.ids.NewTeacher, true]));
  const [row] = await h.query('select active from public.profiles where user_id=$1', [h.ids.NewTeacher]);
  assert.equal(row.active, false);
});
test('UT-13 save_my_bio(): bio of 300 characters is saved, 301 characters is refused', async () => {
  await h.as('Teacher', () => h.rpc('save_my_bio', ['a'.repeat(300)]));
  await assert.rejects(h.as('Teacher', () => h.rpc('save_my_bio', ['a'.repeat(301)])));
});

// ---------- Module 4: Class Management ----------
test('UT-14 create_class(): Grade 4 class gets a unique class code', async () => {
  const created = await h.createClass('Teacher', 4, 'Bonifacio');
  assert.match(created.classCode, /^BONI-4[A-Z]$/);
});
test('UT-15 create_class(): Grade 7 (outside Grades 4 to 6) is refused', async () => {
  await rejectsWith(h.createClass('Teacher', 7, 'Luna'), '23514');
});
test('UT-16 create_class(): section name of 60 characters is accepted, 61 is refused', async () => {
  await h.createClass('Teacher', 6, 'S'.repeat(60));
  await rejectsWith(h.createClass('Teacher', 6, 'S'.repeat(61)), '23514');
});
test('UT-17 request_class(): teacher requests a Grade 6 class; request is pending', async () => {
  const { requestId } = await h.as('Teacher', () => h.rpc('request_class', [6, 'Jacinto', 'Araling Panlipunan', 'New section']));
  const [row] = await h.query('select status from public.class_requests where id=$1', [requestId]);
  assert.equal(row.status, 'pending');
});
test('UT-18 decline_class_request(): admin declines with a reason; reason and teacher note are kept', async () => {
  const { requestId } = await h.as('Teacher', () => h.rpc('request_class', [5, 'Silang', 'Araling Panlipunan', 'Teacher note']));
  await h.as('Admin', () => h.rpc('decline_class_request', [requestId, 'Section already exists']));
  const [row] = await h.query('select status, note, decision_note from public.class_requests where id=$1', [requestId]);
  assert.deepEqual(row, { status: 'declined', note: 'Teacher note', decision_note: 'Section already exists' });
});

// ---------- Module 5: Student Roster ----------
test('UT-19 provision_student(): valid student gets a passcode that expires in 7 days', async () => {
  const issued = await h.as('Admin', () => h.rpc('provision_student', [classA.classId, 'Ella Garcia', 'UT-0005']));
  assert.match(issued.code, /^[A-Z2-9]{6}$/);
  assert.equal(issued.expiresInDays, 7);
});
test('UT-20 provision_student(): student number typed as " ut-0006 " is saved as "UT-0006"', async () => {
  const issued = await h.as('Admin', () => h.rpc('provision_student', [classA.classId, 'Fe Mendoza', ' ut-0006 ']));
  assert.equal(issued.studentNumber, 'UT-0006');
});
test('UT-21 provision_student(): 20-character student number accepted, 21 characters refused', async () => {
  const ok = await h.as('Admin', () => h.rpc('provision_student', [classA.classId, 'Gil Tan', 'A'.repeat(20)]));
  const bad = await h.as('Admin', () => h.rpc('provision_student', [classA.classId, 'Gil Tan', 'B'.repeat(21)]));
  assert.equal(ok.error, undefined);
  assert.equal(bad.error, 'invalid_student');
});
test('UT-22 provision_student(): duplicate student number is refused', async () => {
  const dup = await h.as('Admin', () => h.rpc('provision_student', [classA.classId, 'Other Name', 'UT-0005']));
  assert.equal(dup.error, 'student_number_exists');
});
test('UT-23 provision_student(): blank student name is refused', async () => {
  const blank = await h.as('Admin', () => h.rpc('provision_student', [classA.classId, '   ', 'UT-0007']));
  assert.equal(blank.error, 'invalid_student');
});

// ---------- Module 6: Lessons and Announcements ----------
test('UT-24 publish_text_lesson(): teacher publishes a text lesson to own class', async () => {
  const { lessonId } = await h.as('Teacher', () => h.rpc('publish_text_lesson', [classA.classId, 'Aralin 1', 'Ang Katipunan...', null, 'published']));
  assert.ok(lessonId);
});
test('UT-25 publish_text_lesson(): empty lesson body is refused', async () => {
  await rejectsWith(h.as('Teacher', () => h.rpc('publish_text_lesson', [classA.classId, 'Aralin 2', '   ', null, 'published'])), '22023');
});
test("UT-26 publish_text_lesson(): teacher cannot publish to another teacher's class", async () => {
  await rejectsWith(h.as('Teacher', () => h.rpc('publish_text_lesson', [classB.classId, 'X', 'Body', null, 'published'])), '42501');
});
test('UT-27 publish_announcement(): 200-character title accepted, 201 characters refused', async () => {
  await h.as('Teacher', () => h.rpc('publish_announcement', [classA.classId, 'T'.repeat(200), 'Paalala']));
  await rejectsWith(h.as('Teacher', () => h.rpc('publish_announcement', [classA.classId, 'T'.repeat(201), 'Paalala'])), '23514');
});

// ---------- Module 7: Classwork, Submissions and Grading ----------
test('UT-28 save_classwork(): quiz of 2 questions worth 1 and 2 points totals 3 points', async () => {
  await h.publishQuiz('Teacher', classA.classId, 'Quiz 1', [tf('Q1', 0, 1), tf('Q2', 1, 2)]);
  const [row] = await h.query("select points from public.classwork where title='Quiz 1'");
  assert.equal(row.points, 3);
});
test('UT-29 save_classwork(): quiz with no questions is refused', async () => {
  await rejectsWith(h.publishQuiz('Teacher', classA.classId, 'Empty', []), '22023');
});
test('UT-30 save_classwork(): 100 questions accepted (maximum), 101 questions refused', async () => {
  await h.publishQuiz('Teacher', classA.classId, 'Long quiz', Array.from({ length: 100 }, (_, i) => tf(`Q${i}`)));
  await rejectsWith(h.publishQuiz('Teacher', classA.classId, 'Too long', Array.from({ length: 101 }, (_, i) => tf(`Q${i}`))), '22023');
});
test('UT-31 save_classwork(): answer key pointing to a choice that does not exist is refused', async () => {
  await rejectsWith(h.publishQuiz('Teacher', classA.classId, 'Bad key', [mc('Q', ['A', 'B', 'C'], 3)]), '22023');
});
test('UT-32 return_submission(): score equal to the maximum is saved; above maximum or below 0 is refused', async () => {
  const { workId } = await h.publishQuiz('Teacher', classA.classId, 'Graded quiz', [tf('Q1', 0, 5)]);
  await h.as('Ana', () => h.rpc('begin_student_activity', [workId, false]));
  await h.as('Ana', () => h.rpc('submit_student_activity', [workId, [1], '']));
  const [sub] = await h.query('select id from public.submissions where work_id=$1', [workId]);
  await h.as('Teacher', () => h.rpc('return_submission', [sub.id, 5, 'Magaling']));
  await rejectsWith(h.as('Teacher', () => h.rpc('return_submission', [sub.id, 6, ''])), '23514');
  await rejectsWith(h.as('Teacher', () => h.rpc('return_submission', [sub.id, -1, ''])), '23514');
  const [saved] = await h.query('select score, status from public.submissions where id=$1', [sub.id]);
  assert.deepEqual(saved, { score: 5, status: 'returned' });
});

// ---------- Module 8: Attendance and Reminders ----------
// Test-data lookups run with the test runner's own rights, before switching to the teacher.
const today = async () => (await h.query("select private.school_today()::text as d"))[0].d;
const rosterId = async number => (await h.query('select id from public.roster where student_number=$1', [number]))[0].id;
test('UT-33 save_attendance(): marking a student "present" for today is saved', async () => {
  const day = await today(), id = await rosterId('UT-0001');
  const saved = await h.as('Teacher', () => h.rpc('save_attendance', [classA.classId, day, [{ studentId: id, status: 'present' }]]));
  assert.equal(saved.saved, 1);
});
test('UT-34 save_attendance(): status "sick" (not one of the four allowed) is refused', async () => {
  const day = await today(), id = await rosterId('UT-0001');
  await rejectsWith(h.as('Teacher', () => h.rpc('save_attendance', [classA.classId, day, [{ studentId: id, status: 'sick' }]])), '22023');
});
test('UT-35 save_attendance(): attendance for tomorrow (future day) is refused', async () => {
  const tomorrow = (await h.query("select (private.school_today()+1)::text as d"))[0].d, id = await rosterId('UT-0001');
  await rejectsWith(h.as('Teacher', () => h.rpc('save_attendance', [classA.classId, tomorrow, [{ studentId: id, status: 'present' }]])), '22023');
});
test('UT-36 save_attendance(): remark of 200 characters accepted, 201 characters refused', async () => {
  const id = await rosterId('UT-0001'), day = await today();
  await h.as('Teacher', () => h.rpc('save_attendance', [classA.classId, day, [{ studentId: id, status: 'late', remark: 'r'.repeat(200) }]]));
  await rejectsWith(h.as('Teacher', () => h.rpc('save_attendance', [classA.classId, day, [{ studentId: id, status: 'late', remark: 'r'.repeat(201) }]])), '22023');
});
test('UT-37 send_reminder(): 500-character reminder sent; empty and 501-character reminders refused', async () => {
  const id = await rosterId('UT-0001');
  const sent = await h.as('Teacher', () => h.rpc('send_reminder', [classA.classId, [id], 'm'.repeat(500), null]));
  assert.equal(sent.sent, 1);
  await rejectsWith(h.as('Teacher', () => h.rpc('send_reminder', [classA.classId, [id], '   ', null])), '22023');
  await rejectsWith(h.as('Teacher', () => h.rpc('send_reminder', [classA.classId, [id], 'm'.repeat(501), null])), '22023');
});

// ---------- Module 9: Game Progress (server game engine) ----------
const engine = createEngine(catalogForGrade(5));
const firstDay = engine.days[0];
const mission = firstDay.interactions[0];
test('UT-38 applyAction("chooseCharacter"): valid character "andres" is saved', () => {
  const { state } = engine.applyAction(engine.initial('Ana'), 'chooseCharacter', { id: 'andres' });
  assert.equal(state.characterId, 'andres');
});
test('UT-39 applyAction("chooseCharacter"): unknown character id is refused', () => {
  assert.throws(() => engine.applyAction(engine.initial('Ana'), 'chooseCharacter', { id: 'spiderman' }), /Unknown character/);
});
test('UT-40 applyAction("setName"): 40-character name accepted; 41 characters and blank name refused', () => {
  assert.equal(engine.applyAction(engine.initial(), 'setName', { name: 'N'.repeat(40) }).state.name.length, 40);
  assert.throws(() => engine.applyAction(engine.initial(), 'setName', { name: 'N'.repeat(41) }));
  assert.throws(() => engine.applyAction(engine.initial(), 'setName', { name: '   ' }));
});
test('UT-41 applyAction("answerLearning"): correct answer is marked correct and earns 20 XP', () => {
  const r = engine.applyAction(engine.initial(), 'answerLearning', { id: mission.id, choice: mission.question.correctIndex });
  assert.equal(r.correct, true);
  assert.equal(r.summary.xp, 20);
});
test('UT-42 applyAction("answerLearning"): wrong answer is marked wrong and earns 0 XP', () => {
  const wrong = (mission.question.correctIndex + 1) % mission.question.answers.length;
  const r = engine.applyAction(engine.initial(), 'answerLearning', { id: mission.id, choice: wrong });
  assert.equal(r.correct, false);
  assert.equal(r.summary.xp, 0);
});
test('UT-43 applyAction("completeDay"): finishing a day before answering its mission is refused', () => {
  assert.throws(() => engine.applyAction(engine.initial(), 'completeDay', {}), /Complete the discoveries first/);
});
test('UT-44 applyAction("useHint"): 3 hints allowed per 12 hours; the 4th hint is refused (boundary)', () => {
  // Each mission has 3 choices, so one mission gives at most 2 hints; the 3rd hint is used on Day 2.
  const t = 1000, step = (s, a, p) => engine.applyAction(s, a, p, t).state;
  let s = step(engine.initial(), 'useHint', { id: mission.id });
  s = step(s, 'useHint', { id: mission.id });
  s = step(s, 'answerLearning', { id: mission.id, choice: mission.question.correctIndex });
  s = step(s, 'completeDay', {});
  const day2 = engine.days[1], mission2 = day2.interactions[0];
  s = step(s, 'arriveDay', { id: day2.id });
  s = step(s, 'useHint', { id: mission2.id });
  assert.equal(s.hints.remaining, 0);
  assert.throws(() => engine.applyAction(s, 'useHint', { id: mission2.id }, t), /All three hints used/);
});

// ---------- Module 10: Comments and Notifications ----------
test('UT-45 post_class_comment(): student comment is saved with extra spaces removed', async () => {
  const posted = await h.as('Ana', () => h.rpc('post_class_comment', [null, '  Kailan po ang quiz?  ', null]));
  assert.equal(posted.body, 'Kailan po ang quiz?');
});
test('UT-46 post_class_comment(): blank comment is refused', async () => {
  await rejectsWith(h.as('Ana', () => h.rpc('post_class_comment', [null, '    ', null])), '22023');
});
test('UT-47 post_class_comment(): 1,000-character comment accepted, 1,001 characters refused', async () => {
  await h.as('Teacher', () => h.rpc('post_class_comment', [classA.classId, 'c'.repeat(1000), null]));
  await rejectsWith(h.as('Teacher', () => h.rpc('post_class_comment', [classA.classId, 'c'.repeat(1001), null])), '22023');
});
test('UT-48 post_class_comment(): 11th comment within one minute is blocked (limit is 10)', async () => {
  await h.enrollStudent('Chatty', classA.classId, 'UT-0099');
  let blocked = null;
  for (let i = 1; i <= 11; i++) {
    try { await h.as('Chatty', () => h.rpc('post_class_comment', [null, `Comment ${i}`, null])); }
    catch (e) { blocked = { at: i, code: e.code }; break; }
  }
  assert.deepEqual(blocked, { at: 11, code: '53400' }); // 53400 = limit exceeded
});

// ---------- Module 11: Progress Monitoring and Reports ----------
test('UT-49 summarize(): after one completed day, progress shows 1 of 120 days and 20 XP', () => {
  let s = engine.applyAction(engine.initial(), 'answerLearning', { id: mission.id, choice: mission.question.correctIndex }).state;
  const r = engine.applyAction(s, 'completeDay', {});
  assert.equal(r.summary.completedDays, 1);
  assert.equal(r.summary.totalDays, 120);
  assert.equal(r.summary.xp, 20);
});
test('UT-50 summarize(): new student starts at 0 days, 0 XP and Quarter 1 not complete', () => {
  const s = engine.summarize(engine.initial('New'));
  assert.deepEqual([s.completedDays, s.xp, s.quarterProgress[0].completed, s.yearComplete], [0, 0, false, false]);
});
test('UT-51 teacher_workspace(): non-teacher (student) cannot open the teacher progress view', async () => {
  await rejectsWith(h.as('Ana', () => h.rpc('teacher_workspace', [])), '42501');
});
