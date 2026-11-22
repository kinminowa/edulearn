import {before,test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFile,readdir} from 'node:fs/promises';
import {PGlite} from '@electric-sql/pglite';
import {pgcrypto} from '@electric-sql/pglite/contrib/pgcrypto';
import {loadEdge,makeDocx,LESSON} from './helpers/edge.mjs';

const db=new PGlite({extensions:{pgcrypto}});
const ids=Object.fromEntries(['admin','teacher','otherTeacher','ana','ben','cara','dino'].map(n=>[n,randomUUID()]));
const roster={};let classA,classB;
const query=async(sql,values=[])=>(await db.query(sql,values)).rows;
const rpc=async(name,args)=>(await query(`select public.${name}(${args.map((_,i)=>`$${i+1}`).join(',')}) as value`,args))[0].value;
const staff=n=>n==='admin'?'admin':n.toLowerCase().includes('teacher')?'teacher':'student';
async function as(name,body,role='authenticated') {
  const claims=name?{sub:ids[name],session_id:ids[name],role,app_metadata:{role:staff(name)}}:{role};
  if(name)await query('insert into auth.sessions(id,user_id) values($1,$1) on conflict do nothing',[ids[name]]);
  await query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify(claims)]);
  await db.exec(`set role ${role}`);
  try{return await body();}finally{await db.exec('reset role');}
}
const server=body=>as(null,body,'service_role');
const rejects=(p,code)=>assert.rejects(p,e=>{assert.equal(e.code,code,e.message);return true;});

before(async()=>{
  await db.exec(`
    create role anon; create role authenticated; create role service_role bypassrls; create role authenticator;
    create schema auth;
    create table auth.users(id uuid primary key, raw_app_meta_data jsonb default '{}', email text, email_confirmed_at timestamptz);
    create table auth.sessions(id uuid primary key,user_id uuid references auth.users(id) on delete cascade,not_after timestamptz);
    create function auth.jwt() returns jsonb language sql stable as $$select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb$$;
    create function auth.uid() returns uuid language sql stable as $$select (auth.jwt()->>'sub')::uuid$$;
    create function auth.role() returns text language sql stable as $$select auth.jwt()->>'role'$$;
    grant usage on schema auth to anon, authenticated, service_role;
    grant execute on function auth.jwt(), auth.uid(), auth.role() to anon, authenticated, service_role;`);
  const dir=new URL('../migrations/',import.meta.url);
  for(const f of (await readdir(dir)).filter(f=>f.endsWith('.sql')).sort())await db.exec(await readFile(new URL(f,dir),'utf8'));
  for(const [name,id] of Object.entries(ids)) {
    await query('insert into auth.users(id,raw_app_meta_data) values ($1,$2)',[id,{role:staff(name)}]);
    if(staff(name)!=='student')await query('insert into public.profiles(user_id,role,active,display_name) values ($1,$2,true,$3)',[id,staff(name),`Synthetic ${name}`]);
  }
  classA=(await as('admin',()=>rpc('create_class',[ids.teacher,6,'Grade A','Araling Panlipunan']))).classId;
  classB=(await as('admin',()=>rpc('create_class',[ids.otherTeacher,6,'Grade B','Araling Panlipunan']))).classId;
  for(const [i,name] of ['ana','ben','cara','dino'].entries()){
    const cls=name==='dino'?classB:classA;
    const issued=await as('admin',()=>rpc('provision_student',[cls,`Synthetic ${name}`,`G-00${i}`]));
    roster[name]=issued.studentId;await as(name,()=>rpc('join_student',[`G-00${i}`,issued.code]));
  }
});

const QUIZ=[
  {id:'q1',text:'Who is the national hero?',type:'shortAnswer',answer:'José Rizal',acceptable:['Rizal','Dr. Jose Rizal'],points:3,explanation:'José Rizal is the national hero.'},
  {id:'q2',text:'Capital of the Philippines?',type:'multipleChoice',choices:['Cebu','Manila'],correctIndex:1,points:1,explanation:'Manila is the capital.'},
];
async function quiz(cls=classA,teacher='teacher',config={}) {
  return (await as(teacher,()=>rpc('save_classwork',[cls,`Quiz ${randomUUID().slice(0,4)}`,'quiz','published',config,JSON.stringify(QUIZ),null,null]))).workId;
}
async function take(student,work,shortAnswer,choice=1) {
  await as(student,()=>rpc('begin_student_activity',[work,false]));
  return as(student,()=>rpc('submit_student_activity',[work,JSON.stringify([shortAnswer,choice]),'']));
}
const reviews=work=>query('select * from public.answer_reviews where work_id=$1 order by created_at',[work]);
const score=async(student,work)=>(await query('select score,max_score from public.submissions where work_id=$1 and student_id=$2',[work,roster[student]]))[0];

test('lesson drafts publish as normal text lessons, only by their owner',async()=>{
  const lesson={title:'Mga Isla ng Pilipinas',summary:'The Philippines has three island groups.',objectives:['Name the three island groups'],
    keyTerms:[{term:'Archipelago',definition:'A group of islands'}],sections:[{heading:'Luzon',body:'Luzon is the largest island group.'},{heading:'Visayas',body:'Visayas is in the middle.'}]};
  const [{id}]=await query(`insert into public.ai_lesson_drafts(class_id,teacher_id,draft,source_text,provider) values($1,$2,$3,$4,'mock:mock-v1') returning id`,
    [classA,ids.teacher,lesson,LESSON]);
  assert.equal((await as('ana',()=>query('select id from public.ai_lesson_drafts'))).length,0,'students cannot read lesson drafts');
  await rejects(as('otherTeacher',()=>rpc('publish_ai_lesson',[id,lesson,'published'])),'42501');
  await rejects(as('teacher',()=>rpc('publish_ai_lesson',[id,{...lesson,title:''},'published'])),'22023');
  const published=await as('teacher',()=>rpc('publish_ai_lesson',[id,lesson,'published']));
  const [row]=await query('select title,body,status from public.lessons where id=$1',[published.lessonId]);
  assert.equal(row.title,'Mga Isla ng Pilipinas');assert.equal(row.status,'published');
  for(const part of ['three island groups','What you will learn:','• Name the three island groups','Archipelago — A group of islands','LUZON','Visayas is in the middle.'])
    assert.ok(row.body.includes(part),`lesson body has ${part}`);
  const classroom=await as('ana',()=>rpc('get_student_classroom',[]));
  assert.ok(classroom.materials.some(m=>m.id===published.lessonId),'student sees the published lesson');
  await rejects(as('teacher',()=>rpc('publish_ai_lesson',[id,lesson,'published'])),'22023');
});

test('accepted variants are credited instantly; other mismatches are queued; exact answers need nothing',async()=>{
  const work=await quiz();
  const exact=await take('ana',work,'josé rizal');assert.equal(exact.score,4);
  const variant=await take('ben',work,'Dr. Jose Rizal');
  assert.equal(variant.score,1,'the submit RPC returns the instant score');
  assert.equal((await score('ben',work)).score,4,'the accepted variant is credited right after');
  const close=await take('cara',work,'Jose Rizal');assert.equal(close.score,1);
  const rows=await reviews(work);
  assert.deepEqual(rows.map(r=>[r.response,r.status,r.credited]),[['Dr. Jose Rizal','auto_accepted',true],['Jose Rizal','queued',false]]);
  // Students can neither see nor resolve reviews.
  assert.equal((await as('cara',()=>query('select id from public.answer_reviews'))).length,0);
  await rejects(as('cara',()=>rpc('resolve_answer_review',[rows[1].id,true])),'42501');
});

test('worker claims carry no learner identity; verdicts apply by confidence; teacher overrides adjust once',async()=>{
  const work=await quiz();
  await take('ana',work,'Jose Rizal');await take('ben',work,'Rizal Jose');await take('cara',work,'Bonifacio');
  const other=await quiz(classB,'otherTeacher');await take('dino',other,'Jose Rizall');
  const onlyA=await server(()=>rpc('server_claim_answer_reviews',[20,classA]));
  assert.ok(onlyA.every(c=>!JSON.stringify(c).includes('Synthetic')&&!('student_id' in c)&&!('studentId' in c)),'no learner identity in claims');
  assert.ok(!onlyA.some(c=>c.response==='Jose Rizall'),'class filter respected');
  const byResponse=Object.fromEntries(onlyA.filter(c=>c.question==='Who is the national hero?').map(c=>[c.response,c]));
  assert.deepEqual(byResponse['Jose Rizal'].acceptable,['Rizal','Dr. Jose Rizal']);
  assert.equal(byResponse['Jose Rizal'].teacherId,ids.teacher);
  const finish=(c,ok,conf)=>server(()=>rpc('server_finish_answer_review',[c.id,ok,conf,'synthetic verdict',0.85]));
  assert.equal((await finish(byResponse['Jose Rizal'],true,0.95)).status,'auto_accepted');
  assert.equal((await finish(byResponse['Rizal Jose'],true,0.6)).status,'needs_review');
  assert.equal((await finish(byResponse['Bonifacio'],false,0.97)).status,'auto_rejected');
  assert.equal((await score('ana',work)).score,4);assert.equal((await score('ben',work)).score,1);assert.equal((await score('cara',work)).score,1);
  // Teacher review queue: accept the unsure one, reverse an automatic acceptance.
  const queue=await as('teacher',()=>query("select id,response from public.answer_reviews where status='needs_review' and work_id=$1",[work]));
  assert.deepEqual(queue.map(r=>r.response),['Rizal Jose']);
  await as('teacher',()=>rpc('resolve_answer_review',[queue[0].id,true]));assert.equal((await score('ben',work)).score,4);
  await as('teacher',()=>rpc('resolve_answer_review',[queue[0].id,true]));assert.equal((await score('ben',work)).score,4,'accepting twice credits once');
  await as('teacher',()=>rpc('resolve_answer_review',[byResponse['Jose Rizal'].id,false]));assert.equal((await score('ana',work)).score,1);
  await rejects(as('otherTeacher',()=>rpc('resolve_answer_review',[queue[0].id,false])),'42501');
});

test('provider failures retry, then hand the answer to the teacher after three tries',async()=>{
  const work=await quiz();await take('ana',work,'Rizzal');
  for(let i=0;i<3;i++){
    await query("update public.answer_reviews set claimed_at=now()-interval '6 minutes' where work_id=$1",[work]);
    const claimed=await server(()=>rpc('server_claim_answer_reviews',[20,classA]));
    const mine=claimed.find(c=>c.response==='Rizzal');assert.ok(mine,`claim ${i+1}`);
    await server(()=>rpc('server_fail_answer_review',[mine.id]));
  }
  const [row]=await reviews(work);assert.equal(row.status,'needs_review');assert.match(row.rationale,/unavailable/);
});

test('students see explanations for missed items only when no retake remains',async()=>{
  const retakeable=await quiz(classA,'teacher',{attempts:2});await take('ana',retakeable,'Bonifacio',0);
  assert.deepEqual(await as('ana',()=>rpc('get_activity_feedback',[retakeable])),{available:false,reason:'retake_available'});
  const work=await quiz();await take('ben',work,'Bonifacio',1);
  const feedback=await as('ben',()=>rpc('get_activity_feedback',[work]));
  assert.equal(feedback.available,true);
  assert.deepEqual(feedback.missed,[{question:'Who is the national hero?',explanation:'José Rizal is the national hero.'}]);
  assert.ok(!JSON.stringify(feedback).includes('Manila is the capital'),'no explanation for items answered correctly');
  await rejects(as('dino',()=>rpc('get_activity_feedback',[work])),'42501');
  // PostgREST runs STABLE functions read-only; the student RPCs must work that way too.
  for(const [fn,args] of [['get_activity_feedback',[work]],['get_student_classroom',[]]]){
    const volatility=(await query(`select provolatile from pg_proc where proname=$1`,[fn]))[0].provolatile;
    if(volatility!=='v'){
      await db.exec('begin read only');
      try{await as('ben',()=>rpc(fn,args));}finally{await db.exec('rollback');}
    }
  }
  assert.equal((await query(`select provolatile from pg_proc where proname='get_activity_feedback'`))[0].provolatile,'v');
  const unanswered=await quiz();
  assert.equal((await as('cara',()=>rpc('get_activity_feedback',[unanswered]))).available,false);
});

test('a broken question set never blocks a student submission',async()=>{
  const work=await quiz();
  // Corrupt the stored questions after start so the queue trigger hits bad data.
  await as('cara',()=>rpc('begin_student_activity',[work,false]));
  await query(`update private.classwork_questions set questions=jsonb_set(questions,'{0,points}','"not a number"') where work_id=$1`,[work]);
  await query(`update private.student_attempts set revision=private.hash_text((select questions::text from private.classwork_questions where work_id=$1)) where work_id=$1`,[work]);
  await assert.rejects(as('cara',()=>rpc('submit_student_activity',[work,JSON.stringify(['Bonifacio',1]),''])),
    e=>!/answer review/.test(e.message),'any failure comes from grading itself, not the review queue');
});

// ---------------------------------------------------------------- Edge Functions
function stub({role='teacher'}={}) {
  const me='11111111-1111-4111-8111-111111111111',cls='33333333-3333-4333-8333-333333333333';
  const state={lessons:[],quizzes:[],finished:[],failed:[],used:0};
  const tables={classes:()=>[{id:cls,status:'active',teacher_id:me}],profiles:()=>[{user_id:me,active:true,role:'teacher'}],
    ai_lesson_drafts:()=>state.lessons,ai_quiz_drafts:()=>state.quizzes};
  const builder=table=>{const filters=[];let insert=null;const q={select:()=>q,eq:(k,v)=>{filters.push([k,v]);return q;},insert:row=>{insert=row;return q;},
    maybeSingle:async()=>({data:tables[table]().find(r=>filters.every(([k,v])=>r[k]===v))??null}),
    single:async()=>{const row={id:randomUUID(),status:'draft',...insert};tables[table]().push(row);return {data:row,error:null};}};return q;};
  const client={auth:{getUser:async()=>({data:{user:{id:me,app_metadata:{role}}},error:null})},from:builder,
    rpc:async(name,args)=>{
      if(name==='server_ai_reserve'){state.used++;return {data:{used:state.used,limit:10,remaining:10-state.used}};}
      if(name==='server_claim_answer_reviews')return {data:[
        {id:'r1',question:'Hero?',expected:'Bonifacio',response:'Bonifasio',acceptable:[],teacherId:me},
        {id:'r2',question:'Hero?',expected:'Bonifacio',response:'Magellan',acceptable:[],teacherId:me}]};
      if(name==='server_finish_answer_review'){state.finished.push(args);return {data:{status:args.confidence>=args.threshold?(args.ai_correct?'auto_accepted':'auto_rejected'):'needs_review'}};}
      if(name==='server_fail_answer_review'){state.failed.push(args);return {data:null};}
      return {data:null};}};
  return {state,client:()=>client,cls,me};
}

test('ai-api drafts a lesson from a DOCX, then drafts a quiz from that lesson without re-uploading',async()=>{
  const s=stub();const api=await loadEdge('ai-api',{client:s.client});
  const lesson=await api.call({action:'draftLesson',classId:s.cls,source:{kind:'file',fileName:'Mga Isla.docx',contentType:'',base64:makeDocx(LESSON.split('\n')).toString('base64')}});
  assert.equal(lesson.status,200,JSON.stringify(lesson.body));
  const d=lesson.body.draft.draft;
  assert.equal(d.title,'Mga Isla');assert.ok(d.summary.length>20&&d.sections.length>=1&&d.objectives.length>=1&&d.keyTerms.length>=1);
  assert.match(s.state.lessons[0].source_text,/Katipunan/,'extracted text kept for reuse');
  const quiz=await api.call({action:'generateQuiz',count:4,types:['identification'],difficulty:'easy',source:{kind:'lessonDraft',draftId:lesson.body.draft.id}});
  assert.equal(quiz.status,200,JSON.stringify(quiz.body));
  assert.equal(quiz.body.draft.source.kind,'lessonDraft');assert.equal(quiz.body.draft.class_id,s.cls);assert.equal(quiz.body.draft.items.length,4);
  assert.equal((await api.call({action:'draftLesson',classId:s.cls,source:{kind:'topic',topic:'Heroes'}})).status,400,'lessons need real material');
});

test('grading checks claimed answers by confidence; the worker requires the dispatch secret',async()=>{
  let s=stub();let api=await loadEdge('ai-api',{client:s.client});
  const r=await api.call({action:'gradePending',classId:s.cls});
  assert.equal(r.status,200,JSON.stringify(r.body));
  assert.deepEqual([r.body.claimed,r.body.checked,r.body.autoAccepted,r.body.autoRejected],[2,2,1,1]);
  assert.deepEqual(s.state.finished.map(f=>[f.review_id,f.ai_correct]),[['r1',true],['r2',false]]);
  assert.equal(s.state.used,1,'one grading reservation per teacher per batch');
  s=stub();const worker=await loadEdge('grading-worker',{client:s.client,env:{EDULEARN_AUTOMATION_SECRET:'s3cret-value'}});
  assert.equal((await worker.call({},{bearer:null})).status,401);
  const call=async secret=>{const {status,body}=await worker.call({},{bearer:null,headers:{'x-edulearn-dispatch':secret}});return {status,body};};
  assert.equal((await call('wrong-value!')).status,401);
  const ok=await call('s3cret-value');assert.equal(ok.status,200);assert.equal(ok.body.checked,2);
});
