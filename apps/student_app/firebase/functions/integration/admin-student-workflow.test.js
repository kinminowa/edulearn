// Admin → teacher → student account workflow. Synthetic data only; runs
// against the local emulators (npm run test:integration under emulators:exec).
const {test,after}=require('node:test');
const assert=require('node:assert/strict');
const {randomUUID}=require('node:crypto');
const {initializeApp:adminApp}=require('firebase-admin/app');
const {getAuth:adminAuth}=require('firebase-admin/auth');
const {getFirestore:adminDb}=require('firebase-admin/firestore');
const {initializeApp,deleteApp}=require('firebase/app');
const {getAuth,connectAuthEmulator,signInAnonymously,signInWithEmailAndPassword}=require('firebase/auth');
const {getFunctions,connectFunctionsEmulator,httpsCallable}=require('firebase/functions');
const {getFirestore,connectFirestoreEmulator,doc,getDoc}=require('firebase/firestore');
process.env.GCLOUD_PROJECT='demo-edulearn';
process.env.FIRESTORE_EMULATOR_HOST='127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST='127.0.0.1:9099';
const admin=adminApp({projectId:'demo-edulearn'},'admin-workflow'), db=adminDb(admin), apps=[];
after(async()=>{await Promise.all(apps.map(deleteApp));});
const password='Synthetic-test-only-4821';
// Mirrors what the admin website's createTeacherAccount / setAdminRole provision.
async function client(kind){
 const app=initializeApp({projectId:'demo-edulearn',apiKey:'demo-key',appId:'1:123:web:adminflow'},randomUUID());apps.push(app);
 const auth=getAuth(app);connectAuthEmulator(auth,'http://127.0.0.1:9099',{disableWarnings:true});
 const firestore=getFirestore(app);connectFirestoreEmulator(firestore,'127.0.0.1',8080);
 const functions=getFunctions(app,'asia-southeast1');connectFunctionsEmulator(functions,'127.0.0.1',5001);
 if(kind==='anonymous') await signInAnonymously(auth);
 else {
   const email=`${kind}-${randomUUID()}@example.test`;
   const user=await adminAuth(admin).createUser({email,password,emailVerified:true,displayName:`Synthetic ${kind}`});
   if(kind==='admin') await db.doc(`users/${user.uid}`).set({role:'admin',admin:true,active:true});
   if(kind==='teacher'){
     await db.doc(`users/${user.uid}`).set({role:'teacher',active:true,email});
     await db.doc(`teachers/${user.uid}`).set({role:'teacher',displayName:'Synthetic Teacher',email,status:'active'});
   }
   // kind==='selfRegistered': verified email but never approved (no users/teachers docs).
   await signInWithEmailAndPassword(auth,email,password);
 }
 return {uid:auth.currentUser.uid,db:firestore,call:async(name,data)=>(await httpsCallable(functions,name)(data)).data};
}
const code=(err)=>err?.code?.replace('functions/','');
async function rejectsWith(promise,expected){await assert.rejects(promise,e=>{assert.equal(code(e),expected,e.message);return true;});}

test('admin provisions roster entry + passcode; student joins with the official name', {timeout:240000}, async()=>{
 const owner=await client('admin'),teacher=await client('teacher'),otherTeacher=await client('teacher');
 const selfRegistered=await client('selfRegistered');
 const classId=`adminflow_${randomUUID()}`,otherClassId=`adminflow_${randomUUID()}`;
 await db.doc(`classes/${classId}`).set({teacherId:teacher.uid,gradeLevel:5,section:'Mabini',status:'active',subject:'Araling Panlipunan'});
 await db.doc(`classes/${otherClassId}`).set({teacherId:otherTeacher.uid,gradeLevel:5,section:'Bonifacio',status:'active',subject:'Araling Panlipunan'});
 const suffix=randomUUID().slice(0,8).toUpperCase(),number=`T-${suffix}`;

 // Unapproved self-registered teachers stay denied everywhere.
 await rejectsWith(selfRegistered.call('createClass',{teacherId:selfRegistered.uid,gradeLevel:5,section:'Self approved',subject:'Araling Panlipunan'}),'permission-denied');
 await rejectsWith(selfRegistered.call('issueStudentCode',{classId,studentNumber:'X-1'}),'permission-denied');
 await rejectsWith(selfRegistered.call('provisionStudentAccount',{classId,studentNumber:'X-1',name:'Nobody'}),'permission-denied');
 // Provisioning is admin-only, even for the class's own teacher.
 await rejectsWith(teacher.call('provisionStudentAccount',{classId,studentNumber:'X-2',name:'Nobody'}),'permission-denied');
 // A stale teacherId from the admin UI is refused.
 await rejectsWith(owner.call('provisionStudentAccount',{classId,teacherId:otherTeacher.uid,studentNumber:'X-3',name:'Nobody'}),'failed-precondition');
 await rejectsWith(owner.call('provisionStudentAccount',{classId,studentNumber:'BAD NUMBER',name:'Nobody'}),'invalid-argument');

 const issued=await owner.call('provisionStudentAccount',{classId,teacherId:teacher.uid,studentNumber:` ${number.toLowerCase()} `,name:'Synthetic Student One'});
 assert.match(issued.code,/^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$/);
 assert.equal((await db.doc(`studentPasscodeReservations/${require('node:crypto').createHash('sha256').update(issued.code).digest('hex')}`).get()).exists,true);
 assert.equal(issued.studentNumber,number);assert.equal(issued.teacherId,teacher.uid);
 const roster=(await db.doc(`students/${classId}_${issued.studentId}`).get()).data();
 assert.equal(roster.name,'Synthetic Student One');assert.equal(roster.teacherId,teacher.uid);assert.equal(roster.classId,classId);
 // Normalised duplicates are rejected, in this class and in any other class.
 await rejectsWith(owner.call('provisionStudentAccount',{classId,studentNumber:number,name:'Duplicate'}),'already-exists');
 await rejectsWith(owner.call('provisionStudentAccount',{classId:otherClassId,studentNumber:number.toLowerCase(),name:'Duplicate'}),'already-exists');
 // Concurrent provisioning of one new number yields exactly one roster entry.
 const racer=`R-${suffix}`;
 const raced=await Promise.allSettled([1,2].map(()=>owner.call('provisionStudentAccount',{classId,studentNumber:racer,name:'Synthetic Racer'})));
 assert.equal(raced.filter(r=>r.status==='fulfilled').length,1);
 assert.equal((await db.collection('students').where('studentNumber','==',racer).get()).size,1);
 // Per-number rate limit (3 per minute).
 await rejectsWith(owner.call('provisionStudentAccount',{classId,studentNumber:number,name:'Duplicate'}),'resource-exhausted');

 const student=await client('anonymous'),outsider=await client('anonymous');
 await rejectsWith(outsider.call('joinStudent',{studentNumber:racer,code:issued.code}),'permission-denied');
 // The typed name is ignored: the official roster name is used.
 const enrollment=await student.call('joinStudent',{name:'Synthetic Teacher',studentNumber:number.toLowerCase(),code:issued.code.toLowerCase()});
 assert.equal(enrollment.teacherId,teacher.uid);assert.equal(enrollment.className,'Grade 5 – Mabini');
 const path=`classes/${classId}/students/${enrollment.studentId}`;
 assert.equal((await db.doc(path).get()).data().displayName,'Synthetic Student One');
 assert.equal((await db.doc(`users/${student.uid}`).get()).data().displayName,'Synthetic Student One');
 assert.equal((await getDoc(doc(student.db,`${path}/progress/state`))).data().name,'Synthetic Student One');
 await rejectsWith(outsider.call('joinStudent',{studentNumber:number,code:issued.code}),'permission-denied');
 // The in-game nickname never reaches the teacher-visible roster record.
 await student.call('studentAction',{actionId:randomUUID(),action:'setName',payload:{name:'Synthetic Teacher'}});
 const overview=await teacher.call('teacherStudentOverview',{classId});
 assert.equal(overview.students.find(s=>s.studentId===enrollment.studentId).displayName,'Synthetic Student One');
 assert.equal(overview.students.some(s=>'inviteHash' in s),false);

 // 24-character codes still work, whether issued by the teacher or by an admin for that teacher.
 const legacy=await teacher.call('issueStudentCode',{classId,studentNumber:`L-${suffix}`,name:'Synthetic Legacy'});
 assert.equal(legacy.code.length,24);
 const legacyStudent=await client('anonymous');
 assert.equal((await legacyStudent.call('joinStudent',{name:'Anything',studentNumber:`L-${suffix}`,code:legacy.code})).teacherId,teacher.uid);
 const byAdmin=await owner.call('issueStudentCode',{classId,teacherId:teacher.uid,studentNumber:`A-${suffix}`,name:'Synthetic Admin Issued'});
 assert.equal(byAdmin.code.length,24);
 const adminIssued=await client('anonymous');
 const adminJoin=await adminIssued.call('joinStudent',{studentNumber:`A-${suffix}`,code:byAdmin.code});
 assert.equal(adminJoin.teacherId,teacher.uid);
 // Admin-issued records are stamped with the class teacher, never the admin.
 assert.equal((await db.doc(`students/${classId}_${adminJoin.studentId}`).get()).data().teacherId,teacher.uid);
 assert.equal((await db.doc(`classes/${classId}/students/${adminJoin.studentId}`).get()).data().displayName,'Synthetic Admin Issued');
 // Other teachers still cannot act on the class.
 await rejectsWith(otherTeacher.call('issueStudentCode',{classId,studentNumber:'Z-1'}),'permission-denied');
 await rejectsWith(otherTeacher.call('importClassRoster',{classId}),'permission-denied');

 // Admin roster import for the class teacher; ownership checks still apply.
 await db.doc(`students/import_${suffix}`).set({name:'Synthetic Imported',studentNumber:`I-${suffix}`,classId,teacherId:teacher.uid,gradeLevel:5});
 assert.ok((await owner.call('importClassRoster',{classId})).imported>=3);
 assert.ok((await teacher.call('importClassRoster',{classId})).imported>=3);
 await db.doc(`students/foreign_${suffix}`).set({name:'Synthetic Foreign',studentNumber:`F-${suffix}`,classId,teacherId:otherTeacher.uid,gradeLevel:5});
 await rejectsWith(owner.call('importClassRoster',{classId}),'permission-denied');
 await db.doc(`students/foreign_${suffix}`).delete();

 // Admin access ends with users/{uid}.active; an inactive class teacher blocks admin actions.
 await db.doc(`users/${teacher.uid}`).update({active:false});
 await rejectsWith(owner.call('issueStudentCode',{classId,studentNumber:'Z-2'}),'failed-precondition');
 await db.doc(`users/${teacher.uid}`).update({active:true});
 await db.doc(`users/${owner.uid}`).update({active:false});
 await rejectsWith(owner.call('provisionStudentAccount',{classId,studentNumber:`Z-${suffix}`,name:'Nobody'}),'permission-denied');
 await rejectsWith(owner.call('issueStudentCode',{classId,studentNumber:'Z-3'}),'permission-denied');
});
