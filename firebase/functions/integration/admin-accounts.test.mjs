// Admin website callables + class reassignment, against the local emulators
// started from the repository root (firebase.json). Synthetic data only.
//   firebase emulators:exec --project demo-edulearn --only auth,firestore,functions \
//     "node --test firebase/functions/integration/admin-accounts.test.mjs"
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import test from 'node:test';

import { initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

const project = 'demo-edulearn';
process.env.GCLOUD_PROJECT = project;
process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
const app = initializeApp({ projectId: project }, 'admin-accounts');
const auth = getAuth(app), db = getFirestore(app);
const password = 'Synthetic-test-only-4821';

async function signIn(email) {
  const res = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-key`, {
    method: 'POST', headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ email, password, returnSecureToken: true }),
  });
  return (await res.json()).idToken;
}
async function call(token, name, data) {
  const res = await fetch(`http://${process.env.FUNCTIONS_EMULATOR_HOST ?? '127.0.0.1:5001'}/${project}/asia-southeast1/${name}`, {
    method: 'POST', headers: { 'content-type': 'application/json', authorization: `Bearer ${token}` },
    body: JSON.stringify({ data }),
  });
  const body = await res.json();
  if (body.error) throw Object.assign(new Error(body.error.message), { status: body.error.status });
  return body.result;
}
const rejectsWith = (p, status) => assert.rejects(p, (e) => { assert.equal(e.status, status, e.message); return true; });
// Background triggers can take a while to cold-start in the emulator.
async function eventually(check, ms = 90000) {
  const end = Date.now() + ms;
  for (;;) {
    try { return await check(); } catch (e) { if (Date.now() > end) throw e; }
    await new Promise((r) => setTimeout(r, 250));
  }
}

test('admin-created teachers are approved; status and admin role stay in sync', { timeout: 120000 }, async () => {
  const adminEmail = `admin-${randomUUID()}@example.test`;
  const adminUser = await auth.createUser({ email: adminEmail, password, emailVerified: true });
  await auth.setCustomUserClaims(adminUser.uid, { role: 'admin' });
  // Admin callables also require an active users/{uid} admin record (as make_admin.mjs writes).
  await db.doc(`users/${adminUser.uid}`).set({ role: 'admin', active: true });
  const adminToken = await signIn(adminEmail);

  const email = `teacher-${randomUUID()}@example.test`;
  const { uid, resetLink } = await call(adminToken, 'createTeacherAccount', { displayName: 'Synthetic Teacher', email });
  assert.ok(resetLink);
  assert.deepEqual(
    (({ role, active, email: e, approvedBy }) => ({ role, active, email: e, approvedBy }))((await db.doc(`users/${uid}`).get()).data()),
    { role: 'teacher', active: true, email, approvedBy: adminUser.uid });
  assert.equal((await db.doc(`teachers/${uid}`).get()).get('status'), 'active');
  await rejectsWith(call(adminToken, 'createTeacherAccount', { displayName: 'Again', email }), 'ALREADY_EXISTS');

  await call(adminToken, 'setTeacherStatus', { uid, disabled: true });
  assert.equal((await db.doc(`users/${uid}`).get()).get('active'), false);
  assert.equal((await auth.getUser(uid)).disabled, true);
  await call(adminToken, 'setTeacherStatus', { uid, disabled: false });
  assert.equal((await db.doc(`users/${uid}`).get()).get('active'), true);

  // Self-registered (never approved) accounts are not teachers and are not activated.
  const selfEmail = `self-${randomUUID()}@example.test`;
  const self = await auth.createUser({ email: selfEmail, password, emailVerified: true });
  await rejectsWith(call(adminToken, 'setTeacherStatus', { uid: self.uid, disabled: false }), 'NOT_FOUND');
  assert.equal((await db.doc(`users/${self.uid}`).get()).exists, false);
  const selfToken = await signIn(selfEmail);
  await rejectsWith(call(selfToken, 'createTeacherAccount', { displayName: 'Me', email: `x-${randomUUID()}@example.test` }), 'PERMISSION_DENIED');

  // Teacher made admin keeps role 'teacher' (classes stay valid) plus admin: true.
  await call(adminToken, 'setAdminRole', { email, admin: true });
  assert.deepEqual((({ role, admin, active }) => ({ role, admin, active }))((await db.doc(`users/${uid}`).get()).data()),
    { role: 'teacher', admin: true, active: true });
  await call(adminToken, 'setAdminRole', { email, admin: false });
  const demoted = (await db.doc(`users/${uid}`).get()).data();
  assert.equal(demoted.role, 'teacher'); assert.equal(demoted.active, true); assert.equal('admin' in demoted, false);

  await call(adminToken, 'setAdminRole', { email: selfEmail, admin: true });
  assert.equal((await db.doc(`users/${self.uid}`).get()).get('role'), 'admin');
  await call(adminToken, 'setAdminRole', { email: selfEmail, admin: false });
  const removed = (await db.doc(`users/${self.uid}`).get()).data();
  assert.equal(removed.active, false); assert.equal('role' in removed, false);
});

test('class reassignment migrates student records and invalidates old enrollments', { timeout: 120000 }, async () => {
  const classId = `reassign_${randomUUID()}`, oldT = `old_${randomUUID()}`, newT = `new_${randomUUID()}`, sid = randomUUID();
  await db.doc(`classes/${classId}`).set({ teacherId: oldT, gradeLevel: 4, section: 'Rizal', status: 'active' });
  await db.doc(`students/${classId}_${sid}`).set({ name: 'Synthetic Student', studentNumber: 'S-1', classId, teacherId: oldT, gradeLevel: 4 });
  await db.doc(`classes/${classId}/students/${sid}`).set({ teacherId: oldT, active: true, uid: 'synthetic-uid', legacyStudentId: `${classId}_${sid}` });
  await db.doc(`classes/${classId}/students/${sid}/progress/state`).set({ name: 'Synthetic Student', xp: 42 });
  await db.doc(`classes/${classId}/lessons/l1`).set({ teacherId: oldT, status: 'published' });
  const enrollment = `enr_${randomUUID()}`, invite = `inv_${randomUUID()}`, used = `inv_${randomUUID()}`;
  await db.doc(`enrollments/${enrollment}`).set({ classId, studentId: sid, teacherId: oldT, active: true });
  await db.doc(`studentInvites/${invite}`).set({ classId, studentId: sid, teacherId: oldT, consumedBy: null });
  await db.doc(`studentInvites/${used}`).set({ classId, studentId: sid, teacherId: oldT, consumedBy: 'synthetic-uid' });

  await db.doc(`classes/${classId}`).update({ teacherId: newT });
  await eventually(async () => {
    assert.equal((await db.doc(`classes/${classId}/students/${sid}`).get()).get('teacherId'), newT);
    assert.equal((await db.doc(`students/${classId}_${sid}`).get()).get('teacherId'), newT);
    assert.equal((await db.doc(`classes/${classId}/lessons/l1`).get()).get('teacherId'), newT);
    assert.equal((await db.doc(`enrollments/${enrollment}`).get()).get('active'), false);
    assert.equal((await db.doc(`studentInvites/${invite}`).get()).exists, false);
  });
  // Progress and the consumed-invite audit trail are preserved.
  assert.equal((await db.doc(`classes/${classId}/students/${sid}/progress/state`).get()).get('xp'), 42);
  assert.equal((await db.doc(`studentInvites/${used}`).get()).exists, true);
});
