// Synthetic local accounts only. No production project IDs or credentials accepted.
process.env.GCLOUD_PROJECT='demo-edulearn';
process.env.FIRESTORE_EMULATOR_HOST='127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST='127.0.0.1:9099';
const {createRequire}=require('node:module'),path=require('node:path'),fs=require('node:fs');
const req=createRequire(path.resolve(__dirname,'../apps/student_app/firebase/functions/package.json'));
const {initializeApp:adminApp,deleteApp:deleteAdminApp}=req('firebase-admin/app');
const {getAuth:adminAuth}=req('firebase-admin/auth');
const {getFirestore:adminDb}=req('firebase-admin/firestore');
const {initializeApp,deleteApp}=req('firebase/app');
const {getAuth,connectAuthEmulator,signInWithEmailAndPassword}=req('firebase/auth');
const {getFunctions,connectFunctionsEmulator,httpsCallable}=req('firebase/functions');
const admin=adminApp({projectId:'demo-edulearn'});
async function main(){
 const auth=adminAuth(admin),db=adminDb(admin),password='EduLearn-demo-4821!';
 const adminEmail='admin@edulearn.test',teacherEmail='teacher@edulearn.test';
 let owner;try{owner=await auth.getUserByEmail(adminEmail);}catch{owner=await auth.createUser({email:adminEmail,password,emailVerified:true,displayName:'Demo Administrator'});}
 await auth.setCustomUserClaims(owner.uid,{role:'admin'});
 await db.doc(`users/${owner.uid}`).set({role:'admin',active:true});
 await db.doc(`admins/${owner.uid}`).set({displayName:'Demo Administrator',email:adminEmail});
 const app=initializeApp({projectId:'demo-edulearn',apiKey:'demo-key',appId:'1:123:web:demo'});
 const client=getAuth(app);connectAuthEmulator(client,'http://127.0.0.1:9099',{disableWarnings:true});
 await signInWithEmailAndPassword(client,adminEmail,password);
 const f=getFunctions(app,'asia-southeast1');connectFunctionsEmulator(f,'127.0.0.1',5001);
 const call=async(name,data)=>(await httpsCallable(f,name)(data)).data;
 let teacher;
 try{teacher=await auth.getUserByEmail(teacherEmail);}catch{const created=await call('createTeacherAccount',{displayName:'Demo Teacher',email:teacherEmail});teacher=await auth.getUser(created.uid);await auth.updateUser(teacher.uid,{password,emailVerified:true});}
 let cls=(await db.collection('classes').where('teacherId','==',teacher.uid).limit(1).get()).docs[0];
 let classId=cls?.id;
 if(!classId)classId=(await call('createClass',{teacherId:teacher.uid,gradeLevel:4,section:'Demo Rizal',subject:'Araling Panlipunan'})).classId;
 const number=process.argv.includes('--web-student')?'DEMO-WEB-2':'DEMO-001';
 const roster=await db.collection('students').where('studentNumber','==',number).limit(1).get();
 const issued=roster.empty?await call('provisionStudentAccount',{classId,teacherId:teacher.uid,name:'Demo Learner',studentNumber:number}):await call('issueStudentCode',{classId,studentNumber:number});
 await db.doc('settings/school').set({schoolName:'EduLearn · Local Test School',schoolYear:'2026–2027'},{merge:true});
 const result={localOnly:true,projectId:'demo-edulearn',adminEmail,teacherEmail,password,classId,studentName:'Demo Learner',studentNumber:number,studentPasscode:issued.code};
 fs.mkdirSync(path.resolve(__dirname,'../work'),{recursive:true});
 fs.writeFileSync(path.resolve(__dirname,'../work/tester-credentials.json'),JSON.stringify(result,null,2));
 console.log(JSON.stringify(result,null,2));
 await deleteApp(app);await deleteAdminApp(admin);
}
main().catch(async e=>{console.error(e.message);try{await deleteAdminApp(admin);}catch{}process.exitCode=1;});

