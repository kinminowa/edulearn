// Section 4.4.2 Integration Testing. Run from supabase/: npm run test:chapter4
// Modules are combined one at a time (incremental, bottom-up), and the data passed between
// them is checked directly in the database tables. Test names start with the case ID.
import { before, after, test } from 'node:test';
import assert from 'node:assert/strict';
import { createDatabase, rejectsWith, studentApi, tf } from './harness.mjs';
import { catalogForGrade, createEngine } from '../../functions/_shared/engine.mjs';

let h, api, classA, classB;
const rosterId = async number => (await h.query('select id from public.roster where student_number=$1', [number]))[0].id;
before(async () => {
  h = await createDatabase([['Admin', 'admin'], ['Teacher', 'teacher'], ['OtherTeacher', 'teacher']]);
  classA = await h.createClass('Teacher', 5, 'Rizal');
  classB = await h.createClass('OtherTeacher', 5, 'Mabini');
  api = await studentApi(h);
});
after(() => h.close());

test('IT-01 Login and Access Control + Admin, Teacher and Student portals: each role reaches only its own functions', async () => {
  await h.enrollStudent('Ana', classA.classId, 'IT-0001');
  // Admin portal function
  assert.ok((await h.createClass('Teacher', 6, 'Luna')).classId);
  await rejectsWith(h.as('Teacher', () => h.rpc('create_class', [h.ids.Teacher, 6, 'X'])), '42501');
  await rejectsWith(h.as('Ana', () => h.rpc('create_class', [h.ids.Teacher, 6, 'X'])), '42501');
  // Teacher portal function
  assert.ok(await h.as('Teacher', () => h.rpc('teacher_workspace', [])));
  await rejectsWith(h.as('Ana', () => h.rpc('teacher_workspace', [])), '42501');
  // Student app function
  assert.equal((await h.as('Ana', () => h.rpc('get_student_classroom', []))).className, 'Grade 5 - Rizal');
  await rejectsWith(h.as('Teacher', () => h.rpc('get_student_classroom', [])), '42501');
});

test('IT-02 Class Management + Teacher Management: approved class request creates the class for that teacher', async () => {
  const { requestId } = await h.as('Teacher', () => h.rpc('request_class', [4, 'Silang', 'Araling Panlipunan', 'Bagong seksyon']));
  await h.as('Admin', () => h.rpc('approve_class_request', [requestId, null, null, null, null]));
  const [request] = await h.query('select status, class_id from public.class_requests where id=$1', [requestId]);
  const [cls] = await h.query('select teacher_id, grade_level, section, class_code from public.classes where id=$1', [request.class_id]);
  assert.equal(request.status, 'approved');
  assert.deepEqual([cls.teacher_id, cls.grade_level, cls.section], [h.ids.Teacher, 4, 'Silang']);
  const workspace = await h.as('Teacher', () => h.rpc('teacher_workspace', []));
  assert.ok(workspace.classes.some(c => c.id === request.class_id), 'class appears in the teacher portal');
});

test('IT-03 Student Roster + Student Enrollment: student added by the admin joins and is linked to the class', async () => {
  const issued = await h.enrollStudent('Ben', classA.classId, 'IT-0002');
  const [roster] = await h.query('select auth_user_id, class_id from public.roster where id=$1', [issued.studentId]);
  const [enrollment] = await h.query('select student_id, active from public.enrollments where user_id=$1', [h.ids.Ben]);
  const [profile] = await h.query('select role, display_name from public.profiles where user_id=$1', [h.ids.Ben]);
  assert.deepEqual([roster.auth_user_id, roster.class_id], [h.ids.Ben, classA.classId]);
  assert.deepEqual(enrollment, { student_id: issued.studentId, active: true });
  assert.deepEqual(profile, { role: 'student', display_name: 'Synthetic Ben' });
});

test('IT-04 Game Progress (student app + student-api + game engine + database): answering and finishing Day 1 is saved', async () => {
  const track = await api('Ana', { action: 'getStudentQuestTrack' });
  assert.equal(track.status, 200);
  const trackId = track.body.state.trackId;
  const day1 = track.body.curriculum.markahan.venues[0].days[0];
  const mission = day1.interactions[0];
  const correct = createEngine(catalogForGrade(5)).interactions.find(i => i.id === mission.id).question.correctIndex;
  const answered = await api('Ana', { action: 'studentAction', data: { actionId: 'it04-answer', action: 'answerLearning',
    payload: { id: mission.id, choice: correct, _trackId: trackId } } });
  assert.equal(answered.status, 200);
  assert.equal(answered.body.correct, true);
  const done = await api('Ana', { action: 'studentAction', data: { actionId: 'it04-complete', action: 'completeDay', payload: { _trackId: trackId } } });
  assert.equal(done.status, 200);
  const [row] = await h.query('select revision, summary from public.student_progress where student_id=$1', [await rosterId('IT-0001')]);
  assert.equal(row.summary.completedDays, 1);
  assert.equal(row.summary.xp, 20);
  assert.ok(row.revision >= 3, `revision ${row.revision}`);
});

test('IT-05 Game Progress + Progress Monitoring: teacher portal shows the XP and days the student earned', async () => {
  const workspace = await h.as('Teacher', () => h.rpc('teacher_workspace', []));
  const ana = workspace.students.find(s => s.student_number === 'IT-0001');
  assert.deepEqual([ana.summary.completedDays, ana.summary.xp], [1, 20]);
});

test('IT-06 Game Progress + database (repeated request): the same action sent twice is saved once', async () => {
  const trackId = (await api('Ana', { action: 'getStudentQuestTrack' })).body.state.trackId;
  const progress = async () => (await h.query('select revision, summary from public.student_progress where student_id=$1', [await rosterId('IT-0001')]))[0];
  const before = await progress();
  const again = await api('Ana', { action: 'studentAction', data: { actionId: 'it04-complete', action: 'completeDay', payload: { _trackId: trackId } } });
  assert.equal(again.status, 200);
  const after = await progress();
  assert.deepEqual([after.revision, after.summary.xp, after.summary.completedDays], [before.revision, 20, 1]);
});

test('IT-16 Game Progress + database: opening the quest track when nothing changed does not save again', async () => {
  // student-api skips the write when the stored catalog and state are unchanged (audit item F-09).
  const studentId = await rosterId('IT-0002');
  await api('Ben', { action: 'getStudentQuestTrack' });
  const before = (await h.query('select revision from public.student_progress where student_id=$1', [studentId]))[0].revision;
  for (let i = 0; i < 3; i++) assert.equal((await api('Ben', { action: 'getStudentQuestTrack' })).status, 200);
  const after = (await h.query('select revision from public.student_progress where student_id=$1', [studentId]))[0].revision;
  assert.equal(after, before, `3 unchanged opens raised the saved revision from ${before} to ${after}`);
});

test('IT-07 Student Roster + Student Enrollment + Game Progress: new passcode moves the student to a new phone with progress kept', async () => {
  const studentId = await rosterId('IT-0001');
  const issued = await h.as('Teacher', () => h.rpc('issue_student_code', [studentId]));
  await h.addUser('AnaNewPhone', 'student');
  const joined = await h.as('AnaNewPhone', () => h.rpc('join_student', ['IT-0001', issued.code]));
  assert.equal(joined.error, undefined, JSON.stringify(joined));
  const enrollments = await h.query('select user_id, active from public.enrollments where student_id=$1 order by active', [studentId]);
  assert.deepEqual(enrollments.map(e => [e.user_id, e.active]), [[h.ids.Ana, false], [h.ids.AnaNewPhone, true]]);
  const track = await api('AnaNewPhone', { action: 'getStudentQuestTrack' });
  assert.deepEqual([track.body.summary.completedDays, track.body.summary.xp], [1, 20]);
  const oldPhone = await api('Ana', { action: 'getStudentQuestTrack' });
  assert.equal(oldPhone.status, 403, 'old phone no longer has access');
});

test('IT-08 Lessons + Student app + Progress Monitoring: published lesson reaches the student and the read is counted', async () => {
  const { lessonId } = await h.as('Teacher', () => h.rpc('publish_text_lesson', [classA.classId, 'Aralin 3: Katipunan', 'Ang Katipunan ay...', null, 'published']));
  const classroom = await h.as('Ben', () => h.rpc('get_student_classroom', []));
  assert.ok(classroom.materials.some(m => m.id === lessonId));
  const outsider = await h.enrollStudent('Carlo', classB.classId, 'IT-0003');
  const other = await h.as('Carlo', () => h.rpc('get_student_classroom', []));
  assert.ok(!other.materials.some(m => m.id === lessonId), 'student of another class does not see it');
  await h.as('Ben', () => h.rpc('record_lesson_read', [lessonId]));
  const workspace = await h.as('Teacher', () => h.rpc('teacher_workspace', []));
  assert.equal(workspace.students.find(s => s.student_number === 'IT-0002').lessonReads, 1);
  assert.ok(outsider.studentId);
});

test('IT-09 Classwork + Notifications + Student app: publishing a quiz alerts every student of that class only', async () => {
  const { workId } = await h.publishQuiz('Teacher', classA.classId, 'Pagsusulit 1', [tf('Q1', 0, 1), tf('Q2', 1, 1)]);
  const alerts = await h.query('select r.student_number, n.kind, n.title from public.student_notifications n join public.roster r on r.id=n.student_id where n.work_id=$1 order by 1', [workId]);
  // Class A has two active students (Ana IT-0001, Ben IT-0002); Carlo (IT-0003) is in Class B.
  assert.deepEqual(alerts.map(a => [a.student_number, a.kind, a.title]),
    [['IT-0001', 'new_quiz', 'New quiz: Pagsusulit 1'], ['IT-0002', 'new_quiz', 'New quiz: Pagsusulit 1']]);
  assert.equal((await h.as('Ben', () => h.rpc('get_student_classroom', []))).unreadNotifications, 1);
  assert.equal((await h.as('Carlo', () => h.rpc('get_student_classroom', []))).unreadNotifications, 0);
});

test('IT-10 Classwork + Submissions + Grading + Student app: quiz is scored, returned with feedback, and shown to the student', async () => {
  const [work] = await h.query("select id from public.classwork where title='Pagsusulit 1'");
  await h.as('Ben', () => h.rpc('begin_student_activity', [work.id, false]));
  await h.as('Ben', () => h.rpc('submit_student_activity', [work.id, [0, 0], ''])); // Q1 right, Q2 wrong
  // Auto-graded quizzes are scored and returned at once (autoGrade is on by default).
  const [sub] = await h.query('select id, score, max_score, status from public.submissions where work_id=$1', [work.id]);
  assert.deepEqual([sub.score, sub.max_score, sub.status], [1, 2, 'returned']);
  const queue = (await h.as('Teacher', () => h.rpc('teacher_workspace', []))).submissions;
  assert.ok(queue.some(s => s.id === sub.id && s.student_name === 'Synthetic Ben'), 'teacher sees the submission');
  await h.as('Teacher', () => h.rpc('return_submission', [sub.id, 1, 'Balikan ang Aralin 3.'])); // teacher adds feedback
  const item = (await h.as('Ben', () => h.rpc('get_student_classroom', []))).items.find(i => i.id === work.id);
  assert.deepEqual([item.status, item.score, item.maxScore, item.feedback], ['Returned', 1, 2, 'Balikan ang Aralin 3.']);
});

test('IT-11 Attendance and Reminders + Notifications + Student app: reminder about a quiz reaches only the chosen student', async () => {
  const [work] = await h.query("select id from public.classwork where title='Pagsusulit 1'");
  await h.enrollStudent('Dina', classA.classId, 'IT-0004');
  const { workId: quiz2 } = await h.publishQuiz('Teacher', classA.classId, 'Pagsusulit 2', [tf('Q1')]);
  const dinaId = await rosterId('IT-0004');
  await h.as('Teacher', () => h.rpc('send_reminder', [classA.classId, [dinaId], 'Sagutan bago mag-Biyernes.', quiz2]));
  const dina = await h.as('Dina', () => h.rpc('get_student_classroom', []));
  assert.equal(dina.announcements[0].title, 'Reminder: Pagsusulit 2');
  assert.equal(dina.announcements[0].body, 'Sagutan bago mag-Biyernes.');
  const ben = await h.as('Ben', () => h.rpc('get_student_classroom', []));
  assert.ok(!ben.announcements.some(a => a.reminder), 'other students do not get it');
  const [alert] = await h.query("select kind from public.student_notifications where kind='reminder'");
  assert.equal(alert.kind, 'reminder');
  assert.ok(work.id);
});

test('IT-12 Attendance + Student Roster: saved attendance is stored per student and updated, not duplicated, when changed', async () => {
  const day = (await h.query('select private.school_today()::text as d'))[0].d;
  const ben = await rosterId('IT-0002'), dina = await rosterId('IT-0004');
  await h.as('Teacher', () => h.rpc('save_attendance', [classA.classId, day, [{ studentId: ben, status: 'present' }, { studentId: dina, status: 'absent' }]]));
  await h.as('Teacher', () => h.rpc('save_attendance', [classA.classId, day, [{ studentId: dina, status: 'late', remark: 'Dumating 7:45' }]]));
  const rows = await h.query('select r.student_number, a.status, a.remark from public.attendance a join public.roster r on r.id=a.student_id where a.class_id=$1 order by 1', [classA.classId]);
  assert.deepEqual(rows.map(r => [r.student_number, r.status, r.remark]), [['IT-0002', 'present', ''], ['IT-0004', 'late', 'Dumating 7:45']]);
});

test('IT-13 Teacher Management + Class Management + Lessons: disabled teacher loses the portal; the class and its data are kept', async () => {
  await h.addUser('LeavingTeacher', 'teacher');
  const cls = await h.createClass('LeavingTeacher', 6, 'Aguinaldo');
  await h.server(() => h.rpc('server_set_teacher_status', [h.ids.Admin, h.ids.LeavingTeacher, true]));
  await rejectsWith(h.as('LeavingTeacher', () => h.rpc('teacher_workspace', [])), '42501');
  await rejectsWith(h.as('LeavingTeacher', () => h.rpc('publish_text_lesson', [cls.classId, 'X', 'Body', null, 'published'])), '42501');
  assert.equal((await h.query('select count(*)::int as n from public.classes where id=$1', [cls.classId]))[0].n, 1);
});

test('IT-14 Student Roster + Student Enrollment + Student app: deactivated student loses access and the passcode stops working', async () => {
  await h.addUser('Ella', 'student');
  const issued = await h.as('Admin', () => h.rpc('provision_student', [classA.classId, 'Ella', 'IT-0005']));
  await h.as('Admin', () => h.rpc('deactivate_student', [issued.studentId]));
  assert.equal((await h.as('Ella', () => h.rpc('join_student', ['IT-0005', issued.code]))).error, 'invalid_code');
  const studentId = await rosterId('IT-0004');
  await h.as('Admin', () => h.rpc('deactivate_student', [studentId]));
  await rejectsWith(h.as('Dina', () => h.rpc('get_student_classroom', [])), '42501');
  assert.equal((await api('Dina', { action: 'getStudentQuestTrack' })).status, 403);
});

test('IT-15 Class Management + Comments + Lessons: archived class stops new comments and lessons', async () => {
  await h.as('Teacher', () => h.rpc('set_class_archived', [classA.classId, true]));
  await rejectsWith(h.as('Ben', () => h.rpc('post_class_comment', [null, 'Hello', null])), '42501');
  await rejectsWith(h.as('Teacher', () => h.rpc('publish_text_lesson', [classA.classId, 'X', 'Body', null, 'published'])), '42501');
  await h.as('Teacher', () => h.rpc('set_class_archived', [classA.classId, false]));
  assert.ok((await h.as('Ben', () => h.rpc('post_class_comment', [null, 'Hello ulit', null]))).id, 'works again after restoring');
});
