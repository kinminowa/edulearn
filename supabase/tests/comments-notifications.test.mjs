import { before, test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFile, readdir } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';

// Build 34 #4 and #6 against real Postgres RLS and RPCs (Auth stubs only).
const db = new PGlite({ extensions: { pgcrypto } });
const ids = Object.fromEntries(['admin', 'teacher', 'otherTeacher', 'ana', 'ben', 'outsider']
  .map(name => [name, randomUUID()]));
const roster = {};
let classA, classB;
const query = async (sql, values = []) => (await db.query(sql, values)).rows;
async function rpc(name, args) {
  const placeholders = args.map((_, i) => `$${i + 1}`).join(',');
  return (await query(`select public.${name}(${placeholders}) as value`, args))[0].value;
}
const staff = name => name === 'admin' ? 'admin' : ['teacher', 'otherTeacher'].includes(name) ? 'teacher' : 'student';
async function as(name, body, role = 'authenticated') {
  const claims = name ? { sub: ids[name], session_id: ids[name], role, app_metadata: { role: staff(name) } } : { role };
  if (name) await query('insert into auth.sessions(id,user_id) values($1,$1) on conflict do nothing', [ids[name]]);
  await query("select set_config('request.jwt.claims',$1,false)", [JSON.stringify(claims)]);
  await db.exec(`set role ${role}`);
  try { return await body(); } finally { await db.exec('reset role'); }
}
const server = body => as(null, body, 'service_role');
const rejects = (promise, code) => assert.rejects(promise, e => { assert.equal(e.code, code, e.message); return true; });

before(async () => {
  await db.exec(`
    create role anon; create role authenticated; create role service_role bypassrls; create role authenticator;
    create schema auth;
    create table auth.users(id uuid primary key, raw_app_meta_data jsonb default '{}', email text, email_confirmed_at timestamptz);
    create table auth.sessions(id uuid primary key,user_id uuid references auth.users(id) on delete cascade,not_after timestamptz);
    create function auth.jwt() returns jsonb language sql stable as
      $$select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb$$;
    create function auth.uid() returns uuid language sql stable as $$select (auth.jwt()->>'sub')::uuid$$;
    create function auth.role() returns text language sql stable as $$select auth.jwt()->>'role'$$;
    grant usage on schema auth to anon, authenticated, service_role;
    grant execute on function auth.jwt(), auth.uid(), auth.role() to anon, authenticated, service_role;`);
  const dir = new URL('../migrations/', import.meta.url);
  for (const f of (await readdir(dir)).filter(f => f.endsWith('.sql')).sort()) await db.exec(await readFile(new URL(f, dir), 'utf8'));
  for (const [name, id] of Object.entries(ids)) {
    await query('insert into auth.users(id,raw_app_meta_data) values ($1,$2)', [id, { role: staff(name) }]);
    if (staff(name) !== 'student') await query('insert into public.profiles(user_id,role,active,display_name) values ($1,$2,true,$3)',
      [id, staff(name), `Synthetic ${name}`]);
  }
  classA = (await as('admin', () => rpc('create_class', [ids.teacher, 5, 'Notify A', 'Science']))).classId;
  classB = (await as('admin', () => rpc('create_class', [ids.otherTeacher, 5, 'Notify B', 'Math']))).classId;
  for (const [name, cls, number] of [['ana', classA, 'N-001'], ['ben', classA, 'N-002'], ['outsider', classB, 'N-003']]) {
    const issued = await as('admin', () => rpc('provision_student', [cls, `Synthetic ${name}`, number]));
    roster[name] = issued.studentId;
    await as(name, () => rpc('join_student', [number, issued.code]));
  }
});

const publish = (title, type, extra = {}) => as('teacher', () => rpc('save_classwork', [classA, title, type, 'published',
  extra.config ?? {}, type === 'activity' ? [] : [{ text: 'Q', type: 'trueFalse', choices: ['True', 'False'], correctIndex: 0, points: 1 }],
  null, extra.due ?? null]));

test('#6 students post comments that only their class can read; blanks and outsiders are refused', async () => {
  const posted = await as('ana', () => rpc('post_class_comment', [null, '  Is the lab due Friday?  ', null]));
  assert.equal(posted.body, 'Is the lab due Friday?');
  assert.equal(posted.authorName, 'Synthetic ana');
  assert.equal(posted.authorRole, 'student');
  assert.equal(posted.mine, true);
  const stored = await query('select class_id from public.class_comments where id=$1', [posted.id]);
  assert.equal(stored[0].class_id, classA, 'posted to the student’s own class');

  // Same class: classmate and teacher see it; the teacher replies.
  const benView = await as('ben', () => rpc('get_student_classroom', []));
  assert.deepEqual(benView.comments.map(c => [c.body, c.mine]), [['Is the lab due Friday?', false]]);
  await as('teacher', () => rpc('post_class_comment', [classA, 'Yes, Friday 11:59 PM.', null]));
  const teacherList = await as('teacher', () => rpc('list_class_comments', [classA, 50]));
  assert.deepEqual(teacherList.map(c => c.authorRole), ['teacher', 'student']);
  assert.equal((await as('admin', () => rpc('list_class_comments', [classA, 50]))).length, 2);

  // Outsiders: another class's student and teacher can neither read nor post.
  await rejects(as('outsider', () => rpc('post_class_comment', [classA, 'hi', null])), '42501');
  await rejects(as('outsider', () => rpc('list_class_comments', [classA, 50])), '42501');
  await rejects(as('otherTeacher', () => rpc('post_class_comment', [classA, 'hi', null])), '42501');
  await rejects(as('otherTeacher', () => rpc('list_class_comments', [classA, 50])), '42501');
  assert.equal((await as('outsider', () => query('select * from public.class_comments'))).length, 0, 'RLS hides other classes');
  assert.equal((await as('outsider', () => rpc('get_student_classroom', []))).comments.length, 0);
  await rejects(as('ana', () => query("insert into public.class_comments(class_id,author_id,author_role,author_name,body) values ($1,$2,'student','x','x')",
    [classA, ids.ana])), '42501');

  // Blank and too long are clear errors and store nothing.
  await rejects(as('ana', () => rpc('post_class_comment', [null, '   ', null])), '22023');
  await rejects(as('ana', () => rpc('post_class_comment', [null, 'x'.repeat(1001), null])), '22023');
  assert.equal((await query('select count(*)::int n from public.class_comments'))[0].n, 2);
});

test('#6 a retried submission with the same client id is stored once', async () => {
  const clientId = randomUUID();
  const first = await as('ben', () => rpc('post_class_comment', [null, 'Retry me', clientId]));
  const again = await as('ben', () => rpc('post_class_comment', [null, 'Retry me', clientId]));
  assert.equal(again.id, first.id);
  assert.equal(again.duplicate, true);
  assert.equal((await query("select count(*)::int n from public.class_comments where body='Retry me'"))[0].n, 1);
  // Moderation: a classmate cannot delete it; the teacher can.
  await rejects(as('ana', () => rpc('delete_class_comment', [first.id])), '42501');
  await as('teacher', () => rpc('delete_class_comment', [first.id]));
});

test('#6 commenting is rate limited and archived classes are read-only', async () => {
  for (let i = 0; i < 9; i++) await as('ben', () => rpc('post_class_comment', [null, `burst ${i}`, null]));
  await rejects(as('ben', () => rpc('post_class_comment', [null, 'one too many', null])), '53400');
  await query('delete from public.class_comments where author_id=$1', [ids.ben]);
  await query('delete from private.rate_limits');
  await query("update public.classes set status='archived' where id=$1", [classA]);
  await rejects(as('teacher', () => rpc('post_class_comment', [classA, 'after archive', null])), '42501');
  await rejects(as('admin', () => rpc('post_class_comment', [classA, 'after archive', null])), '42501');
  await query("update public.classes set status='active' where id=$1", [classA]);
});

test('#4 publishing notifies exactly the assigned students, once, with school-time due text', async () => {
  const due = '2026-11-18T15:59:00Z'; // 11:59 PM, 18 Nov in the Philippines
  const draft = await as('teacher', () => rpc('save_classwork', [classA, 'Water cycle', 'activity', 'draft', {}, [], null, due]));
  assert.equal((await query('select count(*)::int n from public.student_notifications'))[0].n, 0, 'drafts do not notify');
  await as('teacher', () => rpc('save_classwork', [classA, 'Water cycle', 'activity', 'published', {}, [], draft.workId, due]));
  // Re-saving the published work (a retry or an edit) must not notify again.
  await as('teacher', () => rpc('save_classwork', [classA, 'Water cycle', 'activity', 'published', {}, [], draft.workId, due]));
  const rows = await query('select student_id,kind,title,body,work_id from public.student_notifications order by student_id');
  assert.equal(rows.length, 2);
  assert.deepEqual(new Set(rows.map(r => r.student_id)), new Set([roster.ana, roster.ben]));
  assert.ok(rows.every(r => r.kind === 'new_activity' && r.title === 'New activity: Water cycle' && r.work_id === draft.workId));
  assert.equal(rows[0].body, 'Science · Due Wed, 18 Nov, 11:59 PM (Philippine time)');

  // Assigned to Ana only: Ben is not told. A quiz and a game get their own kinds.
  await publish('Quiz 1', 'quiz', { config: { assignedStudentIds: [roster.ana] } });
  await publish('Boss', 'boss');
  const kinds = await query('select r.student_number n, s.kind from public.student_notifications s join public.roster r on r.id=s.student_id order by 1,2');
  assert.deepEqual(kinds.map(k => `${k.n}:${k.kind}`), ['N-001:new_activity', 'N-001:new_game', 'N-001:new_quiz', 'N-002:new_activity', 'N-002:new_game']);
  // The outsider in class B never gets class A alerts.
  assert.equal((await query('select count(*)::int n from public.student_notifications where student_id=$1', [roster.outsider]))[0].n, 0);
});

test('#4 students read only their own alerts and unread status is per alert', async () => {
  const mine = await as('ana', () => rpc('get_my_notifications', []));
  assert.equal(mine.unread, 3);
  assert.ok(mine.items.every(i => !i.read && i.workId));
  assert.equal((await as('ana', () => rpc('get_student_classroom', []))).unreadNotifications, 3);
  const benItem = (await as('ben', () => rpc('get_my_notifications', []))).items[0];
  await rejects(as('ana', () => rpc('mark_notification_read', [benItem.id])), '42501');
  assert.equal((await as('ana', () => rpc('mark_notification_read', [mine.items[0].id]))).unread, 2);
  assert.equal((await as('ana', () => rpc('mark_notification_read', [mine.items[0].id]))).unread, 2, 'marking twice is harmless');
  const after = await as('ana', () => rpc('get_my_notifications', []));
  assert.equal(after.items.find(i => i.id === mine.items[0].id).read, true);
  assert.equal((await as('ben', () => rpc('get_my_notifications', []))).unread, 2, 'Ben is unaffected');
  assert.equal((await as('ana', () => query('select * from public.student_notifications'))).length, 3, 'RLS: own rows only');
  assert.equal((await as('outsider', () => query('select * from public.student_notifications'))).length, 0);
  assert.equal((await as('teacher', () => query('select * from public.student_notifications'))).length, 5, 'teacher sees own class');
  assert.equal((await as('ana', () => rpc('mark_notification_read', [null]))).unread, 0);
});

test('#4 reminders and due-soon alerts are created once per student and due time', async () => {
  const work = (await query("select id from public.classwork where title='Water cycle'"))[0].id;
  await as('teacher', () => rpc('send_reminder', [classA, [roster.ben], 'Please submit your lab.', work]));
  const reminder = await query("select * from public.student_notifications where kind='reminder'");
  assert.equal(reminder.length, 1);
  assert.equal(reminder[0].student_id, roster.ben);
  assert.equal(reminder[0].title, 'Reminder: Water cycle');

  const soon = new Date(Date.now() + 3 * 3600e3).toISOString();
  const later = new Date(Date.now() + 3 * 86400e3).toISOString();
  const dueSoon = await publish('Due soon', 'activity', { due: soon });
  await publish('Due later', 'activity', { due: later });
  // Ana already turned in "Due soon": she gets no due alert.
  await query("insert into public.submissions(work_id,student_id,max_score,status) values ($1,$2,100,'pending')", [dueSoon.workId, roster.ana]);
  assert.equal((await query('select private.queue_due_reminders() n'))[0].n, 1);
  assert.equal((await query('select private.queue_due_reminders() n'))[0].n, 0, 'cron reruns do not duplicate');
  const due = await query("select student_id,title from public.student_notifications where kind='due_soon'");
  assert.deepEqual(due.map(d => [d.student_id, d.title]), [[roster.ben, 'Due soon: Due soon']]);
  // Moving the due date is a new deadline, so one new alert.
  const moved = new Date(Date.now() + 5 * 3600e3).toISOString();
  await as('teacher', () => rpc('save_classwork', [classA, 'Due soon', 'activity', 'published', {}, [], dueSoon.workId, moved]));
  assert.equal((await query('select private.queue_due_reminders() n'))[0].n, 1);
});

test('#4 email outbox: template, one email per alert, claim/finish retries without duplicates', async () => {
  assert.equal((await query('select count(*)::int n from private.notification_emails'))[0].n, 0, 'no template, no email');
  await rejects(as('teacher', () => rpc('save_student_email_template', ['{student_number}@school.edu.ph'])), '42501');
  await rejects(as('admin', () => rpc('save_student_email_template', ['school.edu.ph'])), '22023');
  const saved = await as('admin', () => rpc('save_student_email_template', ['qa+{student_number}@example.test']));
  assert.equal(saved.example, 'qa+2026-0001@example.test');

  await publish('Emailed quiz', 'quiz', { config: { assignedStudentIds: [roster.ben] } });
  const queued = await query('select recipient,status from private.notification_emails');
  assert.deepEqual(queued, [{ recipient: 'qa+n-002@example.test', status: 'pending' }]);

  await rejects(as('ana', () => rpc('server_claim_notification_emails', [20])), '42501');
  const claim = await server(() => rpc('server_claim_notification_emails', [20]));
  assert.equal(claim.length, 1);
  assert.equal(claim[0].title, 'New quiz: Emailed quiz');
  assert.equal(claim[0].studentName, 'Synthetic ben');
  assert.equal((await server(() => rpc('server_claim_notification_emails', [20]))).length, 0, 'claimed rows are not handed out twice');
  await server(() => rpc('server_finish_notification_email', [claim[0].id, false, 'SMTP 421']));
  await query("update private.notification_emails set next_attempt_at=now()");
  const retry = await server(() => rpc('server_claim_notification_emails', [20]));
  assert.equal(retry[0].attempt, 2);
  assert.equal((await server(() => rpc('server_finish_notification_email', [retry[0].id, true, '']))).status, 'sent');
  assert.equal((await server(() => rpc('server_finish_notification_email', [retry[0].id, true, '']))).updated, false);
  assert.equal((await server(() => rpc('server_claim_notification_emails', [20]))).length, 0, 'sent mail is never resent');
  // Without pg_net the dispatcher is a safe no-op.
  assert.equal((await query('select private.dispatch_notification_emails() v'))[0].v, false);
});

test('#4 due text drops the leading zero on the day', async () => {
  assert.equal((await query("select private.school_due_text('2026-11-05T01:00:00Z') v"))[0].v, 'Due Thu, 5 Nov, 9:00 AM (Philippine time)');
  assert.equal((await query('select private.school_due_text(null) v'))[0].v, 'No due date');
});

test('#2 staff edit only their own bio; students cannot; limits are enforced', async () => {
  assert.equal((await as('teacher', () => rpc('save_my_bio', ['  Science teacher, Grade 5.  ']))).bio, 'Science teacher, Grade 5.');
  assert.equal((await query('select bio from public.profiles where user_id=$1', [ids.teacher]))[0].bio, 'Science teacher, Grade 5.');
  assert.equal((await query('select bio from public.profiles where user_id=$1', [ids.otherTeacher]))[0].bio, '', 'nobody else changed');
  await as('admin', () => rpc('save_my_bio', ['Principal']));
  await rejects(as('ana', () => rpc('save_my_bio', ['hi'])), '42501');
  await rejects(as('teacher', () => rpc('save_my_bio', ['x'.repeat(301)])), '22023');
  await rejects(as('teacher', () => query("update public.profiles set bio='hacked' where user_id=$1", [ids.otherTeacher])), '42501');
  assert.equal((await as('teacher', () => rpc('save_my_bio', ['']))).bio, '', 'clearing is allowed');
});

test('#2 photos are set only by the server for the caller’s own active staff profile', async () => {
  const path = `${ids.teacher}/photo-1.jpg`;
  await rejects(as('teacher', () => rpc('server_set_staff_photo', [ids.teacher, path])), '42501');
  const first = await server(() => rpc('server_set_staff_photo', [ids.teacher, path]));
  assert.deepEqual([first.previous, first.photoPath], [null, path]);
  const next = await server(() => rpc('server_set_staff_photo', [ids.teacher, `${ids.teacher}/photo-2.png`]));
  assert.equal(next.previous, path, 'old file is returned for deletion');
  await rejects(server(() => rpc('server_set_staff_photo', [ids.teacher, `${ids.otherTeacher}/photo-3.jpg`])), '22023');
  await rejects(server(() => rpc('server_set_staff_photo', [ids.ana, null])), '42501');
  assert.equal((await server(() => rpc('server_set_staff_photo', [ids.teacher, null]))).photoPath, null, 'removal');
  await assert.rejects(query("update public.profiles set photo_path='../../etc/passwd' where user_id=$1", [ids.teacher]), e => e.code === '23514');
});

test('#3 covers: owning teacher and admins may set them; viewers are the class only', async () => {
  const cover = `${classA}/cover-1.webp`;
  await rejects(server(() => rpc('server_set_class_cover', [ids.otherTeacher, classA, cover])), '42501');
  await rejects(server(() => rpc('server_set_class_cover', [ids.ana, classA, cover])), '42501');
  assert.equal((await server(() => rpc('server_set_class_cover', [ids.teacher, classA, cover]))).coverPath, cover);
  assert.equal((await server(() => rpc('server_set_class_cover', [ids.admin, classA, `${classA}/cover-2.jpg`]))).previous, cover);
  await rejects(server(() => rpc('server_set_class_cover', [ids.teacher, classA, `${classB}/cover-3.jpg`])), '22023');
  const dto = await as('ana', () => rpc('get_student_classroom', []));
  assert.deepEqual([dto.classId, dto.coverPath], [classA, `${classA}/cover-2.jpg`]);
  const view = (who, name) => as(who, async () => (await query('select private.can_view_cover($1) v', [name]))[0].v);
  assert.equal(await view('ana', `${classA}/cover-2.jpg`), true);
  assert.equal(await view('teacher', `${classA}/cover-2.jpg`), true);
  assert.equal(await view('admin', `${classA}/cover-2.jpg`), true);
  assert.equal(await view('outsider', `${classA}/cover-2.jpg`), false);
  assert.equal(await view('otherTeacher', `${classA}/cover-2.jpg`), false);
  await query("update public.classes set status='archived' where id=$1", [classA]);
  await rejects(server(() => rpc('server_set_class_cover', [ids.teacher, classA, null])), '42501');
  await query("update public.classes set status='active' where id=$1", [classA]);
  assert.equal((await server(() => rpc('server_set_class_cover', [ids.teacher, classA, null]))).coverPath, null);
  assert.equal((await as('ana', () => rpc('get_student_classroom', []))).coverPath, null, 'default cover is shown');
});
