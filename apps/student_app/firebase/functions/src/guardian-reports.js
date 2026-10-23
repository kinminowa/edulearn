'use strict';
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {onSchedule}=require('firebase-functions/v2/scheduler');
function weekKey(now=new Date()){
 const local=new Date(now.getTime()+8*3600000),day=local.getUTCDay()||7;
 local.setUTCDate(local.getUTCDate()-day+1);
 return local.toISOString().slice(0,10);
}
function reportText(name,summary={},attendance={}){
 return `EduLearn weekly progress for ${name}\nCompleted quest days: ${summary.completedDays??0}\nDiscoveries: ${summary.discoveries??0}\nXP: ${summary.xp??0}\nCoins: ${summary.coins??0}\nAttendance this week — present: ${attendance.present??0}, late: ${attendance.late??0}, absent: ${attendance.absent??0}, excused: ${attendance.excused??0}.\nQuest progress is not a quiz grade. Contact the assigned teacher for academic feedback.`;
}
async function authorized(db,uid,classId){
 const [user,cls]=await Promise.all([db.doc(`users/${uid}`).get(),db.doc(`classes/${classId}`).get()]);
 if(user.data()?.active!==true||!(user.data()?.role==='admin'||user.data()?.admin===true||user.data()?.role==='teacher'&&cls.data()?.teacherId===uid))throw new HttpsError('permission-denied','Assigned teacher or active administrator required.');
 return cls.data();
}
const options={region:'asia-southeast1',enforceAppCheck:process.env.FUNCTIONS_EMULATOR!=='true'};
const setGuardianContact=onCall(options,async r=>{
 if(!r.auth)throw new HttpsError('unauthenticated','Sign in first.');
 const {classId,studentNumber,email,consent}=r.data||{};
 if(typeof classId!=='string'||!/^[\w-]{1,128}$/.test(classId)||typeof studentNumber!=='string'||typeof email!=='string'||email.length>254||!/^\S+@\S+\.\S+$/.test(email)||consent!==true)throw new HttpsError('invalid-argument','A valid guardian email and confirmed consent are required.');
 const db=getFirestore();await authorized(db,r.auth.uid,classId);
 const roster=await db.collection('students').where('classId','==',classId).where('studentNumber','==',studentNumber.trim().toUpperCase()).get();
 if(roster.size!==1)throw new HttpsError('failed-precondition','A unique official roster entry is required.');
 await roster.docs[0].ref.update({guardianEmail:email.trim().toLowerCase(),guardianConsent:true,guardianContactUpdatedBy:r.auth.uid,guardianContactUpdatedAt:FieldValue.serverTimestamp()});
 return {saved:true};
});
async function queueClassReport(db,classId,now=new Date()){
 const [cls,students,attendance]=await Promise.all([
   db.doc(`classes/${classId}`).get(),db.collection('students').where('classId','==',classId).get(),
   db.collection('attendance').where('classId','==',classId).get(),
 ]);
 let queued=0;const period=weekKey(now),from=Date.parse(`${period}T00:00:00+08:00`);
 for(const student of students.docs){
   const d=student.data();if(d.guardianConsent!==true||typeof d.guardianEmail!=='string')continue;
   const counts={present:0,late:0,absent:0,excused:0};
   for(const day of attendance.docs){const a=day.data(),date=a.date?.toMillis?.()??Date.parse(a.date);if(date>=from&&date<=now.getTime()){const mark=a.marks?.[student.id];if(mark in counts)counts[mark]++;}}
   const ref=db.doc(`guardianReports/${student.id}_${period}`);
   try{await ref.create({studentId:student.id,classId,teacherId:cls.data()?.teacherId,week:period,to:d.guardianEmail,
     subject:'EduLearn weekly progress',text:reportText(d.name,d.gameSummary,counts),status:'preview',createdAt:FieldValue.serverTimestamp(),
     deliveryNote:'Local preview only. Email transport has not been configured; no email was sent.'});queued++;}
   catch(e){if(e.code!==6)throw e;}
 }
 return {queued,week:period,delivery:'preview-only'};
}
const previewGuardianReports=onCall(options,async r=>{
 if(!r.auth)throw new HttpsError('unauthenticated','Sign in first.');
 const classId=r.data?.classId;if(typeof classId!=='string'||!/^[\w-]{1,128}$/.test(classId))throw new HttpsError('invalid-argument','Class required.');
 const db=getFirestore();await authorized(db,r.auth.uid,classId);return queueClassReport(db,classId);
});
const weeklyGuardianReports=onSchedule({region:'asia-southeast1',schedule:'0 18 * * 5',timeZone:'Asia/Manila'},async()=>{
 const db=getFirestore(),classes=await db.collection('classes').where('status','==','active').get();
 for(const cls of classes.docs)await queueClassReport(db,cls.id);
});
module.exports={setGuardianContact,previewGuardianReports,weeklyGuardianReports,reportText,weekKey,queueClassReport};
