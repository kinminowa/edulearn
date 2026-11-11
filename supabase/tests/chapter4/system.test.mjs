// Section 4.4.3 System Testing (local part). Run from supabase/: npm run test:chapter4
// The complete server side (all migrations, security rules, server functions, the real
// student-api Edge Function and the game engine) runs locally. Live-site checks are in
// tools/chapter4/live-checks.mjs and tools/chapter4/browser-check.mjs.
import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { createDatabase, rejectsWith, studentApi, tf } from './harness.mjs';
import { catalogForGrade, createEngine } from '../../functions/_shared/engine.mjs';

let h, api, cls, otherCls;
const correctFor = id => createEngine(catalogForGrade(5)).interactions.find(i => i.id === id).question.correctIndex;
before(async () => {
  h = await createDatabase([['Admin', 'admin'], ['Teacher', 'teacher'], ['OtherTeacher', 'teacher']]);
  cls = await h.createClass('Teacher', 5, 'Rizal');
  otherCls = await h.createClass('OtherTeacher', 5, 'Mabini');
  api = await studentApi(h);
});
after(() => h.close());

// ---------------- Functional ----------------
test('ST-01 Functional: whole process from admin set-up to the student seeing the returned grade', async () => {
  // Admin: class (before) and student roster entry with passcode
  const issued = await h.as('Admin', () => h.rpc('provision_student', [cls.classId, 'Ana Reyes', 'ST-0001']));
  // Teacher: lesson and quiz
  const { lessonId } = await h.as('Teacher', () => h.rpc('publish_text_lesson', [cls.classId, 'Aralin 1', 'Ang Katipunan ay...', null, 'published']));
  const { workId } = await h.publishQuiz('Teacher', cls.classId, 'Pagsusulit 1', [tf('Itinatag ang Katipunan noong 1892.', 0, 1)]);
  // Student: join, play Day 1, read the lesson, take the quiz
  await h.addUser('Ana', 'student');
  assert.equal((await h.as('Ana', () => h.rpc('join_student', ['ST-0001', issued.code]))).error, undefined);
  const track = await api('Ana', { action: 'getStudentQuestTrack' });
  const trackId = track.body.state.trackId, mission = track.body.curriculum.markahan.venues[0].days[0].interactions[0];
  assert.equal((await api('Ana', { action: 'studentAction', data: { actionId: 'st01-char', action: 'chooseCharacter', payload: { id: 'andres', _trackId: trackId } } })).status, 200);
  assert.equal((await api('Ana', { action: 'studentAction', data: { actionId: 'st01-a', action: 'answerLearning', payload: { id: mission.id, choice: correctFor(mission.id), _trackId: trackId } } })).status, 200);
  assert.equal((await api('Ana', { action: 'studentAction', data: { actionId: 'st01-c', action: 'completeDay', payload: { _trackId: trackId } } })).status, 200);
  await h.as('Ana', () => h.rpc('record_lesson_read', [lessonId]));
  await h.as('Ana', () => h.rpc('begin_student_activity', [workId, false]));
  await h.as('Ana', () => h.rpc('submit_student_activity', [workId, [0], '']));
  // Teacher: sees progress, adds feedback; student sees the returned grade
  const [sub] = await h.query('select id from public.submissions where work_id=$1', [workId]);
  await h.as('Teacher', () => h.rpc('return_submission', [sub.id, 1, 'Mahusay!']));
  const ws = await h.as('Teacher', () => h.rpc('teacher_workspace', []));
  const ana = ws.students.find(s => s.student_number === 'ST-0001');
  assert.deepEqual([ana.summary.completedDays, ana.summary.xp, ana.lessonReads], [1, 20, 1]);
  const item = (await h.as('Ana', () => h.rpc('get_student_classroom', []))).items.find(i => i.id === workId);
  assert.deepEqual([item.status, item.score, item.maxScore, item.feedback], ['Returned', 1, 1, 'Mahusay!']);
});

// ---------------- Security ----------------
test("ST-02 Security: SQL injection (' OR '1'='1) in the student sign-in (student number and passcode) is rejected", async () => {
  await h.addUser('Intruder', 'student');
  for (const [number, code] of [["' OR '1'='1", "' OR '1'='1"], ["ST-0001' --", 'AAAAAA'], ['ST-0001', "'; DELETE FROM public.roster; --"]]) {
    const r = await h.as('Intruder', () => h.rpc('join_student', [number, code]));
    assert.ok(['invalid_code', 'rate_limited'].includes(r.error), JSON.stringify(r));
  }
  assert.equal((await h.query('select count(*)::int n from public.enrollments where user_id=$1', [h.ids.Intruder]))[0].n, 0);
  assert.equal((await h.query("select count(*)::int n from public.roster where student_number='ST-0001'"))[0].n, 1, 'roster intact');
});

test('ST-03 Security: SQL injection typed into lesson, announcement and comment fields is saved as plain text only', async () => {
  const attack = "x'); DROP TABLE public.roster; --";
  const { lessonId } = await h.as('Teacher', () => h.rpc('publish_text_lesson', [cls.classId, attack, attack, null, 'published']));
  await h.as('Teacher', () => h.rpc('publish_announcement', [cls.classId, attack, attack]));
  const posted = await h.as('Ana', () => h.rpc('post_class_comment', [null, attack, null]));
  const [lesson] = await h.query('select title from public.lessons where id=$1', [lessonId]);
  assert.deepEqual([lesson.title, posted.body], [attack, attack]);
  assert.ok((await h.query("select to_regclass('public.roster') as t"))[0].t, 'roster table still exists');
});

test('ST-04 Security: teacher and student accounts calling administrator functions directly (bypassing the menu/URL) are denied', async () => {
  const studentId = (await h.query("select id from public.roster where student_number='ST-0001'"))[0].id;
  const adminCalls = [['create_class', [h.ids.Teacher, 6, 'X']], ['provision_student', [cls.classId, 'X', 'ST-9999']],
    ['deactivate_student', [studentId]], ['save_school_settings', ['X', '2026-2027', 'a@example.test']]];
  for (const who of ['Teacher', 'Ana']) for (const [fn, args] of adminCalls) {
    await rejectsWith(h.as(who, () => h.rpc(fn, args)), '42501');
  }
  await rejectsWith(h.as('Ana', () => h.rpc('publish_text_lesson', [cls.classId, 'X', 'Body', null, 'published'])), '42501');
});

test("ST-05 Security: a student cannot read classmates' progress, scores or the quiz answer keys", async () => {
  await h.enrollStudent('Ben', cls.classId, 'ST-0002');
  const anaId = (await h.query("select id from public.roster where student_number='ST-0001'"))[0].id;
  await h.as('Ben', async () => {
    assert.deepEqual(await h.query('select * from public.student_progress where student_id=$1', [anaId]), []);
    assert.deepEqual(await h.query('select * from public.submissions where student_id=$1', [anaId]), []);
    await rejectsWith(h.query('select * from private.classwork_questions'), '42501');
  });
  const [work] = await h.query("select id from public.classwork where title='Pagsusulit 1'");
  const started = await h.as('Ben', () => h.rpc('begin_student_activity', [work.id, false]));
  assert.equal(JSON.stringify(started.questions).includes('correctIndex'), false, 'answer key not sent to the app');
});

test("ST-06 Security: a teacher cannot see or change another teacher's class, students or submissions", async () => {
  const ws = await h.as('OtherTeacher', () => h.rpc('teacher_workspace', []));
  assert.equal(ws.students.some(s => s.class_id === cls.classId), false);
  assert.equal(ws.submissions.length, 0);
  const [sub] = await h.query('select id from public.submissions limit 1');
  await rejectsWith(h.as('OtherTeacher', () => h.rpc('return_submission', [sub.id, 0, 'x'])), '42501');
  const anaId = (await h.query("select id from public.roster where student_number='ST-0001'"))[0].id;
  await rejectsWith(h.as('OtherTeacher', () => h.rpc('save_attendance', [cls.classId, '2026-11-10', [{ studentId: anaId, status: 'absent' }]])), '42501');
});

test('ST-07 Security: requests without a valid sign-in, or with a wrong method, are refused by student-api', async () => {
  assert.equal((await api(null, { action: 'getStudentQuestTrack' })).status, 401);
  assert.equal((await api('NoSuchUser', { action: 'getStudentQuestTrack' })).status, 401);
  assert.equal((await api('Ana', null, 'GET')).status, 405);
  const tooBig = await api('Ana', { action: 'studentAction', data: { actionId: 'big', action: 'setName', payload: { name: 'x'.repeat(2000) } } });
  assert.equal(tooBig.status, 400);
});

test('ST-08 Security: a new student cannot choose a character that is still locked (e.g. Melchora, Level 25) by calling the server directly', async () => {
  await h.enrollStudent('Newbie', cls.classId, 'ST-0003');
  const trackId = (await api('Newbie', { action: 'getStudentQuestTrack' })).body.state.trackId;
  const r = await api('Newbie', { action: 'studentAction', data: { actionId: 'st08', action: 'chooseCharacter', payload: { id: 'melchora', _trackId: trackId } } });
  assert.equal(r.status, 400, `server answered ${r.status}; characterId=${r.body?.state?.characterId}`);
});

// Performance is measured on the live site (tools/chapter4/live-checks.mjs). The embedded test
// database is a single connection inside Node, so its timings would not represent the live server.

// ---------------- Reliability ----------------
test('ST-09 Reliability: 300 game actions by 5 students (normal pace) are all saved without error or data loss', async () => {
  const students = ['R0', 'R1', 'R2', 'R3', 'R4'];
  for (const [i, s] of students.entries()) await h.enrollStudent(s, otherCls.classId, `ST-R00${i}`);
  let trackId; // the app opens the quest track first, as each student does here
  for (const s of students) trackId = (await api(s, { action: 'getStudentQuestTrack' })).body.state.trackId;
  const revision = async s => (await h.query("select coalesce((select p.revision from public.student_progress p where p.student_id=r.id),0)::int v from public.roster r where r.auth_user_id=$1", [h.ids[s]]))[0].v;
  const before = {}; for (const s of students) before[s] = await revision(s);
  let failures = 0;
  for (let i = 0; i < 60; i++) for (const s of students) {
    const r = await api(s, { action: 'studentAction', data: { actionId: `rel-${i}`, action: 'setName', payload: { name: `${s} ${i}`, _trackId: trackId } } });
    if (r.status !== 200) failures++;
  }
  const saved = []; for (const s of students) saved.push((await revision(s)) - before[s]);
  const names = (await h.query("select r.student_number, p.state->>'name' n from public.student_progress p join public.roster r on r.id=p.student_id where r.student_number like 'ST-R00%' order by 1")).map(x => x.n);
  console.log(`ST-09 RESULT actions=300 failures=${failures} saved=${saved.join('+')}`);
  assert.deepEqual([failures, saved, names], [0, [60, 60, 60, 60, 60], ['R0 59', 'R1 59', 'R2 59', 'R3 59', 'R4 59']]);
});

test('ST-10 Reliability: a flood of requests (121 actions in one minute) is refused politely and saved data stays correct', async () => {
  await h.enrollStudent('Flood', otherCls.classId, 'ST-F001');
  const trackId = (await api('Flood', { action: 'getStudentQuestTrack' })).body.state.trackId;
  const statuses = [];
  for (let i = 1; i <= 121; i++) statuses.push((await api('Flood', { action: 'studentAction', data: { actionId: `flood-${i}`, action: 'setName', payload: { name: `Flood ${i}`, _trackId: trackId } } })).status);
  const [row] = await h.query("select p.state->>'name' n from public.student_progress p join public.roster r on r.id=p.student_id where r.student_number='ST-F001'");
  assert.deepEqual([statuses.slice(0, 120).every(s => s === 200), statuses[120], row.n], [true, 429, 'Flood 120']);
});
