const {test,after}=require('node:test'),assert=require('node:assert/strict'),{randomUUID}=require('node:crypto');
process.env.GCLOUD_PROJECT='demo-edulearn';process.env.FIRESTORE_EMULATOR_HOST='127.0.0.1:8080';process.env.FIREBASE_AUTH_EMULATOR_HOST='127.0.0.1:9099';
const {initializeApp:adminApp,deleteApp:deleteAdmin}=require('firebase-admin/app');
const {getAuth:adminAuth}=require('firebase-admin/auth');
const {getFirestore:adminDb}=require('firebase-admin/firestore');
const {initializeApp,deleteApp}=require('firebase/app');
const {getAuth,connectAuthEmulator,signInWithEmailAndPassword,signInAnonymously}=require('firebase/auth');
const {getFunctions,connectFunctionsEmulator,httpsCallable}=require('firebase/functions');
const {getFirestore,connectFirestoreEmulator,doc,setDoc,writeBatch,Timestamp}=require('firebase/firestore');
const admin=adminApp({projectId:'demo-edulearn'},'retakes'),db=adminDb(admin),apps=[];
after(async()=>{await Promise.all(apps.map(deleteApp));await deleteAdmin(admin);});
async function client(email,password){const app=initializeApp({projectId:'demo-edulearn',apiKey:'demo-key',appId:'1:123:web:retakes'},randomUUID());apps.push(app);
 const auth=getAuth(app);connectAuthEmulator(auth,'http://127.0.0.1:9099',{disableWarnings:true});
 if(email)await signInWithEmailAndPassword(auth,email,password);else await signInAnonymously(auth);
 const firestore=getFirestore(app);connectFirestoreEmulator(firestore,'127.0.0.1',8080);
 const f=getFunctions(app,'asia-southeast1');connectFunctionsEmulator(f,'127.0.0.1',5001);
 return {db:firestore,call:async(name,data)=>(await httpsCallable(f,name)(data)).data};}
const code=e=>String(e.code||'').replace(/^functions\//,'');

test('quiz retakes keep the best score; teachers reopen stuck or used-up attempts',{timeout:240000},async()=>{
 const suffix=randomUUID().slice(0,8),password='Synthetic-only-4821!';
 const owner=await adminAuth(admin).createUser({email:`admin-${suffix}@example.test`,password,emailVerified:true});
 await adminAuth(admin).setCustomUserClaims(owner.uid,{role:'admin'});await db.doc(`users/${owner.uid}`).set({role:'admin',active:true});
 const a=await client(owner.email,password),email=`teacher-${suffix}@example.test`;
 const created=await a.call('createTeacherAccount',{displayName:'Retake Teacher',email});
 await adminAuth(admin).updateUser(created.uid,{password,emailVerified:true});
 const t=await client(email,password);
 const {classId}=await a.call('createClass',{teacherId:created.uid,gradeLevel:5,section:`Retake ${suffix}`,subject:'Araling Panlipunan'});
 const number=`RT-${suffix.toUpperCase()}`,issued=await a.call('provisionStudentAccount',{classId,name:'Retake Learner',studentNumber:number});
 const s=await client(),outsider=await client();
 const joined=await s.call('joinStudent',{studentNumber:number,code:issued.code});
 const studentId=(await db.doc(`classes/${classId}/students/${joined.studentId}`).get()).data().legacyStudentId;
 const quiz=async(attempts)=>{
  const workId=randomUUID(),batch=writeBatch(t.db);
  batch.set(doc(t.db,`classwork/${workId}`),{teacherId:created.uid,classId,title:`Retake quiz ${attempts}`,type:'quiz',status:'published',
   dueDate:Timestamp.fromMillis(Date.now()+86400000),points:5,autoGrade:true,attempts,assignedStudentIds:[],showScoreImmediately:true});
  batch.set(doc(t.db,`classwork/${workId}/private/questions`),{questions:[{id:'q1',type:'multipleChoice',text:'Select B',choices:['A','B'],correctIndex:1,points:5}]});
  await batch.commit();return workId;
 };
 const submission=workId=>db.doc(`submissions/${workId}_${studentId}`).get().then(d=>d.data());

 // Three attempts: 5, then 0 (best stays 5), then the limit is reached.
 const workId=await quiz(3);
 assert.equal((await s.call('beginStudentActivity',{workId})).attemptNumber,1);
 const first=await s.call('submitStudentActivity',{workId,answers:[1]});
 assert.deepEqual([first.score,first.attemptsUsed,first.canRetake],[5,1,true]);
 assert.equal((await s.call('beginStudentActivity',{workId})).submitted,true,'no retake without asking');
 assert.equal((await s.call('beginStudentActivity',{workId,retake:true})).attemptNumber,2);
 const second=await s.call('submitStudentActivity',{workId,answers:[0]});
 assert.deepEqual([second.score,second.attemptScore,second.attemptsUsed],[5,0,2]);
 const repeated=await s.call('submitStudentActivity',{workId,answers:[0]});
 assert.equal(repeated.attemptsUsed,2,'a repeated turn-in is not a new attempt');
 let saved=await submission(workId);
 assert.deepEqual([saved.score,saved.attemptCount,saved.attemptHistory.length,saved.status],[5,2,2,'returned']);
 await s.call('beginStudentActivity',{workId,retake:true});await s.call('submitStudentActivity',{workId,answers:[1]});
 const used=await s.call('beginStudentActivity',{workId,retake:true});
 assert.deepEqual([used.submitted,used.canRetake,used.attemptsUsed],[true,false,3]);

 // Only the class's teacher can reopen; reopening a turned-in quiz grants one more attempt.
 await assert.rejects(s.call('reopenStudentAttempt',{workId,studentId}),e=>code(e)==='permission-denied');
 await assert.rejects(outsider.call('reopenStudentAttempt',{workId,studentId}),e=>code(e)==='permission-denied');
 assert.equal((await t.call('reopenStudentAttempt',{workId,studentId})).extraAttempt,true);
 assert.equal((await s.call('beginStudentActivity',{workId,retake:true})).attemptNumber,4);
 assert.equal((await submission(workId)).extraAttempts,1);

 // Questions edited after the student started: stuck until the teacher reopens.
 const stuck=await quiz(1);
 await s.call('beginStudentActivity',{workId:stuck});
 await setDoc(doc(t.db,`classwork/${stuck}/private/questions`),{questions:[{id:'q1',type:'multipleChoice',text:'Select A',choices:['A','B'],correctIndex:0,points:5}]});
 await assert.rejects(s.call('submitStudentActivity',{workId:stuck,answers:[0]}),e=>code(e)==='failed-precondition');
 assert.equal((await t.call('reopenStudentAttempt',{workId:stuck,studentId})).extraAttempt,false);
 await s.call('beginStudentActivity',{workId:stuck});
 assert.equal((await s.call('submitStudentActivity',{workId:stuck,answers:[0]})).score,5);
});
