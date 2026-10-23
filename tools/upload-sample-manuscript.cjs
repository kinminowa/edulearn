// Publishes only to the isolated local demo project through teacher callables.
process.env.GCLOUD_PROJECT = 'demo-edulearn';
process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';
const fs = require('node:fs'), path = require('node:path');
const req = require('node:module').createRequire(path.resolve(__dirname, '../apps/student_app/firebase/functions/package.json'));
const {initializeApp: adminApp, deleteApp: deleteAdmin} = req('firebase-admin/app');
const {getFirestore: adminDb} = req('firebase-admin/firestore');
const {getAuth: adminAuth} = req('firebase-admin/auth');
const {initializeApp, deleteApp} = req('firebase/app');
const {getAuth, connectAuthEmulator, signInWithEmailAndPassword, signInWithCustomToken} = req('firebase/auth');
const {getFunctions, connectFunctionsEmulator, httpsCallable} = req('firebase/functions');
const {getFirestore, connectFirestoreEmulator, doc, getDoc} = req('firebase/firestore');
const credentials = JSON.parse(fs.readFileSync(path.resolve(__dirname, '../work/tester-credentials.json')));
const title = 'Sample Manuscript - Ang Pilipinas';
const body = `${title}\n\nAraling Panlipunan - Sample para sa connection test\n\nAng Pilipinas ay isang kapuluan sa Timog-Silangang Asya. Ang tatlong pangunahing pangkat ng mga pulo nito ay Luzon, Visayas, at Mindanao. Mayaman ang ating bansa sa kultura, wika, at tradisyon.\n\nLayunin: Matukoy ang tatlong pangunahing pangkat ng mga pulo sa Pilipinas.\n\nTanong: Ano ang tatlong pangunahing pangkat ng mga pulo sa Pilipinas?\n\nKung nababasa mo ito sa iyong Android phone, matagumpay na na-upload ng guro at nabuksan ng mag-aaral ang sample manuscript.\n\nSample lamang ito para sa pagsubok; hindi pa ito opisyal na materyal ng paaralan.\n`;
const admin = adminApp({projectId:'demo-edulearn'}), apps=[];
function client(name) {
  const app = initializeApp({projectId:'demo-edulearn', apiKey:'demo-key', appId:'1:123:web:manuscript-test'}, name); apps.push(app);
  const auth = getAuth(app); connectAuthEmulator(auth,'http://127.0.0.1:9099',{disableWarnings:true});
  const db = getFirestore(app); connectFirestoreEmulator(db,'127.0.0.1',8080);
  const functions = getFunctions(app,'asia-southeast1'); connectFunctionsEmulator(functions,'127.0.0.1',5001);
  return {auth, db, call:async(name,data)=>(await httpsCallable(functions,name)(data)).data};
}
async function main() {
  const teacher = client('sample-teacher');
  await signInWithEmailAndPassword(teacher.auth,credentials.teacherEmail,credentials.password);
  const classId = credentials.classId;
  const draft = await teacher.call('beginLessonUpload',{classId,title,contentType:'text/plain'});
  await teacher.call('uploadLessonFile',{classId,lessonId:draft.lessonId,base64:Buffer.from(body).toString('base64')});
  await teacher.call('publishLesson',{classId,lessonId:draft.lessonId});
  const result = {projectId:'demo-edulearn',classId,lessonId:draft.lessonId,title,published:true};
  const enrollments = await adminDb(admin).collection('enrollments').where('studentNumber','==',credentials.studentNumber).get();
  const active = enrollments.docs.find(d=>d.data().active && d.data().classId === classId);
  if (active) {
    const student = client('sample-student-access-check');
    await signInWithCustomToken(student.auth,await adminAuth(admin).createCustomToken(active.id));
    const lesson = await getDoc(doc(student.db,`classes/${classId}/lessons/${draft.lessonId}`));
    if (!lesson.exists() || lesson.data().status !== 'published') throw Error('Student cannot see published manuscript');
    const file = await student.call('getLessonFile',{lessonId:draft.lessonId});
    if (Buffer.from(file.base64,'base64').toString() !== body) throw Error('Student download differs');
    result.studentReadVerified = true;
  } else result.studentReadVerified = false;
  fs.writeFileSync(path.resolve(__dirname,'../work/sample-manuscript-result.json'),JSON.stringify(result,null,2));
  console.log(JSON.stringify(result,null,2));
}
main().catch(e=>{console.error(e);process.exitCode=1;}).finally(async()=>{await Promise.all(apps.map(deleteApp));await deleteAdmin(admin);});
