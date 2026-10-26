'use strict';
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {days}=require('./progress');
const {tracks}=require('./grade-quests');
// Chapter gating needs IDs only; grade catalogs have different lesson metadata.
const gradeVenues=tracks.flatMap(t=>t.markahan.venues.map(v=>({id:v.id,days:v.days.map(d=>({id:d.id}))})));
const allDays=[...days,...gradeVenues.flatMap(v=>v.days.map(d=>({...d,venue:v})))];
const venueIds=[...new Set(allDays.map(d=>d.venue.id))];
function gateForAction(state,action,payload){
 if(!['selectDay','answerLearning','collectEvidence','useHint','completeDay','arriveDay'].includes(action))return null;
 const dayId=['selectDay','arriveDay'].includes(action)?payload.id:state?.journey?.currentDayId;
 return allDays.find(d=>d.id===dayId)?.venue.id || null;
}
async function checkChapterGate(tx,db,enrollment,state,action,payload){
 const venueId=gateForAction(state,action,payload);
 if(!venueId)return;
 const gate=await tx.get(db.doc(`classes/${enrollment.classId}/chapterGates/${venueId}`));
 if(gate.data()?.locked===true)throw new HttpsError('failed-precondition','Your teacher has locked this chapter. Please check with your teacher.');
}
const setChapterGate=onCall({region:'asia-southeast1',enforceAppCheck:process.env.FUNCTIONS_EMULATOR!=='true'},async r=>{
 if(!r.auth)throw new HttpsError('unauthenticated','Sign in first.');
 const {classId,venueId,locked}=r.data||{};
 if(typeof classId!=='string'||!/^[\w-]{1,128}$/.test(classId)||!venueIds.includes(venueId)||typeof locked!=='boolean')throw new HttpsError('invalid-argument','Choose a class, chapter and lock state.');
 const db=getFirestore();
 await db.runTransaction(async tx=>{
   const [cls,user]=await Promise.all([tx.get(db.doc(`classes/${classId}`)),tx.get(db.doc(`users/${r.auth.uid}`))]);
   if(cls.data()?.teacherId!==r.auth.uid||user.data()?.role!=='teacher'||user.data()?.active!==true)throw new HttpsError('permission-denied','Only the assigned active teacher can change chapter locks.');
   const track=tracks.find(t=>t.markahan.venues.some(v=>v.id===venueId));
   if(track&&track.gradeLevel!==cls.data().gradeLevel)throw new HttpsError('invalid-argument','Choose a chapter for this class grade.');
   tx.set(db.doc(`classes/${classId}/chapterGates/${venueId}`),{locked,teacherId:r.auth.uid,updatedAt:FieldValue.serverTimestamp()});
 });
 return {venueId,locked};
});
module.exports={setChapterGate,checkChapterGate,gateForAction};
