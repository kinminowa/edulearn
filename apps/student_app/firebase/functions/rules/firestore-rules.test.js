// Cross-role checks for the deployed policy (firebase/firestore.rules at the workspace root).
// Run with: npm run test:rules (starts a Firestore emulator just for these tests).
const {test,before,after}=require('node:test'),fs=require('node:fs'),path=require('node:path');
const {initializeTestEnvironment,assertFails,assertSucceeds}=require('@firebase/rules-unit-testing');
const {doc,getDoc,getDocs,setDoc,collection}=require('firebase/firestore');
const rulesPath=path.resolve(__dirname,'../../../../../firebase/firestore.rules');
let env;
const as=(uid,claims)=>env.authenticatedContext(uid,claims).firestore();
const teacherA=()=>as('tA',{role:'teacher'}), teacherB=()=>as('tB',{role:'teacher'});
const studentA=()=>as('s1'), studentB=()=>as('s2');

before(async()=>{
 const [host,port]=(process.env.FIRESTORE_EMULATOR_HOST||'127.0.0.1:8080').split(':');
 env=await initializeTestEnvironment({projectId:'demo-edulearn-rules',firestore:{rules:fs.readFileSync(rulesPath,'utf8'),host,port:Number(port)}});
 // Reusing the emulator must not turn the previous run's create-only request
 // into a denied update. This clears only our dedicated synthetic project.
 await env.clearFirestore();
 await env.withSecurityRulesDisabled(async c=>{
  const db=c.firestore(),put=(p,d)=>setDoc(doc(db,p),d);
  await put('users/tA',{role:'teacher',active:true});
  await put('users/tB',{role:'teacher',active:true});
  await put('users/tOff',{role:'teacher',active:false});
  await put('users/admin',{role:'admin',active:true});
  await put('users/exAdmin',{role:'teacher',admin:false,active:true});
  await put('users/s1',{role:'student',active:true});
  await put('users/s2',{role:'student',active:true});
  await put('classes/cA',{teacherId:'tA',status:'active',gradeLevel:4,section:'A'});
  await put('classes/cB',{teacherId:'tB',status:'active',gradeLevel:5,section:'B'});
  await put('classes/cOff',{teacherId:'tOff',status:'active',gradeLevel:6,section:'C'});
  await put('enrollments/s1',{active:true,classId:'cA',studentId:'stuA',teacherId:'tA'});
  await put('enrollments/s2',{active:true,classId:'cB',studentId:'stuB',teacherId:'tB'});
  await put('classes/cA/students/stuA',{uid:'s1',active:true,teacherId:'tA'});
  await put('classes/cB/students/stuB',{uid:'s2',active:true,teacherId:'tB'});
  await put('classes/cA/students/stuA/progress/state',{coins:1});
  await put('classes/cB/students/stuB/progress/state',{coins:2});
  await put('classes/cA/lessons/published',{status:'published',teacherId:'tA'});
  await put('classes/cA/lessons/draft',{status:'draft',teacherId:'tA'});
  await put('classes/cB/lessons/published',{status:'published',teacherId:'tB'});
  await put('classwork/cw1',{teacherId:'tA',classId:'cA',type:'quiz',status:'published'});
  await put('classwork/cw1/private/key',{questions:[{answer:2}]});
 });
});
after(async()=>{if(env){try{await env.clearFirestore();}finally{await env.cleanup();}}});

test('an approved teacher reads only their own classes',async()=>{
 await assertSucceeds(getDoc(doc(teacherA(),'classes/cA')));
 await assertFails(getDoc(doc(teacherA(),'classes/cB')));
 await assertFails(getDoc(doc(teacherB(),'classes/cA')));
});
test('a disabled teacher loses access to their own class',async()=>{
 await assertFails(getDoc(doc(as('tOff',{role:'teacher'}),'classes/cOff')));
});
test('admin access needs the token claim and an active users record',async()=>{
 await assertSucceeds(getDoc(doc(as('admin',{role:'admin'}),'classes/cB')));
 await assertFails(getDoc(doc(as('exAdmin',{role:'admin'}),'classes/cB')));
 await assertFails(getDoc(doc(as('noRecord',{role:'admin'}),'classes/cB')));
});
test('answer keys are readable by the owning teacher only',async()=>{
 await assertSucceeds(getDoc(doc(teacherA(),'classwork/cw1/private/key')));
 await assertFails(getDoc(doc(teacherB(),'classwork/cw1/private/key')));
 await assertFails(getDoc(doc(studentA(),'classwork/cw1/private/key')));
 await assertFails(getDoc(doc(studentA(),'classwork/cw1')));
});
test('students read published lessons of their own class only',async()=>{
 await assertSucceeds(getDoc(doc(studentA(),'classes/cA/lessons/published')));
 await assertFails(getDoc(doc(studentA(),'classes/cA/lessons/draft')));
 await assertFails(getDoc(doc(studentA(),'classes/cB/lessons/published')));
});
test('students read their own progress, never a classmate roster or another class',async()=>{
 await assertSucceeds(getDoc(doc(studentA(),'classes/cA/students/stuA/progress/state')));
 await assertFails(getDoc(doc(studentA(),'classes/cB/students/stuB/progress/state')));
 await assertFails(getDocs(collection(studentA(),'classes/cA/students')));
 await assertSucceeds(getDoc(doc(teacherA(),'classes/cA/students/stuA/progress/state')));
 await assertFails(getDoc(doc(teacherA(),'classes/cB/students/stuB/progress/state')));
});
test('roles, enrollments, classes and teacher profiles cannot be written directly',async()=>{
 await assertFails(setDoc(doc(studentA(),'users/s1'),{role:'admin',active:true}));
 await assertFails(setDoc(doc(studentA(),'enrollments/s1'),{active:true,classId:'cB',studentId:'stuB',teacherId:'tB'}));
 await assertFails(setDoc(doc(as('admin',{role:'admin'}),'classes/cNew'),{teacherId:'tA',status:'active',gradeLevel:4,section:'D'}));
 await assertFails(setDoc(doc(as('newTeacher',{role:'teacher'}),'teachers/newTeacher'),{displayName:'X',role:'teacher'}));
 await assertFails(setDoc(doc(studentA(),'classes/cA/students/stuA/progress/state'),{coins:999}));
});
test('unknown collections are closed',async()=>{
 await assertFails(getDoc(doc(as('admin',{role:'admin'}),'anything/else')));
 await assertFails(setDoc(doc(teacherA(),'anything/else'),{x:1}));
});
test('only approved teachers can file class requests',async()=>{
 const request=teacherId=>({teacherId,status:'pending',gradeLevel:4,section:'Z'});
 await assertSucceeds(setDoc(doc(teacherA(),'classRequests/fromTeacher'),request('tA')));
 await assertFails(setDoc(doc(studentA(),'classRequests/fromStudent'),request('s1')));
 await assertFails(setDoc(doc(as('tOff',{role:'teacher'}),'classRequests/fromDisabled'),request('tOff')));
});
