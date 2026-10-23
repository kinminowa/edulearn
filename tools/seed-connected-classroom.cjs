// Optional synthetic classroom examples, published using the demo teacher's access.
const path=require('node:path'),fs=require('node:fs');
const req=require('node:module').createRequire(path.resolve(__dirname,'../apps/student_app/firebase/functions/package.json'));
const {initializeApp,deleteApp}=req('firebase/app');
const {getAuth,connectAuthEmulator,signInWithEmailAndPassword}=req('firebase/auth');
const {getFirestore,connectFirestoreEmulator,doc,setDoc,writeBatch,Timestamp}=req('firebase/firestore');
const c=JSON.parse(fs.readFileSync(path.resolve(__dirname,'../work/connected-phone-credentials.json')));
const app=initializeApp({projectId:'demo-edulearn',apiKey:'demo-key',appId:'1:123:web:classroom-preview'});
async function main(){
 const auth=getAuth(app);connectAuthEmulator(auth,'http://127.0.0.1:9099',{disableWarnings:true});
 await signInWithEmailAndPassword(auth,c.teacherEmail,c.password);
 const db=getFirestore(app);connectFirestoreEmulator(db,'127.0.0.1',8080);
 const teacherId=auth.currentUser.uid,classId=c.classId,createdAt=Timestamp.now();
 const topicId='ap6-connected-philippines';
 await setDoc(doc(db,`classes/${classId}/topics/${topicId}`),{name:'Ang Pilipinas',position:1});
 await setDoc(doc(db,'announcements/ap6-connected-android-welcome'),{teacherId,classId,title:'Welcome to your classroom',
   body:'Read “AP6 learning guide” in Classwork, then try the sample quiz and written activity. These are practice materials for testing EduLearn.',
   status:'published',pinned:true,createdAt,attachments:[]});
 const common={teacherId,classId,status:'published',dueDate:Timestamp.fromMillis(Date.now()+7*86400000),createdAt,
   assignedStudentIds:[],topicId,allowLate:true};
 const batch=writeBatch(db);
 batch.set(doc(db,'classwork/ap6-connected-islands-quiz'),{...common,title:'Practice quiz - Ang Pilipinas',description:'Check what you learned from the sample manuscript.',
   content:'Choose the best answer for each question. This is a practice quiz.',type:'quiz',points:10,autoGrade:true,showScoreImmediately:true,questionCount:2});
 batch.set(doc(db,'classwork/ap6-connected-islands-quiz/private/questions'),{questions:[
   {id:'q1',type:'multipleChoice',text:'Ano ang tatlong pangunahing pangkat ng mga pulo sa Pilipinas?',choices:['Luzon, Visayas, at Mindanao','Manila, Cebu, at Davao','Asya, Europa, at Aprika'],correctIndex:0,points:5},
   {id:'q2',type:'multipleChoice',text:'Saang rehiyon ng Asya matatagpuan ang Pilipinas?',choices:['Hilagang Asya','Timog-Silangang Asya','Gitnang Asya'],correctIndex:1,points:5},
 ]});
 batch.set(doc(db,'classwork/ap6-connected-islands-response'),{...common,title:'Practice activity - My Philippines',description:'Write a short response for your teacher.',
   content:'Sumulat ng dalawa o tatlong pangungusap tungkol sa kung bakit mahalaga ang pag-aaral ng ating bansa. Your teacher will review and return your response.',type:'activity',submissionType:'text',points:10,autoGrade:false,showScoreImmediately:false});
 await batch.commit();


 console.log(JSON.stringify({projectId:'demo-edulearn',classId,announcement:'ap6-connected-android-welcome',quiz:'ap6-connected-islands-quiz',activity:'ap6-connected-islands-response'}));
}
main().catch(e=>{console.error(e.message);process.exitCode=1;}).finally(()=>deleteApp(app));
