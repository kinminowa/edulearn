import { FieldValue } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions/v2';
import { onDocumentUpdated } from 'firebase-functions/v2/firestore';

import { db, soft } from '../shared';

/** Everything a teacher sees is stamped with teacherId; these follow the class. */
const CLASS_SCOPED = [
  'students', 'classwork', 'submissions', 'announcements', 'activity', 'missingWork', 'attendance',
  'conversations', 'pointAwards', 'rewardRequests',
];
/** classes/{classId}/… collections written by the student-app backend. */
const CLASS_SUBCOLLECTIONS = ['students', 'lessons'];

/**
 * When an admin reassigns a class to another teacher, move every document
 * of that class to the new teacher so it appears on their dashboard (and
 * disappears from the previous teacher's).
 */
export const onClassReassigned = onDocumentUpdated('classes/{classId}', async (event) => {
  const before = event.data?.before.data();
  const after = event.data?.after.data();
  if (!before || !after || before.teacherId === after.teacherId) return;

  const classId = event.params.classId;
  // Events can arrive out of order (A→B, then B→C); only the latest owner is applied.
  const current = await db.collection('classes').doc(classId).get();
  if (current.get('teacherId') !== after.teacherId) {
    logger.info('Class reassignment superseded', { classId, to: after.teacherId });
    return;
  }

  const writer = db.bulkWriter();
  let moved = 0;
  for (const name of CLASS_SCOPED) {
    const snap = await db.collection(name).where('classId', '==', classId).get();
    for (const doc of snap.docs) {
      writer.update(doc.ref, { teacherId: after.teacherId }).catch(soft(`${name}/${doc.id}`));
      moved++;
    }
  }
  // Student-app records under the class (roster mirror, lessons) follow too,
  // so the roster check (students/{id}.teacherId == record.teacherId) holds.
  for (const name of CLASS_SUBCOLLECTIONS) {
    const snap = await db.collection('classes').doc(classId).collection(name).get();
    for (const doc of snap.docs) {
      if (doc.get('teacherId') === after.teacherId) continue;
      writer.update(doc.ref, { teacherId: after.teacherId }).catch(soft(`classes/${classId}/${name}/${doc.id}`));
      moved++;
    }
  }
  // Enrollments and unused join codes were issued under the previous teacher
  // and are already rejected (teacherId no longer matches the class). Mark
  // them inactive explicitly; progress stays under the class, so a student
  // keeps everything after joining with a code from the new teacher/admin.
  // lastUpdateTime makes these no-ops if a student re-joined in the meantime.
  let invalidated = 0;
  const enrollments = await db.collection('enrollments').where('classId', '==', classId).get();
  for (const doc of enrollments.docs) {
    if (doc.get('active') !== true || doc.get('teacherId') === after.teacherId) continue;
    writer.update(doc.ref, {
      active: false,
      inactiveReason: 'classReassigned',
      inactiveAt: FieldValue.serverTimestamp(),
    }, { lastUpdateTime: doc.updateTime }).catch(soft(`enrollments/${doc.id}`));
    invalidated++;
  }
  const invites = await db.collection('studentInvites').where('classId', '==', classId).get();
  for (const doc of invites.docs) {
    if (doc.get('consumedBy') || doc.get('teacherId') === after.teacherId) continue;
    writer.delete(doc.ref, { lastUpdateTime: doc.updateTime }).catch(soft(`studentInvites/${doc.id}`));
    invalidated++;
  }
  writer.set(db.collection('teachers').doc(after.teacherId).collection('notifications').doc(), {
    kind: 'general',
    title: `You've been assigned Grade ${after.gradeLevel} – ${after.section}`,
    read: false,
    createdAt: FieldValue.serverTimestamp(),
  }).catch(soft('notification'));
  await writer.close();
  logger.info('Class reassigned', { classId, from: before.teacherId, to: after.teacherId, moved, invalidated });
});
