'use strict';
const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue, Timestamp } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { randomBytes, randomInt, createHash } = require('node:crypto');
const { initial, applyAction, summarize, createEngine } = require('./progress');
const {catalogForGrade,validateSchoolEdits,applySchoolPlan,publicCatalog,migrateState,refreshSceneLayout}=require('./grade-quests');
initializeApp();
const {checkChapterGate,setChapterGate}=require('./chapter-gates');
const {setGuardianContact,previewGuardianReports,weeklyGuardianReports}=require('./guardian-reports');
exports.setChapterGate=setChapterGate;
exports.setGuardianContact=setGuardianContact;
exports.previewGuardianReports=previewGuardianReports;
exports.weeklyGuardianReports=weeklyGuardianReports;
const classroomWork=require('./classroom-work');
exports.listStudentActivities=classroomWork.listStudentActivities;
exports.getStudentClassroom=classroomWork.getStudentClassroom;
exports.beginStudentActivity=classroomWork.beginStudentActivity;
exports.submitStudentActivity=classroomWork.submitStudentActivity;
exports.updateStudentRoster=require('./roster-management').updateStudentRoster;
const db = getFirestore();
const emulator = process.env.FUNCTIONS_EMULATOR === 'true';
const options = { region: 'asia-southeast1', enforceAppCheck: !emulator, maxInstances: 10 };
const hash = s => createHash('sha256').update(s).digest('hex');
const token = () => randomBytes(12).toString('hex').toUpperCase();
const expires = () => Timestamp.fromMillis(Date.now() + 7 * 86400000);
const classActive = c => c && c.active !== false && c.status !== 'archived' && (c.active === true || c.status === 'active');
const className = c => c.name || `Grade ${c.gradeLevel || 4} – ${c.section || 'Class'}`;
function uidOf(r) { if (!r.auth) throw new HttpsError('unauthenticated', 'Sign in first.'); return r.auth.uid; }
function text(value, label, max = 100) {
  if (typeof value !== 'string' || !value.trim() || value.trim().length > max) throw new HttpsError('invalid-argument', `${label} is required (maximum ${max} characters).`);
  return value.trim();
}
function id(value) { const v = text(value, 'ID', 128); if (!/^[A-Za-z0-9_-]+$/.test(v)) throw new HttpsError('invalid-argument', 'Invalid ID.'); return v; }
function studentNumber(v) { return text(v, 'Student number', 64).toUpperCase(); }
// Admin-provisioned numbers are ASCII-only so they hash identically to studentNumber() at join time.
function officialNumber(v) {
  const n = studentNumber(v);
  if (!/^[A-Z0-9-]{1,20}$/.test(n)) throw new HttpsError('invalid-argument', 'Student number may use only letters, digits and hyphens (maximum 20).');
  return n;
}
// Six-character passcodes (no 0/O/1/I); 24-character legacy codes stay valid.
const PASSCODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const isPasscode = c => c.length === 6 && [...c].every(ch => PASSCODE_ALPHABET.includes(ch));
const passcode = () => Array.from({ length: 6 }, () => PASSCODE_ALPHABET[randomInt(PASSCODE_ALPHABET.length)]).join('');
// Short codes are bound to the student number so a guess must match both.
const passcodeHash = (number, code) => hash(`passcode:v1:${number}:${code}`);
const numberKey = number => `n${hash(number).slice(0, 40)}`;
// Teachers who are also administrators keep role 'teacher' and carry admin: true.
const isAdminUser = u => u?.active === true && (u.role === 'admin' || u.admin === true);
const isActiveTeacher = u => u?.role === 'teacher' && u.active === true;
async function role(uid, expected) {
  const user = (await db.doc(`users/${uid}`).get()).data();
  if (expected === 'admin' ? !isAdminUser(user) : user?.role !== expected || user.active !== true) throw new HttpsError('permission-denied', `${expected} access required.`);
  return user;
}
async function teacherClass(uid, classId) {
  await role(uid, 'teacher');
  const cls = (await db.doc(`classes/${classId}`).get()).data();
  if (!cls || cls.teacherId !== uid || !classActive(cls)) throw new HttpsError('permission-denied', 'Class unavailable.');
  return cls;
}
/**
 * Roster managers: the class's own active teacher (unchanged behaviour), or an
 * active administrator acting for that class's active teacher. Documents are
 * always stamped with the class teacher's id, never the administrator's.
 */
async function rosterActor(uid, classId, requestedTeacherId) {
  const [user, cls] = (await Promise.all([db.doc(`users/${uid}`).get(), db.doc(`classes/${classId}`).get()])).map(s => s.data());
  if (!isAdminUser(user) || cls?.teacherId === uid) return { cls: await teacherClass(uid, classId), teacherId: uid, admin: false };
  if (!cls || typeof cls.teacherId !== 'string' || !classActive(cls)) throw new HttpsError('permission-denied', 'Class unavailable.');
  if (requestedTeacherId != null && requestedTeacherId !== cls.teacherId) throw new HttpsError('failed-precondition', 'The class teacher changed. Reload and try again.');
  if (!isActiveTeacher((await db.doc(`users/${cls.teacherId}`).get()).data())) throw new HttpsError('failed-precondition', 'The class teacher account is not active.');
  return { cls, teacherId: cls.teacherId, admin: true };
}
// Repeated inside roster transactions so a reassignment or revocation in between is caught.
async function recheckActor(tx, uid, classId, actor) {
  const [cls, teacher, caller] = await Promise.all([
    tx.get(db.doc(`classes/${classId}`)), tx.get(db.doc(`users/${actor.teacherId}`)), tx.get(db.doc(`users/${uid}`)),
  ]);
  if (!classActive(cls.data()) || cls.data().teacherId !== actor.teacherId || !isActiveTeacher(teacher.data()) || (actor.admin && !isAdminUser(caller.data()))) throw new HttpsError('permission-denied', 'Class access changed.');
  return cls.data();
}
// These checks are repeated inside progress transactions to prevent stale enrollment writes.
async function member(tx, uid) {
  const enrollment = (await tx.get(db.doc(`enrollments/${uid}`))).data();
  if (!enrollment?.active) throw new HttpsError('permission-denied', 'Join a class first.');
  const studentRef = db.doc(`classes/${enrollment.classId}/students/${enrollment.studentId}`);
  const [student, cls, teacher] = await Promise.all([
    tx.get(studentRef), tx.get(db.doc(`classes/${enrollment.classId}`)), tx.get(db.doc(`users/${enrollment.teacherId}`)),
  ]);
  if (student.data()?.uid !== uid || student.data()?.active !== true || !classActive(cls.data()) || cls.data()?.teacherId !== enrollment.teacherId || teacher.data()?.active !== true || teacher.data()?.role !== 'teacher') throw new HttpsError('permission-denied', 'Class access is inactive.');
  if (student.data().legacyStudentId) {
    const roster = (await tx.get(db.doc(`students/${student.data().legacyStudentId}`))).data();
    if (!roster || roster.classId !== enrollment.classId || roster.teacherId !== enrollment.teacherId) throw new HttpsError('permission-denied', 'Student roster changed.');
  }
  return { enrollment, studentRef, studentData: student.data(), classData: cls.data() };
}
async function limit(uid, kind, max) {
  const ref = db.doc(`rateLimits/${uid}_${kind}`);
  await db.runTransaction(async tx => {
    const old = (await tx.get(ref)).data();
    const now = Date.now(), fresh = !old || now - old.start > 60000;
    if (!fresh && old.count >= max) throw new HttpsError('resource-exhausted', 'Too many requests. Please wait a minute.');
    tx.set(ref, { start: fresh ? now : old.start, count: fresh ? 1 : old.count + 1, expiresAt: Timestamp.fromMillis(now + 86400000) });
  });
}
async function checkLessonSource(tx, lesson, classId) {
  if (!lesson.sourceClassworkId) return;
  const source = (await tx.get(db.doc(`classwork/${lesson.sourceClassworkId}`))).data();
  if (!source || source.status !== 'published' || source.classId !== classId || source.teacherId !== lesson.teacherId || (source.assignedStudentIds?.length > 0)) throw new HttpsError('not-found', 'This lesson is no longer published to the class.');
}
exports.issueTeacherCode = onCall(options, async r => {
  const uid = uidOf(r); await role(uid, 'admin');
  const email = text(r.data.email, 'Teacher email', 254).toLowerCase();
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) throw new HttpsError('invalid-argument', 'Invalid teacher email.');
  const code = token();
  await db.doc(`teacherInvites/${hash(code)}`).create({ email, adminId: uid, expiresAt: expires(), consumedBy: null });
  return { code, expiresInDays: 7 };
});
exports.acceptTeacherCode = onCall(options, async r => {
  const uid = uidOf(r);
  if (!r.auth.token.email_verified || !r.auth.token.email) throw new HttpsError('permission-denied', 'A verified teacher email is required.');
  await limit(uid, 'teacherCode', 5);
  const ref = db.doc(`teacherInvites/${hash(text(r.data.code, 'Code', 128).toUpperCase())}`);
  await db.runTransaction(async tx => {
    const invite = (await tx.get(ref)).data();
    const existing = (await tx.get(db.doc(`users/${uid}`))).data();
    if (!invite || invite.email !== r.auth.token.email.toLowerCase() || invite.expiresAt.toMillis() <= Date.now() || (invite.consumedBy && invite.consumedBy !== uid)) throw new HttpsError('permission-denied', 'Invalid or expired teacher code.');
    if (existing && existing.role !== 'teacher') throw new HttpsError('failed-precondition', 'This account already has another role.');
    tx.set(db.doc(`users/${uid}`), { role: 'teacher', active: true, email: invite.email, approvedBy: invite.adminId, updatedAt: FieldValue.serverTimestamp() }, { merge: true });
    tx.update(ref, { consumedBy: uid, consumedAt: FieldValue.serverTimestamp() });
    tx.set(db.doc(`teachers/${uid}`), { email:invite.email, role:'teacher', status:'active' }, { merge:true });
  });
  return { role: 'teacher' };
});
exports.createLearningClass = onCall(options, async r => {
  const uid = uidOf(r); await role(uid, 'teacher');
  const ref = db.collection('classes').doc();
  const name = text(r.data.name, 'Class name');
  const gradeLevel = r.data.gradeLevel ?? 4;
  if (![4,5,6].includes(gradeLevel)) throw new HttpsError('invalid-argument', 'Choose Grade 4, 5 or 6.');
  await ref.create({ name, section: name, gradeLevel, subject: 'Araling Panlipunan', status: 'active', studentCount: 0, teacherId: uid, active: true, createdAt: FieldValue.serverTimestamp() });
  return { classId: ref.id };
});
exports.issueStudentCode = onCall(options, async r => {
  const uid = uidOf(r), classId = id(r.data.classId);
  const actor = await rosterActor(uid, classId, r.data.teacherId), { cls, teacherId } = actor;
  const number = studentNumber(r.data.studentNumber), studentId = hash(number);
  const displayName = r.data.name ? text(r.data.name, 'Student name', 100) : number;
  const code = token(), codeHash = hash(code);
  const ref = db.doc(`classes/${classId}/students/${studentId}`);
  await db.runTransaction(async tx => {
    const old = (await tx.get(ref)).data();
    await recheckActor(tx, uid, classId, actor);
    const legacyStudentId = old?.legacyStudentId || `${classId}_${studentId}`;
    const legacyRef = db.doc(`students/${legacyStudentId}`);
    const legacy = await tx.get(legacyRef);
    if (legacy.exists && (legacy.data().classId !== classId || legacy.data().teacherId !== teacherId)) throw new HttpsError('permission-denied', 'Roster mapping is invalid.');
    if (old?.inviteHash) tx.delete(db.doc(`studentInvites/${old.inviteHash}`));
    tx.set(ref, { studentNumber: number, teacherId, active: true, inviteHash: codeHash, legacyStudentId,
      ...(old ? {} : { uid: null, displayName, summary: summarize(initial()), createdAt: FieldValue.serverTimestamp() }),
      updatedAt: FieldValue.serverTimestamp() }, { merge: true });
    if (!legacy.exists) tx.create(legacyRef, { name: r.data.name ? text(r.data.name, 'Student name', 100) : old?.displayName || number, studentNumber: number, classId, teacherId, gradeLevel: cls.gradeLevel || 4, createdAt: FieldValue.serverTimestamp() });
    tx.create(db.doc(`studentInvites/${codeHash}`), { classId, studentId, teacherId, studentNumberHash: studentId, expiresAt: expires(), consumedBy: null, ...(actor.admin ? { issuedBy: uid } : {}) });
  });
  return { code, studentNumber: number, expiresInDays: 7 };
});
/**
 * Admin → provisions one official roster entry (students/{id} plus the
 * student-app record) and a six-character passcode, all in one transaction.
 * A student number is reserved school-wide in studentNumbers/{hash} so
 * concurrent or repeated calls cannot create duplicates.
 */
exports.provisionStudentAccount = onCall(options, async r => {
  const uid = uidOf(r), classId = id(r.data.classId);
  await role(uid, 'admin');
  const number = officialNumber(r.data.studentNumber), studentId = hash(number);
  const name = text(r.data.name, 'Student name', 100);
  await limit(uid, 'provision', 30);
  await limit(numberKey(number), 'provisionNumber', 3);
  // admin: true even when the administrator also teaches this class, so the transaction re-checks the admin role.
  const actor = { ...(await rosterActor(uid, classId, r.data.teacherId)), admin: true };
  const { teacherId } = actor, legacyStudentId = `${classId}_${studentId}`;
  const studentRef = db.doc(`classes/${classId}/students/${studentId}`), legacyRef = db.doc(`students/${legacyStudentId}`);
  const reservationRef = db.doc(`studentNumbers/${studentId}`);
  const code = await db.runTransaction(async tx => {
    const cls = await recheckActor(tx, uid, classId, actor);
    const [reservation, student, legacy, sameNumber] = await Promise.all([
      tx.get(reservationRef), tx.get(studentRef), tx.get(legacyRef), tx.get(db.collection('students').where('studentNumber', '==', number).limit(1)),
    ]);
    if (reservation.exists || student.exists || legacy.exists || !sameNumber.empty) throw new HttpsError('already-exists', 'That student number is already on a roster. Use "issue code" to give that student a new code.');
    let picked = null;
    for (let i = 0; i < 5 && !picked; i++) {
      const candidate = passcode(), inviteRef = db.doc(`studentInvites/${passcodeHash(number, candidate)}`);
      const reservationRef = db.doc(`studentPasscodeReservations/${hash(candidate)}`);
      const [invite, reservation] = await Promise.all([tx.get(inviteRef), tx.get(reservationRef)]);
      if (!invite.exists && !reservation.exists) picked = { candidate, inviteRef, reservationRef };
    }
    if (!picked) throw new HttpsError('aborted', 'Could not reserve a unique code. Please try again.');
    tx.create(picked.reservationRef, { studentId, classId, expiresAt: expires() });
    tx.create(reservationRef, { classId, studentId, legacyStudentId, createdBy: uid, createdAt: FieldValue.serverTimestamp() });
    tx.create(legacyRef, { name, studentNumber: number, classId, teacherId, gradeLevel: cls.gradeLevel || 4, provisionedBy: uid, createdAt: FieldValue.serverTimestamp() });
    tx.create(studentRef, { studentNumber: number, teacherId, active: true, inviteHash: picked.inviteRef.id, legacyStudentId, uid: null, displayName: name,
      summary: summarize(initial()), createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() });
    tx.create(picked.inviteRef, { classId, studentId, teacherId, studentNumberHash: studentId, kind: 'passcode', issuedBy: uid, expiresAt: expires(), consumedBy: null });
    return picked.candidate;
  });
  return { code, studentNumber: number, studentId, classId, teacherId, expiresInDays: 7 };
});
exports.joinStudent = onCall(options, async r => {
  const uid = uidOf(r); await limit(uid, 'join', 5);
  const number = studentNumber(r.data.studentNumber);
  // Older clients still send a name; it is validated but never used as the student's identity.
  if (r.data.name != null && r.data.name !== '') text(r.data.name, 'Name', 40);
  const code = text(r.data.code, 'Code', 128).toUpperCase(), compact = code.replace(/[\s-]/g, '');
  const short = isPasscode(compact);
  if (short) await limit(numberKey(number), 'joinNumber', 10);
  const ref = db.doc(`studentInvites/${short ? passcodeHash(number, compact) : hash(code)}`);
  return db.runTransaction(async tx => {
    const invite = (await tx.get(ref)).data();
    if (!invite || invite.expiresAt.toMillis() <= Date.now() || invite.studentNumberHash !== hash(number) || (invite.consumedBy && invite.consumedBy !== uid)) throw new HttpsError('permission-denied', 'The code or student number is incorrect, expired, or already used.');
    const studentRef = db.doc(`classes/${invite.classId}/students/${invite.studentId}`);
    const stateRef = studentRef.collection('progress').doc('state');
    const [cls, teacher, studentSnap, enrollmentSnap, stateSnap, userSnap] = await Promise.all([
      tx.get(db.doc(`classes/${invite.classId}`)), tx.get(db.doc(`users/${invite.teacherId}`)), tx.get(studentRef), tx.get(db.doc(`enrollments/${uid}`)), tx.get(stateRef), tx.get(db.doc(`users/${uid}`)),
    ]);
    const student = studentSnap.data(), enrollment = enrollmentSnap.data();
    if (cls.data()?.teacherId !== invite.teacherId || !classActive(cls.data()) || teacher.data()?.active !== true || teacher.data()?.role !== 'teacher' || student?.active !== true || student.inviteHash !== ref.id) throw new HttpsError('permission-denied', 'This class is unavailable.');
    const roster = student.legacyStudentId ? (await tx.get(db.doc(`students/${student.legacyStudentId}`))).data() : null;
    if (student.legacyStudentId && (!roster || roster.classId !== invite.classId || roster.teacherId !== invite.teacherId)) throw new HttpsError('permission-denied', 'This class is unavailable.');
    if (userSnap.exists && userSnap.data().role !== 'student') throw new HttpsError('failed-precondition', 'Use a student account to join.');
    if (enrollment && (enrollment.classId !== invite.classId || enrollment.studentId !== invite.studentId)) throw new HttpsError('failed-precondition', 'This account already belongs to another student. Sign out first.');
    // The official roster name, never the name typed on the join screen.
    const name = (typeof roster?.name === 'string' && roster.name.trim()) || number;
    if (student.uid && student.uid !== uid) tx.set(db.doc(`enrollments/${student.uid}`), { active: false }, { merge: true });
    const result = { classId: invite.classId, studentId: invite.studentId, teacherId: invite.teacherId, studentNumber: number, className: className(cls.data()), active: true };
    tx.set(db.doc(`enrollments/${uid}`), result);
    tx.set(db.doc(`users/${uid}`), { role: 'student', active: true, displayName: name });
    tx.update(studentRef, { uid, displayName: name, lastActiveAt: FieldValue.serverTimestamp() });
    if (!stateSnap.exists) tx.create(stateRef, initial(name));
    tx.update(ref, { consumedBy: uid, consumedAt: FieldValue.serverTimestamp() });
    return result;
  });
});
// A fixed catalog per student prevents teacher edits from changing a live answer
// key or revaluing already-earned rewards. Catalogs/archives are server-only.
exports.getStudentQuestTrack = onCall(options,async r=>{
 const uid=uidOf(r);await limit(uid,'questTrack',30);
 return db.runTransaction(async tx=>{
  const m=await member(tx,uid),grade=m.classData.gradeLevel;
  let baseline;try{baseline=catalogForGrade(grade);}catch(e){throw new HttpsError('failed-precondition',e.message);}
  const pinRef=m.studentRef.collection('questCatalog').doc('pinned'),stateRef=m.studentRef.collection('progress').doc('state');
  const [pin,state,plan,archive]=await Promise.all([tx.get(pinRef),tx.get(stateRef),tx.get(db.doc(`classes/${m.enrollment.classId}/questPlans/current`)),tx.get(m.studentRef.collection('questArchives').doc(baseline.trackId))]);
  if(pin.data()?.catalog?.gradeLevel===grade&&pin.data()?.catalog?.trackId===baseline.trackId&&state.data()?.trackId===pin.data().catalog.trackId){
   const catalog=refreshSceneLayout(pin.data().catalog,baseline);
   if(JSON.stringify(catalog)!==JSON.stringify(pin.data().catalog))tx.set(pinRef,{catalog,layoutUpdatedAt:FieldValue.serverTimestamp()},{merge:true});
   return {curriculum:publicCatalog(catalog),state:state.data()};
  }
  const catalog=refreshSceneLayout(archive.data()?.catalog||applySchoolPlan(baseline,plan.data()),baseline);
  const previous=state.data();
  if(previous)tx.set(m.studentRef.collection('questArchives').doc(previous.trackId||'legacy-v2'),{state:previous,catalog:pin.data()?.catalog||null,archivedAt:FieldValue.serverTimestamp()});
  const next=archive.data()?.state||migrateState(previous,catalog);
  tx.set(pinRef,{catalog,pinnedAt:FieldValue.serverTimestamp()});tx.set(stateRef,next);
  tx.update(m.studentRef,{summary:createEngine(catalog).summarize(next)});
  return {curriculum:publicCatalog(catalog),state:next};
 });
});
exports.getClassQuestPlan=onCall(options,async r=>{
 const classId=id(r.data.classId),cls=await teacherClass(uidOf(r),classId);
 const baseline=catalogForGrade(cls.gradeLevel),plan=(await db.doc(`classes/${classId}/questPlans/current`).get()).data();
 return {catalog:applySchoolPlan(baseline,plan),revision:plan?.revision||0};
});
exports.publishClassQuestPlan=onCall(options,async r=>{
 const uid=uidOf(r),classId=id(r.data.classId);await limit(uid,'questPublish',15);
 return db.runTransaction(async tx=>{
  const [cls,user,plan]=await Promise.all([tx.get(db.doc(`classes/${classId}`)),tx.get(db.doc(`users/${uid}`)),tx.get(db.doc(`classes/${classId}/questPlans/current`))]);
  if(cls.data()?.teacherId!==uid||!classActive(cls.data())||!isActiveTeacher(user.data()))throw new HttpsError('permission-denied','Only the assigned active teacher can publish quests.');
  if(r.data.revision!==(plan.data()?.revision||0))throw new HttpsError('aborted','The plan changed. Reload before publishing.');
  let edits;try{edits=validateSchoolEdits(catalogForGrade(cls.data().gradeLevel),r.data.edits);}catch(e){throw new HttpsError('invalid-argument',e.message);}
  const revision=(plan.data()?.revision||0)+1;
  tx.set(db.doc(`classes/${classId}/questPlans/current`),{gradeLevel:cls.data().gradeLevel,trackId:catalogForGrade(cls.data().gradeLevel).trackId,edits:r.data.edits,revision,teacherId:uid,updatedAt:FieldValue.serverTimestamp()});
  return {revision,editedMissions:edits.length};
 });
});
exports.studentAction = onCall(options, async r => {
  const uid = uidOf(r); await limit(uid, 'action', 120);
  const actionId = id(r.data.actionId), action = text(r.data.action, 'Action', 40);
  const payload = r.data.payload || {};
  if (typeof payload !== 'object' || Array.isArray(payload) || JSON.stringify(payload).length > 1024) throw new HttpsError('invalid-argument', 'Invalid action payload.');
  const requestHash = hash(JSON.stringify({ action, payload }));
  return db.runTransaction(async tx => {
    const { studentRef, studentData, enrollment, classData } = await member(tx, uid);
    const eventRef = studentRef.collection('activity').doc(actionId);
    const stateRef = studentRef.collection('progress').doc('state');
    const [event, current, pin] = await Promise.all([tx.get(eventRef), tx.get(stateRef),tx.get(studentRef.collection('questCatalog').doc('pinned'))]);
    const catalog=pin.data()?.catalog;
    if(catalog&&(catalog.gradeLevel!==classData.gradeLevel||payload._trackId!==catalog.trackId))throw new HttpsError('failed-precondition','Your learning track changed. Reopen EduLearn to load your class grade.');
    const engine=catalog?createEngine(catalog):{applyAction};
    if (event.exists) {
      if (event.data().requestHash !== requestHash) throw new HttpsError('already-exists', 'Action ID already used.');
      return { state: current.data(), correct: event.data().correct,
        ...(catalog&&action==='answerLearning'&&event.data().correct===true?{explanation:engine.interactions.find(i=>i.id===payload.id)?.question.explanation}:{}) };
    }
    await checkChapterGate(tx,db,enrollment,current.data(),action,payload);
    let result;
    try { result = engine.applyAction(current.data(), action, payload); }
    catch (e) { throw new HttpsError('failed-precondition', e.message); }
    tx.set(stateRef, result.state);
    // displayName stays the official roster name; the in-game name (setName) is only shown to the student.
    tx.update(studentRef, { summary: result.summary, lastActiveAt: FieldValue.serverTimestamp() });
    if (studentData.legacyStudentId) tx.update(db.doc(`students/${studentData.legacyStudentId}`), { gameSummary: result.summary, lastGameActiveAt: FieldValue.serverTimestamp() });
    tx.create(eventRef, { action, requestHash, correct: result.correct, dayId: result.state.journey.currentDayId, summary: result.summary, createdAt: FieldValue.serverTimestamp() });
    return { state: result.state, correct: result.correct,
      ...(result.correct===true&&action==='answerLearning'&&catalog?{explanation:engine.interactions.find(i=>i.id===payload.id)?.question.explanation}: {}) };
  });
});
exports.beginLessonUpload = onCall(options, async r => {
  const uid = uidOf(r), classId = id(r.data.classId); await teacherClass(uid, classId);
  const title = text(r.data.title, 'Lesson title', 120), contentType = text(r.data.contentType, 'Content type');
  if (!['application/pdf', 'text/plain'].includes(contentType)) throw new HttpsError('invalid-argument', 'Upload a PDF or plain text lesson.');
  const lesson = db.collection(`classes/${classId}/lessons`).doc();
  const storagePath = `classes/${classId}/lessons/${lesson.id}/source`;
  await lesson.create({ title, teacherId: uid, status: 'draft', contentType, storagePath, createdAt: FieldValue.serverTimestamp() });
  return { lessonId: lesson.id, storagePath, maximumBytes: 10 * 1024 * 1024 };
});
exports.publishLesson = onCall(options, async r => {
  const uid = uidOf(r), classId = id(r.data.classId), lessonId = id(r.data.lessonId); await teacherClass(uid, classId);
  const ref = db.doc(`classes/${classId}/lessons/${lessonId}`), lesson = (await ref.get()).data();
  if (!lesson || lesson.teacherId !== uid || !['draft', 'published'].includes(lesson.status)) throw new HttpsError('not-found', 'Lesson unavailable.');
  let metadata;
  try { [metadata] = await getStorage().bucket().file(lesson.storagePath).getMetadata(); }
  catch { throw new HttpsError('failed-precondition', 'Upload the lesson file before publishing.'); }
  if (Number(metadata.size) <= 0 || Number(metadata.size) > 10 * 1024 * 1024 || metadata.contentType !== lesson.contentType) throw new HttpsError('failed-precondition', 'The lesson file has an invalid size or type.');
  await ref.update({ status: 'published', bytes: Number(metadata.size), publishedAt: FieldValue.serverTimestamp() });
  return { lessonId };
});
exports.uploadLessonFile = onCall(options, async r => {
  const uid = uidOf(r), classId = id(r.data.classId), lessonId = id(r.data.lessonId);
  await teacherClass(uid, classId); await limit(uid, 'upload', 5);
  const lesson = (await db.doc(`classes/${classId}/lessons/${lessonId}`).get()).data();
  if (!lesson || lesson.teacherId !== uid || lesson.status !== 'draft') throw new HttpsError('permission-denied', 'Lesson draft unavailable.');
  const encoded = r.data.base64;
  if (typeof encoded !== 'string' || encoded.length > 13981016 || !/^[A-Za-z0-9+/]*={0,2}$/.test(encoded)) throw new HttpsError('invalid-argument', 'Invalid lesson file.');
  const bytes = Buffer.from(encoded, 'base64');
  if (!bytes.length || bytes.length > 10 * 1024 * 1024 || bytes.toString('base64') !== encoded) throw new HttpsError('invalid-argument', 'Invalid lesson size or encoding.');
  if (lesson.contentType === 'application/pdf' && bytes.subarray(0,5).toString() !== '%PDF-') throw new HttpsError('invalid-argument', 'Upload a valid PDF.');
  if (lesson.contentType === 'text/plain') {
    try { new TextDecoder('utf-8', {fatal:true}).decode(bytes); }
    catch { throw new HttpsError('invalid-argument', 'Text lessons must use UTF-8.'); }
  }
  await getStorage().bucket().file(lesson.storagePath).save(bytes, {resumable:false, preconditionOpts:{ifGenerationMatch:0}, metadata:{contentType:lesson.contentType}});
  return { uploaded: true };
});
exports.getLessonFile = onCall(options, async r => {
  const uid = uidOf(r), lessonId = id(r.data.lessonId); await limit(uid, 'download', 30);
  const lesson = await db.runTransaction(async tx => {
    const { enrollment } = await member(tx, uid);
    const data = (await tx.get(db.doc(`classes/${enrollment.classId}/lessons/${lessonId}`))).data();
    if (data?.status !== 'published' || !data.storagePath) throw new HttpsError('not-found', 'Lesson file unavailable.');
    await checkLessonSource(tx, data, enrollment.classId);
    return data;
  });
  const file = getStorage().bucket().file(lesson.storagePath);
  const [metadata] = await file.getMetadata();
  if (Number(metadata.size) > 10 * 1024 * 1024) throw new HttpsError('failed-precondition', 'Lesson file is too large.');
  const [bytes] = await file.download();
  return { base64: bytes.toString('base64'), contentType: lesson.contentType };
});
exports.publishTextLesson = onCall(options, async r => {
  const uid = uidOf(r), classId = id(r.data.classId); await teacherClass(uid, classId);
  const ref = db.collection(`classes/${classId}/lessons`).doc();
  await ref.create({ title: text(r.data.title, 'Lesson title', 120), body: text(r.data.body, 'Lesson text', 100000), contentType: 'text/plain', teacherId: uid, status: 'published', publishedAt: FieldValue.serverTimestamp() });
  return { lessonId: ref.id };
});
exports.recordLessonRead = onCall(options, async r => {
  const uid = uidOf(r), lessonId = id(r.data.lessonId);
  return db.runTransaction(async tx => {
    const { enrollment, studentRef } = await member(tx, uid);
    const lesson = await tx.get(db.doc(`classes/${enrollment.classId}/lessons/${lessonId}`));
    if (lesson.data()?.status !== 'published') throw new HttpsError('not-found', 'Lesson unavailable.');
    await checkLessonSource(tx, lesson.data(), enrollment.classId);
    tx.set(studentRef.collection('lessonReads').doc(lessonId), { lessonId, openedAt: FieldValue.serverTimestamp() });
    return { recorded: true };
  });
});
exports.teacherStudentOverview = onCall(options, async r => {
  const uid = uidOf(r), classId = id(r.data.classId); await teacherClass(uid, classId);
  let query = db.collection(`classes/${classId}/students`).orderBy('__name__').limit(50);
  if (r.data.afterStudentId) query = query.startAfter(id(r.data.afterStudentId));
  const page = await query.get();
  return { students: page.docs.map(d => { const { inviteHash, ...student } = d.data(); return { studentId: d.id, ...student }; }), nextCursor: page.size === 50 ? page.docs.at(-1).id : null };
});
Object.assign(exports, require('./teacher_bridge')({ db, role, teacherClass, member, options, uidOf, id, text, hash, className }));
// Replaces the bridge's teacher-only importClassRoster with the same checks,
// generalised so an active administrator can import for the class's teacher.
exports.importClassRoster = onCall(options, async r => {
  const uid = uidOf(r), classId = id(r.data.classId);
  const actor = await rosterActor(uid, classId, r.data.teacherId), { teacherId } = actor;
  const roster = await db.collection('students').where('classId', '==', classId).limit(201).get();
  if (roster.size > 200) throw new HttpsError('resource-exhausted', 'Import classes of up to 200 students.');
  const mapped = roster.docs.map(d => {
    const s = d.data(), number = text(s.studentNumber, 'Student number', 64).toUpperCase();
    if (s.teacherId !== teacherId) throw new HttpsError('permission-denied', 'Roster owner mismatch.');
    return { ref: db.doc(`classes/${classId}/students/${hash(number)}`), number, legacyId: d.id, name: s.name || number };
  });
  if (new Set(mapped.map(s => s.number)).size !== mapped.length) throw new HttpsError('failed-precondition', 'Fix duplicate student numbers before importing.');
  await db.runTransaction(async tx => {
    const old = await Promise.all(mapped.map(s => tx.get(s.ref)));
    await recheckActor(tx, uid, classId, actor);
    for (let i = 0; i < mapped.length; i++) {
      const s = mapped[i], previous = old[i].data();
      if (previous?.legacyStudentId && previous.legacyStudentId !== s.legacyId) throw new HttpsError('failed-precondition', 'Student number already belongs to another roster entry.');
      // displayName is re-synced from the official roster (repairs names typed at join by older versions).
      tx.set(s.ref, { legacyStudentId: s.legacyId, studentNumber: s.number, teacherId, displayName: s.name,
        ...(!previous ? { active: true, uid: null, summary: summarize(initial()), createdAt: FieldValue.serverTimestamp() } : {}),
      }, { merge: true });
    }
  });
  return { imported: mapped.length };
});
