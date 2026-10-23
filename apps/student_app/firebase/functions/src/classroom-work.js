'use strict';
const {getFirestore,FieldValue}=require('firebase-admin/firestore');
const {onCall,HttpsError}=require('firebase-functions/v2/https');
const {createHash}=require('node:crypto');
const options={region:'asia-southeast1',enforceAppCheck:process.env.FUNCTIONS_EMULATOR!=='true'};
const validId=v=>typeof v==='string'&&/^[\w-]{1,128}$/.test(v);
async function member(tx,db,uid){
 const e=(await tx.get(db.doc(`enrollments/${uid}`))).data();
 if(!e?.active)throw new HttpsError('permission-denied','Join your class first.');
 const [s,c,t]=await Promise.all([tx.get(db.doc(`classes/${e.classId}/students/${e.studentId}`)),tx.get(db.doc(`classes/${e.classId}`)),tx.get(db.doc(`users/${e.teacherId}`))]);
 const student=s.data(),cls=c.data();
 if(student?.active!==true||student.uid!==uid||cls?.teacherId!==e.teacherId||cls.active===false||cls.status==='archived'||t.data()?.role!=='teacher'||t.data()?.active!==true||!student.legacyStudentId)throw new HttpsError('permission-denied','Class access is inactive.');
 const roster=(await tx.get(db.doc(`students/${student.legacyStudentId}`))).data();
 if(roster?.classId!==e.classId||roster.teacherId!==e.teacherId)throw new HttpsError('permission-denied','Roster changed. Contact your teacher.');
 return {e,student,cls,roster};
}
function assigned(work,m){return work&&work.status==='published'&&work.classId===m.e.classId&&work.teacherId===m.e.teacherId&&(!work.assignedStudentIds?.length||work.assignedStudentIds.includes(m.student.legacyStudentId));}
function supported(work){return ['quiz','boss'].includes(work.type)||(work.type==='activity'&&work.submissionType==='text');}
function normalize(s){return String(s??'').normalize('NFKC').trim().toLocaleLowerCase();}
function grade(questions,answers){
 if(!Array.isArray(questions)||questions.length===0||questions.length>100||!Array.isArray(answers)||answers.length!==questions.length)throw new HttpsError('invalid-argument','Answer every question.');
 let score=0,maxScore=0;
 questions.forEach((q,i)=>{
   if(!Number.isInteger(q.points)||q.points<=0)throw new HttpsError('failed-precondition','Your teacher needs to review the question points.');
   const a=answers[i];maxScore+=q.points;
   if(q.type==='shortAnswer'){
     if(typeof a!=='string'||!a.trim()||a.length>1000)throw new HttpsError('invalid-argument','Complete the short answers.');
     if(normalize(a)===normalize(q.answer))score+=q.points;
   }else{
     if(!Number.isInteger(a)||a<0||a>=q.choices.length)throw new HttpsError('invalid-argument','Choose a valid answer.');
     if(a===q.correctIndex)score+=q.points;
   }
 });return {score,maxScore};
}
function uid(r){if(!r.auth)throw new HttpsError('unauthenticated','Sign in first.');return r.auth.uid;}
const millis=v=>v?.toMillis?.()??null;
function workSummary(id,work,submission,now=Date.now()){
 const dueAt=millis(work.dueDate), returned=submission?.status==='returned';
 const visible=returned;
 return {id,title:work.title,type:work.type,description:work.description||'',instructions:work.content||work.description||'',
   topic:work.topic||'',topicId:work.topicId||null,dueAt,postedAt:millis(work.createdAt),points:work.points||0,timeLimitMinutes:work.timeLimitMinutes||null,
   status:submission?(returned?'Returned':'Turned in'):(dueAt&&dueAt<now?'Missing':'Assigned'),
   submitted:!!submission,score:visible?(submission?.score??null):null,maxScore:submission?.maxScore??work.points??0,
   feedback:returned?(submission?.privateFeedback||''):'',allowLate:work.allowLate===true};
}
const getStudentClassroom=onCall(options,async r=>{
 const user=uid(r),db=getFirestore();
 return db.runTransaction(async tx=>{
   const m=await member(tx,db,user);
   const [works,lessons,posts,allPosts,teacher,topics]=await Promise.all([
     tx.get(db.collection('classwork').where('classId','==',m.e.classId).where('status','==','published').limit(100)),
     tx.get(db.collection(`classes/${m.e.classId}/lessons`).where('status','==','published').limit(100)),
     tx.get(db.collection('announcements').where('teacherId','==',m.e.teacherId).where('classId','==',m.e.classId).limit(100)),
     tx.get(db.collection('announcements').where('teacherId','==',m.e.teacherId).where('classId','==',null).limit(100)),
     tx.get(db.doc(`teachers/${m.e.teacherId}`)),
     tx.get(db.collection(`classes/${m.e.classId}/topics`).limit(100)),
   ]);
   const accessible=works.docs.filter(d=>assigned(d.data(),m)&&supported(d.data()));
   const submissions=await Promise.all(accessible.map(d=>tx.get(db.doc(`submissions/${d.id}_${m.student.legacyStudentId}`))));
   const items=accessible.map((d,i)=>workSummary(d.id,d.data(),submissions[i].data()));
   const announcements=[...posts.docs,...allPosts.docs].filter(d=>{
     const p=d.data();return p.status==='published'||(p.status==='scheduled'&&millis(p.publishAt)!==null&&millis(p.publishAt)<=Date.now());
   }).map(d=>({id:d.id,title:d.data().title||'Announcement',body:d.data().body||'',pinned:d.data().pinned===true,
     postedAt:millis(d.data().publishAt)||millis(d.data().createdAt)}));
   return {serverNow:Date.now(),className:m.e.className||m.cls.name||`Grade ${m.cls.gradeLevel} ${m.cls.section||''}`,
     subject:m.cls.subject||'Araling Panlipunan',gradeLevel:m.cls.gradeLevel||null,
     teacherName:teacher.data()?.displayName||teacher.data()?.name||'Your teacher',
     studentName:m.roster.name,studentNumber:m.e.studentNumber,items,announcements,
     topics:topics.docs.map(d=>({id:d.id,name:d.data().name,position:d.data().position||0})).sort((a,b)=>a.position-b.position),
     materials:lessons.docs.filter(d=>!d.data().sourceClassworkId||works.docs.some(w=>w.id===d.data().sourceClassworkId&&w.data().teacherId===m.e.teacherId&&!w.data().assignedStudentIds?.length)).map(d=>({id:d.id,title:d.data().title,contentType:d.data().contentType,
       topicId:works.docs.find(w=>w.id===d.data().sourceClassworkId)?.data().topicId||null,
       postedAt:millis(d.data().publishedAt),...(typeof d.data().body==='string'?{body:d.data().body}:{}),
       ...(typeof d.data().storagePath==='string'?{storagePath:d.data().storagePath}:{})}))};
 });
});
const listStudentActivities=onCall(options,async r=>{
 const user=uid(r),db=getFirestore();
 return db.runTransaction(async tx=>{
   const m=await member(tx,db,user),snap=await tx.get(db.collection('classwork').where('classId','==',m.e.classId).where('status','==','published').limit(100));
   const docs=snap.docs.filter(d=>assigned(d.data(),m)&&supported(d.data()));
   const subs=await Promise.all(docs.map(d=>tx.get(db.doc(`submissions/${d.id}_${m.student.legacyStudentId}`))));
   return {items:docs.map((d,i)=>workSummary(d.id,d.data(),subs[i].data()))};
 });
});
const beginStudentActivity=onCall(options,async r=>{
 const user=uid(r),workId=r.data?.workId;if(!validId(workId))throw new HttpsError('invalid-argument','Activity required.');
 const db=getFirestore();return db.runTransaction(async tx=>{
   const m=await member(tx,db,user),work=(await tx.get(db.doc(`classwork/${workId}`))).data();
   if(!assigned(work,m)||!supported(work))throw new HttpsError('not-found','Activity is no longer available.');
   const q=(await tx.get(db.doc(`classwork/${workId}/private/questions`))).data()?.questions||[];
   const sub=await tx.get(db.doc(`submissions/${workId}_${m.student.legacyStudentId}`));
   if(sub.exists)return {...workSummary(workId,work,sub.data()),submitted:true};
   const attemptRef=db.doc(`studentAttempts/${user}_${workId}`),attempt=await tx.get(attemptRef);
   const revision=createHash('sha256').update(JSON.stringify(q)).digest('hex');
   const startedAt=attempt.data()?.startedAt??Date.now(),serverNow=Date.now();
   if(!attempt.exists)tx.create(attemptRef,{startedAt,revision});
   return {...workSummary(workId,work,null),startedAt,serverNow,deadline:work.timeLimitMinutes>0?startedAt+work.timeLimitMinutes*60000:null,
     questions:q.map(x=>({id:x.id,text:x.text,type:x.type,choices:x.choices,points:x.points}))};
 });
});
const submitStudentActivity=onCall(options,async r=>{
 const user=uid(r),workId=r.data?.workId;if(!validId(workId))throw new HttpsError('invalid-argument','Activity required.');
 const db=getFirestore();return db.runTransaction(async tx=>{
   const m=await member(tx,db,user),work=(await tx.get(db.doc(`classwork/${workId}`))).data();
   if(!assigned(work,m)||!supported(work))throw new HttpsError('not-found','Activity is no longer available.');
   const ref=db.doc(`submissions/${workId}_${m.student.legacyStudentId}`),existing=await tx.get(ref);
   if(existing.exists)return {...workSummary(workId,work,existing.data()),submitted:true};
   const attempt=(await tx.get(db.doc(`studentAttempts/${user}_${workId}`))).data();
   const q=(await tx.get(db.doc(`classwork/${workId}/private/questions`))).data()?.questions||[];
   if(!attempt)throw new HttpsError('failed-precondition','Open the activity before submitting.');
   const revision=createHash('sha256').update(JSON.stringify(q)).digest('hex');
   if(attempt.revision!==revision)throw new HttpsError('failed-precondition','The teacher updated this activity. Ask them to reopen your attempt.');
   if(work.timeLimitMinutes>0&&Date.now()>attempt.startedAt+work.timeLimitMinutes*60000)throw new HttpsError('deadline-exceeded','The activity time limit has ended. Contact your teacher.');
   if(work.allowLate!==true&&work.dueDate?.toMillis?.()<Date.now())throw new HttpsError('failed-precondition','The submission deadline has passed.');
   const text=r.data.textResponse;
   let result={score:null,maxScore:work.points||0};
   if(work.type==='activity'){
     if(typeof text!=='string'||!text.trim()||text.length>10000)throw new HttpsError('invalid-argument','Enter a response of at most 10000 characters.');
   }else{
     const graded=grade(q,r.data.answers);result={score:work.autoGrade===false?null:graded.score,maxScore:graded.maxScore};
   }
   const returned=result.score!==null&&work.showScoreImmediately!==false;
   tx.create(ref,{teacherId:m.e.teacherId,classId:m.e.classId,studentId:m.student.legacyStudentId,studentName:m.roster.name,
     gradeLevel:m.cls.gradeLevel,classworkId:workId,classworkTitle:work.title,classworkType:work.type,
     status:returned?'returned':'pending',...result,submittedAt:FieldValue.serverTimestamp(),
     ...(returned?{returnedAt:FieldValue.serverTimestamp()}:{}),
     textResponse:work.type==='activity'?text.trim():'',answers:work.type==='activity'?[]:r.data.answers});
   return {submitted:true,score:work.showScoreImmediately!==false?result.score:null,maxScore:result.maxScore};
 });
});
module.exports={getStudentClassroom,listStudentActivities,beginStudentActivity,submitStudentActivity,grade,workSummary};
