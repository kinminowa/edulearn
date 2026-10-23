'use strict';
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { FieldValue } = require('firebase-admin/firestore');
const { getStorage } = require('firebase-admin/storage');
const { summarize, initial } = require('./progress');

module.exports = ({ db, teacherClass, options, uidOf, id, text, hash }) => ({
  importClassRoster: onCall(options, async r => {
    const uid = uidOf(r), classId = id(r.data.classId);
    await teacherClass(uid, classId);
    const roster = await db.collection('students').where('classId', '==', classId).limit(201).get();
    if (roster.size > 200) throw new HttpsError('resource-exhausted', 'Import classes of up to 200 students.');
    const mapped = roster.docs.map(d => {
      const s = d.data(), number = text(s.studentNumber, 'Student number', 64).toUpperCase();
      if (s.teacherId !== uid) throw new HttpsError('permission-denied', 'Roster owner mismatch.');
      return { ref: db.doc(`classes/${classId}/students/${hash(number)}`), number, legacyId: d.id, name: s.name || number };
    });
    if (new Set(mapped.map(s => s.number)).size !== mapped.length) throw new HttpsError('failed-precondition', 'Fix duplicate student numbers before importing.');
    await db.runTransaction(async tx => {
      const old = await Promise.all(mapped.map(s => tx.get(s.ref)));
      const cls = (await tx.get(db.doc(`classes/${classId}`))).data();
      const approval = (await tx.get(db.doc(`users/${uid}`))).data();
      if (cls?.teacherId !== uid || cls.active === false || cls.status === 'archived' || approval?.role !== 'teacher' || approval.active !== true) throw new HttpsError('permission-denied', 'Class changed.');
      for (let i = 0; i < mapped.length; i++) {
        const s = mapped[i], previous = old[i].data();
        if (previous?.legacyStudentId && previous.legacyStudentId !== s.legacyId) throw new HttpsError('failed-precondition', 'Student number already belongs to another roster entry.');
        tx.set(s.ref, { legacyStudentId: s.legacyId, studentNumber: s.number, teacherId: uid,
          ...(!previous ? { active: true, uid: null, displayName: s.name, summary: summarize(initial()), createdAt: FieldValue.serverTimestamp() } : {}),
        }, { merge: true });
      }
    });
    return { imported: mapped.length };
  }),

  // Explicit adapter for the existing teacher Classwork editor. Copies bytes
  // from owner-controlled Storage paths, never URLs supplied by a client.
  syncTeacherLesson: onCall({ ...options, timeoutSeconds: 120 }, async r => {
    const uid = uidOf(r), classId = id(r.data.classId), sourceId = id(r.data.classworkId);
    await teacherClass(uid, classId);
    const sourceRef = db.doc(`classwork/${sourceId}`), source = await sourceRef.get(), d = source.data();
    if (d && (d.classId !== classId || d.teacherId !== uid)) throw new HttpsError('permission-denied', 'Lesson owner mismatch.');
    const visible = d && ['lesson', 'material'].includes(d.type) && d.status === 'published' && (!d.assignedStudentIds || d.assignedStudentIds.length === 0);
    const revision = hash(JSON.stringify(d || {})).slice(0, 24);
    const sourceKey = hash(sourceId).slice(0,24);
    const incoming = [], skipped = [];
    if (visible) {
      const body = [d.objectives, d.content || d.description].filter(v => typeof v === 'string' && v.trim()).join('\n\n');
      if (body) {
        const lessonId = `cw_${sourceKey}_${revision}_text`, storagePath = `classes/${classId}/lessons/${lessonId}/source`;
        const bytes = Buffer.from(body.slice(0,100000));
        await getStorage().bucket().file(storagePath).save(bytes, { resumable:false, metadata:{contentType:'text/plain'} });
        incoming.push({ lessonId, title:text(d.title,'Title',200), storagePath, bytes:bytes.length, contentType:'text/plain' });
      }
      const attachments = Array.isArray(d.attachments) ? d.attachments.slice(0, 10) : [];
      for (let i = 0; i < attachments.length; i++) {
        const a = attachments[i], path = a.storagePath;
        const contentType = /\.pdf$/i.test(a.name || '') ? 'application/pdf' : /\.txt$/i.test(a.name || '') ? 'text/plain' : null;
        if (!contentType || a.kind !== 'file' || typeof path !== 'string' || ![`lessons/${uid}/`, `stream/${uid}/`].some(p => path.startsWith(p)) || path.includes('..')) { skipped.push(a.name || 'Unsupported attachment'); continue; }
        const bucket = getStorage().bucket(), file = bucket.file(path);
        const [metadata] = await file.getMetadata();
        if (Number(metadata.size) <= 0 || Number(metadata.size) > 10 * 1024 * 1024) { skipped.push(a.name); continue; }
        const [bytes] = await file.download();
        if (bytes.length > 10 * 1024 * 1024) throw new HttpsError('invalid-argument', 'Lesson exceeds 10 MB.');
        if (contentType === 'application/pdf' && bytes.subarray(0, 5).toString() !== '%PDF-') throw new HttpsError('invalid-argument', 'Invalid PDF.');
        if (contentType === 'text/plain') { try { new TextDecoder('utf-8', { fatal: true }).decode(bytes); } catch { throw new HttpsError('invalid-argument', 'Use UTF-8 text.'); } }
        const lessonId = `cw_${sourceKey}_${revision}_${i}_${hash(bytes).slice(0,12)}`;
        const storagePath = `classes/${classId}/lessons/${lessonId}/source`;
        try { await bucket.file(storagePath).save(bytes, { resumable:false, preconditionOpts:{ifGenerationMatch:0}, metadata:{contentType} }); }
        catch (e) { if (![409, 412].includes(Number(e.code))) throw e; }
        incoming.push({ lessonId, title: `${d.title} · ${a.name}`.slice(0,200), contentType, storagePath, bytes: bytes.length });
      }
    }
    await db.runTransaction(async tx => {
      const latest = await tx.get(sourceRef);
      const cls = (await tx.get(db.doc(`classes/${classId}`))).data();
      const approval = (await tx.get(db.doc(`users/${uid}`))).data();
      const existing = await tx.get(db.collection(`classes/${classId}/lessons`).where('sourceClassworkId','==',sourceId));
      if (hash(JSON.stringify(latest.data() || {})).slice(0,24) !== revision) throw new HttpsError('aborted', 'Lesson changed. Sync again.');
      if (cls?.teacherId !== uid || cls.active === false || cls.status === 'archived' || approval?.role !== 'teacher' || approval.active !== true) throw new HttpsError('permission-denied', 'Class access changed.');
      const ids = new Set(incoming.map(l => l.lessonId));
      for (const old of existing.docs) if (!ids.has(old.id)) tx.update(old.ref, { status:'archived' });
      for (const { lessonId, ...lesson } of incoming) tx.set(db.doc(`classes/${classId}/lessons/${lessonId}`), { ...lesson, teacherId:uid, sourceClassworkId:sourceId, status:'published', publishedAt:FieldValue.serverTimestamp() });
    });
    return { published:incoming.length, skipped, restricted: visible === false && !!d?.assignedStudentIds?.length };
  }),
});
