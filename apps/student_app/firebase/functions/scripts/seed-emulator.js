// Synthetic local fixtures only. Refuses all real Firebase project IDs.
process.env.GCLOUD_PROJECT='demo-edulearn';
process.env.FIRESTORE_EMULATOR_HOST='127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST='127.0.0.1:9099';
const {initializeApp:adminApp}=require('firebase-admin/app');
const {getAuth:adminAuth}=require('firebase-admin/auth');
const {getFirestore:adminDb}=require('firebase-admin/firestore');
const {initializeApp,deleteApp}=require('firebase/app');
const {getAuth,connectAuthEmulator,signInWithEmailAndPassword}=require('firebase/auth');
const {getFunctions,connectFunctionsEmulator,httpsCallable}=require('firebase/functions');
const fs=require('node:fs'),path=require('node:path');
async function main(){
 const admin=adminApp({projectId:'demo-edulearn'});
 const auth=adminAuth(admin),email='teacher-local@example.test',password='Local-emulator-only-4821';
 let user;try{user=await auth.getUserByEmail(email);}catch{user=await auth.createUser({email,password,emailVerified:true});}
 await adminDb(admin).doc(`users/${user.uid}`).set({role:'teacher',active:true});
 const app=initializeApp({projectId:'demo-edulearn',apiKey:'demo-key',appId:'1:123:web:seed'},'seed');
 const client=getAuth(app);connectAuthEmulator(client,'http://127.0.0.1:9099',{disableWarnings:true});
 await signInWithEmailAndPassword(client,email,password);
 const functions=getFunctions(app,'asia-southeast1');connectFunctionsEmulator(functions,'127.0.0.1',5001);
 const call=async(name,data)=>(await httpsCallable(functions,name)(data)).data;
 await adminDb(admin).doc(`teachers/${user.uid}`).set({displayName:'Preview Teacher',email,role:'teacher',status:'active'});
 const {classId}=await call('createLearningClass',{name:'Local verification class'});
 const join=await call('issueStudentCode',{classId,studentNumber:'QA-001'});
 await call('publishTextLesson',{classId,title:'Connection check',body:'This synthetic teacher lesson verifies that the student Manuscript section is connected to its class. This is local test data.'});
 const result={name:'Preview Learner',studentNumber:'QA-001',code:join.code,classId,projectId:'demo-edulearn',teacherEmail:email,teacherPassword:password};
 fs.writeFileSync(path.resolve(__dirname,'../../emulator-qa.json'),JSON.stringify(result,null,2));
 console.log(JSON.stringify(result));await deleteApp(app);
}
main().catch(e=>{console.error(e.message);process.exitCode=1;});
