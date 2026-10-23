const {test}=require('node:test'),assert=require('node:assert/strict'),{randomUUID}=require('node:crypto');
process.env.GCLOUD_PROJECT='demo-edulearn';process.env.FIRESTORE_EMULATOR_HOST='127.0.0.1:8080';process.env.FIREBASE_AUTH_EMULATOR_HOST='127.0.0.1:9099';
const {initializeApp:adminApp,deleteApp:deleteAdmin}=require('firebase-admin/app');
const {getAuth:adminAuth}=require('firebase-admin/auth');
const {getFirestore:adminDb}=require('firebase-admin/firestore');
const {initializeApp,deleteApp}=require('firebase/app');
const {getAuth,connectAuthEmulator,signInWithEmailAndPassword}=require('firebase/auth');
const {getFunctions,connectFunctionsEmulator,httpsCallable}=require('firebase/functions');
const {getFirestore,connectFirestoreEmulator,getDocs,collection}=require('firebase/firestore');
test('revoked admin is denied despite a still-valid admin token',{timeout:90000},async()=>{
 const server=adminApp({projectId:'demo-edulearn'},randomUUID()),db=adminDb(server),password='Synthetic-only-4821!';
 let app;
 try {
  const user=await adminAuth(server).createUser({email:`revoked-${randomUUID()}@example.test`,password});
  await adminAuth(server).setCustomUserClaims(user.uid,{role:'admin'});
  await db.doc(`users/${user.uid}`).set({role:'teacher',admin:false,active:true});
  app=initializeApp({projectId:'demo-edulearn',apiKey:'demo-key',appId:'1:123:web:revocation'},randomUUID());
  const auth=getAuth(app);connectAuthEmulator(auth,'http://127.0.0.1:9099',{disableWarnings:true});await signInWithEmailAndPassword(auth,user.email,password);
  const functions=getFunctions(app,'asia-southeast1');connectFunctionsEmulator(functions,'127.0.0.1',5001);
  const firestore=getFirestore(app);connectFirestoreEmulator(firestore,'127.0.0.1',8080);
  await assert.rejects(httpsCallable(functions,'createClass')({}),e=>e.code==='functions/permission-denied');
  await assert.rejects(getDocs(collection(firestore,'classes')),e=>e.code==='permission-denied');
  const classId=`revoked-${randomUUID()}`;
  await db.doc(`classes/${classId}`).set({teacherId:'another-teacher',gradeLevel:4,section:'Revocation',classCode:'',status:'active',seed:true});
  try {
   await assert.rejects(httpsCallable(functions,'regenerateClassCode')({classId}),e=>e.code==='functions/permission-denied');
  } finally {await db.doc(`classes/${classId}`).delete();}
 } finally {if(app)await deleteApp(app);await deleteAdmin(server);}
});
