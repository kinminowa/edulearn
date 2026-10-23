const {test,after}=require('node:test');
const assert=require('node:assert/strict');
const {randomUUID}=require('node:crypto');
const {initializeApp:adminApp}=require('firebase-admin/app');
const {getAuth:adminAuth}=require('firebase-admin/auth');
const {getFirestore:adminDb}=require('firebase-admin/firestore');
const {initializeApp,deleteApp}=require('firebase/app');
const {getAuth,connectAuthEmulator,signInAnonymously,signInWithEmailAndPassword}=require('firebase/auth');
const {getFunctions,connectFunctionsEmulator,httpsCallable}=require('firebase/functions');
const {getFirestore,connectFirestoreEmulator,doc,getDoc,setDoc,updateDoc,collection,getDocs,query,where,onSnapshot,Timestamp}=require('firebase/firestore');
const {getStorage,connectStorageEmulator,ref,uploadBytes,getBytes}=require('firebase/storage');
const {days}=require('../src/progress');
process.env.GCLOUD_PROJECT='demo-edulearn';
process.env.FIRESTORE_EMULATOR_HOST='127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST='127.0.0.1:9099';
const admin=adminApp({projectId:'demo-edulearn'}), db=adminDb(admin), apps=[];
after(async()=>{await Promise.all(apps.map(deleteApp));});
async function client(teacher=false){
 const app=initializeApp({projectId:'demo-edulearn',apiKey:'demo-key',appId:'1:123:web:bridge',storageBucket:'demo-edulearn.appspot.com'},randomUUID());apps.push(app);
 const auth=getAuth(app);connectAuthEmulator(auth,'http://127.0.0.1:9099',{disableWarnings:true});
 const firestore=getFirestore(app);connectFirestoreEmulator(firestore,'127.0.0.1',8080);
 const functions=getFunctions(app,'asia-southeast1');connectFunctionsEmulator(functions,'127.0.0.1',5001);
 const storage=getStorage(app);connectStorageEmulator(storage,'127.0.0.1',9199);
 if(teacher){
   const email=`bridge-${randomUUID()}@example.test`,password='Synthetic-test-only-4821';
   const user=await adminAuth(admin).createUser({email,password,emailVerified:true});
   await db.doc(`users/${user.uid}`).set({role:'teacher',active:true});
   await db.doc(`teachers/${user.uid}`).set({role:'teacher',displayName:'Bridge Teacher',email,status:'active'});
   await signInWithEmailAndPassword(auth,email,password);
 } else await signInAnonymously(auth);
 return {auth,db:firestore,storage,call:async(name,data)=>(await httpsCallable(functions,name)(data)).data};
}
function pdf(){
 const objects=['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Kids [3 0 R] /Count 1 >>','<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 300] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>','<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>'];
 const stream='BT /F1 16 Tf 30 200 Td (Araling Panlipunan test lesson) Tj ET';objects.push(`<< /Length ${stream.length} >>\nstream\n${stream}\nendstream`);
 let data='%PDF-1.4\n',offsets=[0];for(let i=0;i<objects.length;i++){offsets.push(Buffer.byteLength(data));data+=`${i+1} 0 obj\n${objects[i]}\nendobj\n`;}
 const xref=Buffer.byteLength(data);data+=`xref\n0 ${objects.length+1}\n0000000000 65535 f \n`+offsets.slice(1).map(n=>`${String(n).padStart(10,'0')} 00000 n \n`).join('')+`trailer\n<< /Size ${objects.length+1} /Root 1 0 R >>\nstartxref\n${xref}\n%%EOF\n`;return Buffer.from(data);
}

test('teacher portal roster, manuscript PDF, student level transition and live monitoring', {timeout:300000},async()=>{
 const teacher=await client(true),otherTeacher=await client(true),student=await client(),unapproved=await client();
 const uid=teacher.auth.currentUser.uid,classId=`portal_${randomUUID()}`,rootId=`roster_${randomUUID()}`;
 // Existing teacher repository schema (status rather than active, shared IDs).
 await db.doc(`classes/${classId}`).set({teacherId:uid,gradeLevel:4,section:'Rizal',status:'active',subject:'Araling Panlipunan'});
 await db.doc(`students/${rootId}`).set({name:'Ana',studentNumber:'S-001',teacherId:uid,classId,gradeLevel:4,averageScore:.9,questProgress:.25});
 assert.equal((await teacher.call('importClassRoster',{classId})).imported,1);
 await assert.rejects(otherTeacher.call('importClassRoster',{classId}));
 await assert.rejects(unapproved.call('issueStudentCode',{classId,studentNumber:'S-999'}));
 const classes=await getDocs(query(collection(teacher.db,'classes'),where('teacherId','==',uid)));assert.ok(classes.docs.some(d=>d.id===classId));
 const join=await teacher.call('issueStudentCode',{classId,studentNumber:'s-001'});
 const enrollment=await student.call('joinStudent',{name:'Ana',studentNumber:'S-001',code:join.code});
 assert.equal(enrollment.className,'Grade 4 – Rizal');
 const path=`classes/${classId}/students/${enrollment.studentId}`;
 assert.equal((await getDoc(doc(teacher.db,path))).data().legacyStudentId,rootId);
 await assert.rejects(getDoc(doc(otherTeacher.db,path)));
 await assert.rejects(setDoc(doc(student.db,path),{summary:{xp:999999}}));

 const bytes=pdf(),storagePath=`stream/${uid}/${randomUUID()}.pdf`,sourceId=randomUUID();
 await uploadBytes(ref(teacher.storage,storagePath),bytes,{contentType:'application/pdf'});
 await assert.rejects(getBytes(ref(student.storage,storagePath)));
 const source={classId,teacherId:uid,type:'lesson',status:'published',title:'Teritoryo ng Pilipinas',description:'',content:'Ang Pilipinas ay isang kapuluan.',objectives:'Kilalanin ang ating teritoryo.',assignedStudentIds:[],dueDate:Timestamp.now(),points:0,attachments:[{kind:'file',name:'lesson.pdf',storagePath}]};
 await setDoc(doc(teacher.db,`classwork/${sourceId}`),source);
 assert.equal((await teacher.call('syncTeacherLesson',{classId,classworkId:sourceId})).published,2);
 // Idempotent sync creates no duplicate lesson entries or public file tokens.
 await teacher.call('syncTeacherLesson',{classId,classworkId:sourceId});
 const lessons=await getDocs(query(collection(student.db,`classes/${classId}/lessons`),where('status','==','published')));
 assert.equal(lessons.size,2);
 const pdfLesson=lessons.docs.find(d=>d.data().contentType==='application/pdf');assert.ok(pdfLesson);
 const received=await student.call('getLessonFile',{lessonId:pdfLesson.id});assert.deepEqual(Buffer.from(received.base64,'base64'),bytes);
 await student.call('recordLessonRead',{lessonId:pdfLesson.id});
 assert.ok((await getDoc(doc(teacher.db,`${path}/lessonReads/${pdfLesson.id}`))).exists());
 await assert.rejects(otherTeacher.call('syncTeacherLesson',{classId,classworkId:sourceId}));
 await assert.rejects(getDoc(doc(otherTeacher.db,`classes/${classId}/lessons/${pdfLesson.id}`)));

 let unsubscribe;
 const changed=new Promise((resolve,reject)=>{const timer=setTimeout(()=>reject(Error('Live progress update timed out')),30000);unsubscribe=onSnapshot(doc(teacher.db,path),snap=>{if(snap.data()?.summary?.completedDays===1){clearTimeout(timer);resolve(snap.data());}},e=>{clearTimeout(timer);reject(e);});});
 try {
   for(const interaction of days[0].interactions) await student.call('studentAction',{actionId:randomUUID(),action:'answerLearning',payload:{id:interaction.id,choice:interaction.question.correctIndex}});
   await student.call('studentAction',{actionId:randomUUID(),action:'completeDay',payload:{}});
   const live=await changed;assert.equal(live.summary.completedDays,1);assert.ok(live.summary.xp>0);
 } finally {unsubscribe?.();}
 const next=await student.call('studentAction',{actionId:randomUUID(),action:'arriveDay',payload:{id:days[1].id}});
 assert.equal(next.state.journey.currentDayId,days[1].id);
 const mirrored=(await getDoc(doc(teacher.db,`students/${rootId}`))).data();
 assert.equal(mirrored.gameSummary.currentDayId,days[1].id);assert.equal(mirrored.averageScore,.9);assert.equal(mirrored.questProgress,.25);
 assert.equal((await teacher.call('importClassRoster',{classId})).imported,1);
 assert.equal((await getDoc(doc(teacher.db,path))).data().summary.completedDays,1);

 // Removing publication takes effect at read time, before the metadata sync.
 await updateDoc(doc(teacher.db,`classwork/${sourceId}`),{status:'draft'});
 await assert.rejects(student.call('getLessonFile',{lessonId:pdfLesson.id}));
 await teacher.call('syncTeacherLesson',{classId,classworkId:sourceId});
 assert.equal((await getDocs(query(collection(student.db,`classes/${classId}/lessons`),where('status','==','published')))).size,0);
 await updateDoc(doc(teacher.db,`classwork/${sourceId}`),{status:'published',assignedStudentIds:[rootId]});
 assert.equal((await teacher.call('syncTeacherLesson',{classId,classworkId:sourceId})).published,0);
 const movedClass=`moved_${randomUUID()}`;
 await db.doc(`classes/${movedClass}`).set({teacherId:uid,status:'active',gradeLevel:4,section:'Moved'});
 await db.doc(`students/${rootId}`).update({classId:movedClass});
 await assert.rejects(getDoc(doc(student.db,path)));
 await assert.rejects(student.call('studentAction',{actionId:randomUUID(),action:'selectDay',payload:{id:days[1].id}}));
 await db.doc(`students/${rootId}`).update({classId});
 await db.doc(`classes/${classId}`).update({status:'archived'});
 await assert.rejects(student.call('studentAction',{actionId:randomUUID(),action:'selectDay',payload:{id:days[1].id}}));
});
