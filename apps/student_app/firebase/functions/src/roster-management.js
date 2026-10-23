'use strict';
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {createHash}=require('node:crypto');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const validId=v=>typeof v==='string'&&/^[\w-]{1,128}$/.test(v);
const updateStudentRoster=onCall({region:'asia-southeast1',enforceAppCheck:process.env.FUNCTIONS_EMULATOR!=='true'},async r=>{
 if(!r.auth)throw new HttpsError('unauthenticated','Sign in first.');
 const {recordId,classId,name,studentNumber}=r.data||{};
 if(!validId(recordId)||!validId(classId)||typeof name!=='string'||!name.trim()||name.trim().length>100)throw new HttpsError('invalid-argument','Choose a student, class and valid name.');
 const db=getFirestore();return db.runTransaction(async tx=>{
   const [actor,record,target]=await Promise.all([tx.get(db.doc(`users/${r.auth.uid}`)),tx.get(db.doc(`students/${recordId}`)),tx.get(db.doc(`classes/${classId}`))]);
   if((actor.data()?.role!=='admin'&&actor.data()?.admin!==true)||actor.data()?.active!==true)throw new HttpsError('permission-denied','Active administrator required.');
   const old=record.data(),cls=target.data();
   if(!old||!cls||cls.status==='archived'||cls.active===false)throw new HttpsError('not-found','Student or target class unavailable.');
   if(typeof studentNumber!=='string'||studentNumber.trim().toUpperCase()!==old.studentNumber.trim().toUpperCase())throw new HttpsError('failed-precondition','Official student numbers cannot change after issuance.');
   const teacher=(await tx.get(db.doc(`users/${cls.teacherId}`))).data();
   if(teacher?.role!=='teacher'||teacher.active!==true)throw new HttpsError('failed-precondition','Target teacher is inactive.');
   const studentId=createHash('sha256').update(old.studentNumber.trim().toUpperCase()).digest('hex');
   const oldRef=db.doc(`classes/${old.classId}/students/${studentId}`),newRef=db.doc(`classes/${classId}/students/${studentId}`);
   const [student,state,other]=await Promise.all([tx.get(oldRef),tx.get(oldRef.collection('progress').doc('state')),tx.get(newRef)]);
   if(other.exists&&other.data().legacyStudentId!==recordId)throw new HttpsError('already-exists','That student number already exists in the target class.');
   const moving=old.classId!==classId;
   tx.update(record.ref,{name:name.trim(),classId,teacherId:cls.teacherId,gradeLevel:cls.gradeLevel,updatedAt:FieldValue.serverTimestamp()});
   if(student.exists){
     if(moving){
       if(student.data().uid)tx.set(db.doc(`enrollments/${student.data().uid}`),{active:false},{merge:true});
       if(student.data().inviteHash)tx.delete(db.doc(`studentInvites/${student.data().inviteHash}`));
       tx.update(oldRef,{active:false,uid:null,inviteHash:null});
       tx.set(newRef,{...student.data(),teacherId:cls.teacherId,active:true,uid:null,inviteHash:null,displayName:name.trim(),updatedAt:FieldValue.serverTimestamp()});
       if(state.exists)tx.set(newRef.collection('progress').doc('state'),{...state.data(),name:name.trim()});
       tx.set(db.doc(`studentNumbers/${studentId}`),{classId,studentId,legacyStudentId:recordId},{merge:true});
     }else tx.update(oldRef,{displayName:name.trim()});
   }
   return {updated:true,moved:moving,rejoinRequired:moving};
 });
});
module.exports={updateStudentRoster};
