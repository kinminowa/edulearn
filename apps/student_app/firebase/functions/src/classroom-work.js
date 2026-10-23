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
// Retakes: auto-graded quizzes and Friday Boss only (text activities are teacher-graded).
// The submission keeps the highest score; every attempt is kept in attemptHistory.
const retakeable=work=>['quiz','boss'].includes(work.type)&&work.autoGrade!==false;
const attemptsUsed=submission=>submission?(submission.attemptCount||1):0;
// extraAttempts: one more each time the teacher reopens a turned-in attempt.
const attemptsAllowed=(work,submission)=>(Number.isInteger(work.attempts)&&work.attempts>0?work.attempts:1)+(submission?.extraAttempts||0);
function canRetake(work,submission,now=Date.now()){
 const dueAt=millis(work.dueDate);
 return !!submission&&retakeable(work)&&attemptsUsed(submission)<attemptsAllowed(work,submission)&&(work.allowLate===true||dueAt===null||dueAt>=now);
}
function workSummary(id,work,submission,now=Date.now()){
 const dueAt=millis(work.dueDate), returned=submission?.status==='returned';
 const visible=returned;
 return {id,title:work.title,type:work.type,description:work.description||'',instructions:work.content||work.description||'',
   topic:work.topic||'',topicId:work.topicId||null,dueAt,postedAt:millis(work.createdAt),points:work.points||0,timeLimitMinutes:work.timeLimitMinutes||null,
   status:submission?(returned?'Returned':'Turned in'):(dueAt&&dueAt<now?'Missing':'Assigned'),
   submitted:!!submission,score:visible?(submission?.score??null):null,maxScore:submission?.maxScore??work.points??0,
   feedback:returned?(submission?.privateFeedback||''):'',allowLate:work.allowLate===true,
   attemptsUsed:attemptsUsed(submission),attemptsAllowed:attemptsAllowed(work,submission),canRetake:canRetake(work,submission,now)};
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
   const attemptRef=db.doc(`studentAttempts/${user}_${workId}`),attempt=await tx.get(attemptRef);
   // A turned-in activity only reopens for an explicit retake ("Try again").
   if(sub.exists&&!(r.data?.retake===true&&canRetake(work,sub.data())))return {...workSummary(workId,work,sub.data()),submitted:true};
   const number=attemptsUsed(sub.data())+1;
   const revision=createHash('sha256').update(JSON.stringify(q)).digest('hex');
   // Attempt records from before retakes have no number: they belong to attempt 1.
   const fresh=!attempt.exists||(attempt.data().number??1)!==number;
   const startedAt=fresh?Date.now():attempt.data().startedAt,serverNow=Date.now();
   if(fresh)tx.set(attemptRef,{startedAt,revision,number});
   return {...workSummary(workId,work,sub.data()),submitted:false,attemptNumber:number,startedAt,serverNow,deadline:work.timeLimitMinutes>0?startedAt+work.timeLimitMinutes*60000:null,
     questions:q.map(x=>({id:x.id,text:x.text,type:x.type,choices:x.choices,points:x.points}))};
 });
});
const submitStudentActivity=onCall(options,async r=>{
 const user=uid(r),workId=r.data?.workId;if(!validId(workId))throw new HttpsError('invalid-argument','Activity required.');
 const db=getFirestore();return db.runTransaction(async tx=>{
   const m=await member(tx,db,user),work=(await tx.get(db.doc(`classwork/${workId}`))).data();
   if(!assigned(work,m)||!supported(work))throw new HttpsError('not-found','Activity is no longer available.');
   const ref=db.doc(`submissions/${workId}_${m.student.legacyStudentId}`),existing=await tx.get(ref),prior=existing.data();
   const attempt=(await tx.get(db.doc(`studentAttempts/${user}_${workId}`))).data();
   const q=(await tx.get(db.doc(`classwork/${workId}/private/questions`))).data()?.questions||[];
   const number=attemptsUsed(prior)+1;
   // Idempotent: a retried or repeated turn-in of a recorded attempt returns the saved result.
   // (A late retake falls through to the deadline check below and is rejected with a message.)
   if(prior&&(!attempt||(attempt.number??1)!==number||!retakeable(work)||attemptsUsed(prior)>=attemptsAllowed(work,prior)))return {...workSummary(workId,work,prior),submitted:true};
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
   const shown=work.showScoreImmediately!==false,entry={attempt:number,score:result.score,maxScore:result.maxScore,submittedAt:Date.now()};
   if(prior){
     // Retake: the gradebook keeps the highest score; the teacher's feedback stays.
     const best=prior.score==null?result.score:result.score==null?prior.score:Math.max(prior.score,result.score);
     const returned=best!==null&&shown;
     tx.update(ref,{score:best,maxScore:result.maxScore,attemptCount:number,attemptHistory:FieldValue.arrayUnion(entry),
       answers:r.data.answers,status:returned?'returned':'pending',submittedAt:FieldValue.serverTimestamp(),
       ...(returned?{returnedAt:FieldValue.serverTimestamp()}:{})});
     const after={...prior,score:best,attemptCount:number,status:returned?'returned':'pending'};
     return {...workSummary(workId,work,after),submitted:true,score:shown?best:null,attemptScore:shown?result.score:null,maxScore:result.maxScore};
   }
   const returned=result.score!==null&&shown;
   tx.create(ref,{teacherId:m.e.teacherId,classId:m.e.classId,studentId:m.student.legacyStudentId,studentName:m.roster.name,
     gradeLevel:m.cls.gradeLevel,classworkId:workId,classworkTitle:work.title,classworkType:work.type,
     status:returned?'returned':'pending',...result,submittedAt:FieldValue.serverTimestamp(),
     ...(returned?{returnedAt:FieldValue.serverTimestamp()}:{}),attemptCount:1,attemptHistory:[entry],
     textResponse:work.type==='activity'?text.trim():'',answers:work.type==='activity'?[]:r.data.answers});
   const after={score:result.score,maxScore:result.maxScore,attemptCount:1,status:returned?'returned':'pending'};
   return {...workSummary(workId,work,after),submitted:true,score:shown?result.score:null,attemptScore:shown?result.score:null,maxScore:result.maxScore};
 });
});
/**
 * Teacher → unsticks a student's activity. Before turn-in it clears the attempt
 * (expired timer, or questions edited after the student started); after a quiz
 * turn-in it grants one extra attempt.
 */
const reopenStudentAttempt=onCall(options,async r=>{
 const user=uid(r),workId=r.data?.workId,studentId=r.data?.studentId;
 if(!validId(workId)||!validId(studentId))throw new HttpsError('invalid-argument','Activity and student required.');
 const db=getFirestore();return db.runTransaction(async tx=>{
   const [w,t,s]=await Promise.all([tx.get(db.doc(`classwork/${workId}`)),tx.get(db.doc(`users/${user}`)),tx.get(db.doc(`students/${studentId}`))]);
   const work=w.data(),roster=s.data();
   if(!work||work.teacherId!==user||t.data()?.role!=='teacher'||t.data()?.active!==true||roster?.classId!==work.classId||roster.teacherId!==user)throw new HttpsError('permission-denied','Only this class’s teacher can reopen an attempt.');
   if(!supported(work))throw new HttpsError('failed-precondition','This classwork is not done in the student app.');
   const subRef=db.doc(`submissions/${workId}_${studentId}`);
   const [cls,sub,linked]=await Promise.all([tx.get(db.doc(`classes/${work.classId}`)),tx.get(subRef),tx.get(db.collection(`classes/${work.classId}/students`).where('legacyStudentId','==',studentId).limit(1))]);
   if(cls.data()?.teacherId!==user)throw new HttpsError('permission-denied','Only this class’s teacher can reopen an attempt.');
   if(sub.exists&&!retakeable(work))throw new HttpsError('failed-precondition','This work is already turned in. Use Remove submission on its review page to let the student hand it in again.');
   const studentUid=linked.docs[0]?.data().uid;
   if(studentUid)tx.delete(db.doc(`studentAttempts/${studentUid}_${workId}`));
   if(sub.exists)tx.update(subRef,{extraAttempts:FieldValue.increment(1)});
   return {reopened:true,extraAttempt:sub.exists,joined:!!studentUid};
 });
});
module.exports={getStudentClassroom,listStudentActivities,beginStudentActivity,submitStudentActivity,reopenStudentAttempt,grade,workSummary,canRetake};
