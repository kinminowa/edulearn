// QA-only live harness for a disposable Supabase test project.
// Never run against a project with real student data.
//
//   EDULEARN_QA_REF=<project ref> EDULEARN_QA_WORKDIR=<dir linked ONLY to that ref> \
//     node scripts/qa-live.mjs seed            create synthetic admin/teacher/class/3 learners
//     node scripts/qa-live.mjs play [n] [k]    learner n (1-3) earns XP k times, back to back
//     node scripts/qa-live.mjs status          print each learner's server summary (xp, coins…)
//     node scripts/qa-live.mjs cleanup         delete everything this harness created
//
// The client config is supabase/client.qa.local.json (ignored). Generated passwords and
// learner sessions go to ../work/edulearn-qa-accounts.json (ignored). Keys stay in memory.
import assert from 'node:assert/strict';
import {readFile,writeFile,mkdir,unlink} from 'node:fs/promises';
import {existsSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
import {randomBytes,randomUUID} from 'node:crypto';
import {catalogForGrade} from '../functions/_shared/engine.mjs';

const ref=process.env.EDULEARN_QA_REF,workdir=process.env.EDULEARN_QA_WORKDIR;
if(!ref||!workdir)throw Error('Set EDULEARN_QA_REF and EDULEARN_QA_WORKDIR (a folder linked only to the QA project).');
assert.match(ref,/^[a-z]{20}$/);
const linked=(await readFile(`${workdir}/supabase/.temp/project-ref`,'utf8')).trim();
if(linked!==ref)throw Error('EDULEARN_QA_WORKDIR is not linked to EDULEARN_QA_REF.');
const config=JSON.parse(await readFile(new URL('../client.qa.local.json',import.meta.url),'utf8'));
const url=config.SUPABASE_URL,publicKey=config.SUPABASE_PUBLISHABLE_KEY;
if(new URL(url).hostname!==`${ref}.supabase.co`)throw Error('client.qa.local.json does not point at EDULEARN_QA_REF.');
// The everyday client config points at the real project: refuse to ever target it.
const everyday=new URL('../client.local.json',import.meta.url);
if(existsSync(everyday)&&new URL(JSON.parse(await readFile(everyday,'utf8')).SUPABASE_URL).hostname===`${ref}.supabase.co`)
  throw Error('Refusing: EDULEARN_QA_REF is the project in client.local.json.');

const cli=fileURLToPath(new URL('../node_modules/supabase/dist/supabase.js',import.meta.url));
const work=new URL('../../work/',import.meta.url);await mkdir(work,{recursive:true});
const accountsFile=new URL('edulearn-qa-accounts.json',work);
const uuid=v=>{assert.match(String(v),/^[0-9a-f-]{36}$/);return v;};

function cliJson(args) {
  const r=spawnSync(process.execPath,[cli,...args,'--project-ref',ref,'--workdir',workdir,'--output-format','json'],
    {encoding:'utf8',timeout:90000,windowsHide:true});
  if(r.status!==0)throw Error(`Supabase CLI ${args.slice(0,2).join(' ')} failed (details withheld).`);
  return JSON.parse(r.stdout);
}
export async function sql(statement) {
  const path=fileURLToPath(new URL(`qa-live-${randomUUID()}.sql`,work));
  await writeFile(path,statement);
  try{const out=cliJson(['db','query','--linked','--file',path]);return out.rows??out;}finally{await unlink(path);}
}
let serverKey;
function secretKey() {
  if(serverKey)return serverKey;
  const found=[];const walk=v=>{if(v&&typeof v==='object'){if(typeof v.api_key==='string')found.push(v);Object.values(v).forEach(walk);}};
  walk(cliJson(['projects','api-keys','--reveal']));
  const k=found.find(k=>k.type==='secret'&&k.api_key.startsWith('sb_secret_'))??found.find(k=>k.name==='service_role');
  assert.ok(k,'No server key available through the authenticated CLI.');
  return serverKey=k.api_key;
}
async function http(path,{token,method='GET',body,admin=false}={}) {
  const key=admin?secretKey():publicKey;
  const headers={apikey:key,'Content-Type':'application/json',
    ...(token?{Authorization:`Bearer ${token}`}:admin&&!key.startsWith('sb_secret_')?{Authorization:`Bearer ${key}`}:{})};
  let res;
  // Retry only transport failures (DNS hiccups, resets); HTTP errors are returned as-is.
  for(let attempt=1;;attempt++){
    try{res=await fetch(url+path,{method,headers,body:body===undefined?undefined:JSON.stringify(body),signal:AbortSignal.timeout(60000)});break;}
    catch(error){if(attempt>=4)throw error;await new Promise(r=>setTimeout(r,1500*attempt));}
  }
  const text=await res.text();let data;try{data=JSON.parse(text);}catch{data=text;}
  return {status:res.status,data};
}
async function rpc(token,name,body={}) {
  const r=await http(`/rest/v1/rpc/${name}`,{token,method:'POST',body});
  assert.equal(r.status,200,`${name}: HTTP ${r.status} ${r.data?.message??''}`);
  assert.equal(r.data?.error,undefined,`${name}: ${r.data?.error}`);return r.data;
}
async function refresh(session) {
  const r=await http('/auth/v1/token?grant_type=refresh_token',{method:'POST',body:{refresh_token:session.refresh_token}});
  assert.equal(r.status,200,'Session refresh failed; reseed the QA accounts.');
  session.refresh_token=r.data.refresh_token;return r.data.access_token;
}
async function load(){return JSON.parse(await readFile(accountsFile,'utf8'));}
async function save(a){await writeFile(accountsFile,JSON.stringify(a,null,2)+'\n');}
export async function staffToken(account,role) {
  const s=account.staff.find(s=>s.role===role);
  const r=await http('/auth/v1/token?grant_type=password',{method:'POST',body:{email:s.email,password:s.password}});
  assert.equal(r.status,200,`${role} password sign-in failed`);return r.data.access_token;
}

async function seed() {
  if(existsSync(accountsFile)&&(await load()).project===ref){console.log('QA accounts already exist; run cleanup first to reseed.');return;}
  const batch=randomUUID().slice(0,8),users=[];
  const staff=[];
  try {
    for(const role of ['admin','teacher']) {
      const email=`qa.${role}.${batch}@edulearn.test`,password=`Qa!${randomBytes(15).toString('base64url')}7z`;
      const name=role==='admin'?'QA Administrator':'QA Teacher';
      const r=await http('/auth/v1/admin/users',{admin:true,method:'POST',body:{email,password,email_confirm:true,
        app_metadata:{role,edulearn_qa:true,qa_batch:batch},user_metadata:{display_name:name}}});
      assert.equal(r.status,200,`Creating ${role} failed: HTTP ${r.status}`);
      const id=uuid((r.data.user??r.data).id);users.push(id);
      await sql(`insert into public.profiles(user_id,role,active,display_name,email) values('${id}','${role}',true,'${name}','${email}');`);
      staff.push({role,email,password,userId:id});
    }
    const account={project:ref,batch,createdAt:new Date().toISOString(),staff,students:[]};
    const adminToken=await staffToken(account,'admin');
    const cls=await rpc(adminToken,'create_class',{teacher_id:staff[1].userId,grade_level:6,section:`QA Live ${batch}`,subject:'Araling Panlipunan'});
    account.classId=uuid(cls.classId);account.classCode=cls.classCode;
    for(const n of [1,2,3]) {
      const number=`QA-${batch.toUpperCase()}-${n}`;
      const p=await rpc(adminToken,'provision_student',{class_id:account.classId,name:`QA Learner ${n}`,student_number:number});
      const anon=await http('/auth/v1/signup',{method:'POST',body:{data:{}}});
      assert.equal(anon.status,200,'Anonymous sign-in failed');users.push(uuid(anon.data.user.id));
      await rpc(anon.data.access_token,'join_student',{student_number:number,code:p.code});
      account.students.push({n,name:`QA Learner ${n}`,studentNumber:number,studentId:p.studentId,
        authUserId:anon.data.user.id,refresh_token:anon.data.refresh_token});
    }
    await save(account);
    console.log(JSON.stringify({seeded:true,batch,classId:account.classId,teacher:staff[1].email,admin:staff[0].email,
      learners:account.students.map(s=>s.studentNumber),credentialsFile:fileURLToPath(accountsFile)},null,2));
  } catch(error) {
    if(users.length)await cleanupUsers(users).catch(()=>console.error('Partial cleanup failed; inspect qa batch',batch));
    throw error;
  }
}

async function cleanupUsers(list,classId) {
  const ids=list.map(id=>`'${uuid(id)}'`).join(',');
  const cls=classId?`'${uuid(classId)}'`:`(select id from public.classes where created_by in(${ids}))`;
  await sql(`begin;
    delete from private.action_receipts where student_id in(select id from public.roster where class_id in(${cls}));
    delete from private.quest_archives where student_id in(select id from public.roster where class_id in(${cls}));
    delete from private.quest_catalogs where student_id in(select id from public.roster where class_id in(${cls}));
    delete from public.student_progress where student_id in(select id from public.roster where class_id in(${cls}));
    delete from public.classroom_events where class_id in(${cls});
    delete from private.student_invites where issued_by in(${ids});
    delete from public.enrollments where user_id in(${ids});
    delete from public.roster where class_id in(${cls});
    delete from public.classes where id in(${cls});
    delete from public.profiles where user_id in(${ids});
    delete from auth.users where id in(${ids});
    commit;`);
}

// Answers through the real student-api, exactly like the app; the answer key comes from
// the server's own catalog so no wrong guesses trip the rate limiter.
const catalog=catalogForGrade(6);
const allDays=catalog.markahan.venues.flatMap(v=>v.days);
const answerFor=id=>{for(const d of allDays)for(const i of d.interactions)if(i.id===id)
  return ['match','order'].includes(i.question.type)?i.question.correctOrder:i.question.correctIndex;};
async function game(token,action,payload={}) {
  if(action==='getStudentQuestTrack')return http('/functions/v1/student-api',{token,method:'POST',body:{action}});
  return http('/functions/v1/student-api',{token,method:'POST',body:{action:'studentAction',data:{actionId:randomUUID(),action,payload}}});
}
// One XP-earning answer. Bounded: every step's reply is checked, so a locked chapter or a refused
// action stops with the server's reason instead of retrying forever.
async function earn(token) {
  const must=(r,what)=>{if(r.status!==200)throw Error(`${what} refused: HTTP ${r.status} ${JSON.stringify(r.data).slice(0,200)}`);return r.data;};
  for(let step=0;step<6;step++) {
    // The track read is idempotent, so a transient 503 is retried (answers are never retried).
    let read=await game(token,'getStudentQuestTrack');
    for(let retry=0;retry<3&&read.status===503;retry++){await new Promise(r=>setTimeout(r,2000));read=await game(token,'getStudentQuestTrack');}
    const track=must(read,'getStudentQuestTrack');
    const trackId=track.curriculum.trackId,j=track.state.journey;
    if(j.pending){must(await game(token,'arriveDay',{id:j.pending.to,_trackId:trackId}),'arriveDay');continue;}
    if(!track.state.characterId)must(await game(token,'chooseCharacter',{id:'rizal',_trackId:trackId}),'chooseCharacter');
    const day=track.curriculum.markahan.venues.flatMap(v=>v.days).find(d=>d.id===j.currentDayId);
    const open=day?.interactions.find(i=>!j.claims.includes(i.id));
    if(!open&&!j.completed.includes(j.currentDayId)){must(await game(token,'completeDay',{_trackId:trackId}),'completeDay');continue;}
    if(!open) {
      // Day finished and no automatic arrival (end of a chapter): select the next unfinished day.
      const next=track.curriculum.markahan.venues.filter(v=>v.playable!==false).flatMap(v=>v.days).find(d=>!j.completed.includes(d.id));
      if(!next)throw Error('Learner has finished every playable day.');
      must(await game(token,'selectDay',{id:next.id,_trackId:trackId}),`selectDay ${next.id}`);continue;
    }
    const r=must(await game(token,'answerLearning',{id:open.id,choice:answerFor(open.id),_trackId:trackId}),'answerLearning');
    assert.equal(r.correct,true,'answer key mismatch');
    return r.summary;
  }
  throw Error('Could not reach an answerable activity within 6 steps (next chapter may be locked).');
}
async function play(n=1,times=1) {
  const account=await load();const s=account.students.find(s=>s.n===Number(n));assert.ok(s,'Unknown learner');
  const token=await refresh(s);await save(account);
  const before=(await game(token,'getStudentQuestTrack')).data.summary;
  const stamps=[];let summary=before;
  for(let k=0;k<times;k++){summary=await earn(token);stamps.push({at:new Date().toISOString(),xp:summary.xp,coins:summary.coins});}
  console.log(JSON.stringify({learner:s.name,xpBefore:before.xp,xpAfter:summary.xp,coinsAfter:summary.coins,
    collectiblesAfter:summary.collectibles,events:stamps},null,2));
}
async function status() {
  const account=await load();const out=[];
  for(const s of account.students){const token=await refresh(s);const sum=(await game(token,'getStudentQuestTrack')).data.summary;
    out.push({learner:s.name,xp:sum.xp,coins:sum.coins,collectibles:sum.collectibles,completedDays:sum.completedDays});}
  await save(account);console.log(JSON.stringify(out,null,2));
}
async function cleanup() {
  const account=await load();assert.equal(account.project,ref);
  assert.match(account.batch,/^[0-9a-f]{8}$/);
  // Also teachers created by the CSV-import browser check (qa.<anything>.<batch>@edulearn.test).
  const extra=(await sql(`select user_id from public.profiles where email like 'qa.%.${account.batch}@edulearn.test';`)).map(r=>r.user_id);
  const staffIds=[...new Set([...account.staff.map(s=>s.userId),...extra])];
  await sql(`begin;
    delete from public.ai_class_summaries where class_id='${uuid(account.classId)}';
    delete from public.ai_lesson_drafts where class_id='${uuid(account.classId)}';
    delete from public.ai_quiz_drafts where class_id='${uuid(account.classId)}';
    delete from public.answer_reviews where work_id in(select id from public.classwork where class_id='${uuid(account.classId)}');
    delete from private.submission_attempts where work_id in(select id from public.classwork where class_id='${uuid(account.classId)}');
    delete from private.student_attempts where work_id in(select id from public.classwork where class_id='${uuid(account.classId)}');
    delete from public.submissions where work_id in(select id from public.classwork where class_id='${uuid(account.classId)}');
    delete from private.classwork_questions where work_id in(select id from public.classwork where class_id='${uuid(account.classId)}');
    delete from public.classwork where class_id='${uuid(account.classId)}';
    delete from public.lesson_reads where lesson_id in(select id from public.lessons where class_id='${uuid(account.classId)}');
    delete from public.lessons where class_id='${uuid(account.classId)}';
    delete from private.ai_usage where user_id in(${staffIds.map(id=>`'${uuid(id)}'`).join(',')});
    commit;`);
  await cleanupUsers([...staffIds,...account.students.map(s=>s.authUserId)],account.classId);
  await unlink(accountsFile);console.log('QA accounts removed');
}

// Phase 2 acceptance through the deployed ai-api (mock provider unless a key is configured).
async function aiCheck() {
  const {makePdf,makeDocx,LESSON}=await import('../tests/helpers/edge.mjs');
  const account=await load();const teacher=await staffToken(account,'teacher');
  const s=account.students.find(x=>x.n===3);const learner=await refresh(s);await save(account);
  const ai=body=>http('/functions/v1/ai-api',{token:teacher,method:'POST',body});
  const out={};
  const config=await ai({action:'config'});assert.equal(config.status,200,JSON.stringify(config.data));out.provider=config.data.provider;
  const base={action:'generateQuiz',classId:account.classId,count:6,types:['multipleChoice','trueFalse','identification'],difficulty:'mixed'};
  const sources={text:{kind:'text',text:LESSON},
    pdf:{kind:'file',fileName:'qa-lesson.pdf',contentType:'application/pdf',base64:makePdf(LESSON.split('\n')).toString('base64')},
    docx:{kind:'file',fileName:'qa-lesson.docx',contentType:'application/vnd.openxmlformats-officedocument.wordprocessingml.document',base64:makeDocx(LESSON.split('\n')).toString('base64')},
    topic:{kind:'topic',topic:'Philippine geography'}};
  const drafts={};
  for(const [name,source] of Object.entries(sources)){
    const started=Date.now();const r=await ai({...base,title:`QA AI ${name}`,source});
    assert.equal(r.status,200,`${name}: ${JSON.stringify(r.data).slice(0,300)}`);
    assert.equal(r.data.draft.status,'draft');drafts[name]=r.data.draft;
    out[name]={items:r.data.draft.items.length,ms:Date.now()-started,source:r.data.draft.source};
  }
  const scanned=await ai({...base,source:{kind:'file',fileName:'scan.pdf',contentType:'application/pdf',base64:makePdf([]).toString('base64')}});
  out.scannedPdf={status:scanned.status,message:scanned.data.message};assert.equal(scanned.status,422);
  const ppt=await ai({...base,source:{kind:'file',fileName:'slides.pptx',contentType:'application/vnd.ms-powerpoint',base64:'UEs='}});
  out.pptx={status:ppt.status};assert.equal(ppt.status,400);
  const d=drafts.pdf;const regen=await ai({action:'regenerateItem',draftId:d.id,index:1});
  assert.equal(regen.status,200,JSON.stringify(regen.data));out.regenerated=regen.data.item.question!==d.items[1].question;
  const items=[...d.items];items[1]=regen.data.item;items.splice(5,1);
  await rpc(teacher,'save_ai_quiz_draft',{draft_id:d.id,title:'QA AI quiz (reviewed)',items});
  // Learners cannot read drafts (answer keys) at all.
  const peek=await http(`/rest/v1/ai_quiz_drafts?select=id,items`,{token:learner});
  out.learnerSeesDrafts=Array.isArray(peek.data)?peek.data.length:peek.status;assert.ok(!Array.isArray(peek.data)||peek.data.length===0);
  const published=await rpc(teacher,'publish_ai_quiz',{draft_id:d.id,title:'QA AI quiz (reviewed)',items,status:'published',config:{}});
  out.published={workId:published.workId,points:published.points};
  const begun=await rpc(learner,'begin_student_activity',{work_id:published.workId});
  const dto=JSON.stringify(begun.questions);
  out.studentSeesAnswerKeys=['correctIndex','"answer"','explanation','acceptable'].filter(k=>dto.includes(k));
  assert.deepEqual(out.studentSeesAnswerKeys,[]);
  out.usage=(await rpc(teacher,'ai_usage_today',{})).used;
  console.log(JSON.stringify(out,null,2));
}

// Phase 3 acceptance: smart lesson upload, lesson-to-quiz reuse, background AI grading via cron,
// teacher review queue and student feedback — all through the deployed system.
async function gradingCheck() {
  const {makeDocx,LESSON}=await import('../tests/helpers/edge.mjs');
  const account=await load();const teacher=await staffToken(account,'teacher');
  const learner={};for(const s of account.students)learner[s.n]=await refresh(s);await save(account);
  const ai=body=>http('/functions/v1/ai-api',{token:teacher,method:'POST',body});
  const out={};
  const lesson=await ai({action:'draftLesson',classId:account.classId,source:{kind:'file',fileName:'Mga Isla ng Pilipinas.docx',
    contentType:'application/vnd.openxmlformats-officedocument.wordprocessingml.document',base64:makeDocx(LESSON.split('\n')).toString('base64')}});
  assert.equal(lesson.status,200,JSON.stringify(lesson.data));
  const d=lesson.data.draft;out.lessonDraft={title:d.draft.title,sections:d.draft.sections.length,objectives:d.draft.objectives.length,keyTerms:d.draft.keyTerms.length};
  const quiz=await ai({action:'generateQuiz',count:5,types:['multipleChoice','identification'],difficulty:'easy',source:{kind:'lessonDraft',draftId:d.id}});
  assert.equal(quiz.status,200,JSON.stringify(quiz.data));out.quizFromLesson={items:quiz.data.draft.items.length,source:quiz.data.draft.source.kind};
  const pub=await rpc(teacher,'publish_ai_lesson',{draft_id:d.id,lesson:d.draft,status:'published'});
  const room=await rpc(learner[2],'get_student_classroom',{});
  out.learnerSeesLesson=room.materials.some(m=>m.id===pub.lessonId);assert.ok(out.learnerSeesLesson);
  // A quiz with an identification item and an explanation per item.
  const work=(await rpc(teacher,'save_classwork',{class_id:account.classId,title:`QA grading ${Date.now()}`,type:'quiz',status:'published',config:{},
    questions:[{id:'q1',text:'Who is the national hero of the Philippines?',type:'shortAnswer',answer:'José Rizal',acceptable:['Rizal'],points:3,
      explanation:'José Rizal is the national hero.'},
      {id:'q2',text:'What is the capital city?',type:'multipleChoice',choices:['Cebu','Manila','Davao'],correctIndex:1,points:1,explanation:'Manila is the capital.'}]})).workId;
  const take=async(n,text,choice)=>{await rpc(learner[n],'begin_student_activity',{work_id:work});
    return rpc(learner[n],'submit_student_activity',{work_id:work,answers:[text,choice],text_response:''});};
  const scores={};
  scores.variant=(await take(3,'Rizal',1)).score;   // accepted variant → credited at once
  scores.close=(await take(2,'Jose Rizal',1)).score; // queued → AI (cron) accepts
  scores.unsure=(await take(1,'Jos Rizl',0)).score;  // queued → low confidence → teacher
  out.instantScores=scores;
  const reviews=async()=>(await http(`/rest/v1/answer_reviews?work_id=eq.${work}&select=id,response,status,confidence,credited`,{token:teacher})).data;
  const started=Date.now();let rows=await reviews();
  while(rows.some(r=>r.status==='queued')&&Date.now()-started<150000){await new Promise(r=>setTimeout(r,5000));rows=await reviews();}
  out.cronSeconds=Math.round((Date.now()-started)/1000);
  out.reviews=rows.map(r=>({response:r.response,status:r.status,confidence:r.confidence,credited:r.credited}));
  const unsure=rows.find(r=>r.response==='Jos Rizl');
  if(unsure?.status==='needs_review')out.teacherAccept=await rpc(teacher,'resolve_answer_review',{review_id:unsure.id,accept:true});
  const sub=async n=>(await http(`/rest/v1/submissions?work_id=eq.${work}&select=score,max_score,student_id`,{token:teacher})).data
    .find(s=>s.student_id===account.students.find(x=>x.n===n).studentId);
  out.finalScores={variant:(await sub(3)).score,close:(await sub(2)).score,unsure:(await sub(1)).score,max:(await sub(1)).max_score};
  out.learner1Feedback=await rpc(learner[1],'get_activity_feedback',{work_id:work});
  console.log(JSON.stringify(out,null,2));
}

// Phase 4 acceptance: insights, weekly summary draft, remedial quiz, school reports, the cron
// dispatch path for weekly summaries, and the private report-export bucket.
async function automationCheck() {
  const account=await load();const teacher=await staffToken(account,'teacher'),admin=await staffToken(account,'admin');
  const ai=body=>http('/functions/v1/ai-api',{token:teacher,method:'POST',body});
  const out={};
  // Seed a short topic-tagged quiz that learners 2 and 3 get wrong, so weak topics and
  // most-missed items exist (synthetic data only).
  const learner={};for(const s of account.students)learner[s.n]=await refresh(s);await save(account);
  const seeded=(await rpc(teacher,'save_classwork',{class_id:account.classId,title:`QA insights ${Date.now()}`,type:'quiz',status:'published',config:{},
    questions:[{id:'q1',text:'Which landform is a large body of water surrounded by land?',type:'multipleChoice',choices:['Lake','Mountain','Plain'],
      correctIndex:0,points:1,topic:'Anyong Tubig',explanation:'A lake is water surrounded by land.'},
      {id:'q2',text:'Which is the highest mountain in the Philippines?',type:'multipleChoice',choices:['Mount Apo','Mount Mayon','Taal'],
      correctIndex:0,points:1,topic:'Anyong Lupa',explanation:'Mount Apo is the highest mountain in the Philippines.'}]})).workId;
  for(const [n,answers] of [[1,[0,0]],[2,[1,2]],[3,[2,1]]]){
    await rpc(learner[n],'begin_student_activity',{work_id:seeded});
    await rpc(learner[n],'submit_student_activity',{work_id:seeded,answers,text_response:''});
  }
  const stats=await rpc(teacher,'class_insights',{class_id:account.classId,inactive_days:7});
  out.insights={students:stats.students,active:stats.activeLast7Days,averageXp:stats.averageXp,
    weakTopics:stats.weakTopics.map(t=>`${t.topic} ${Math.round(t.accuracy*100)}%`),missed:stats.missedItems.length,inactive:stats.inactive.length};
  const summary=await ai({action:'classInsights',classId:account.classId});
  assert.equal(summary.status,200,JSON.stringify(summary.data));
  out.summaryDraft=summary.data.summary.insight.summary.slice(0,160);
  out.approve=await rpc(teacher,'decide_class_summary',{summary_id:summary.data.summary.id,approve:true});
  const topics=stats.weakTopics.map(t=>t.topic);
  const remedialText=[topics.length?`This review covers the topics learners found hardest: ${topics.join(', ')}.`:'',
    ...stats.missedItems.map(m=>`${m.question} ${m.explanation??''}`.trim())].filter(Boolean).join('\n');
  out.remedialSourceChars=remedialText.length;
  if(remedialText.length>=80){
    const quiz=await ai({action:'generateQuiz',classId:account.classId,count:3,types:['multipleChoice'],difficulty:'easy',
      title:'Remedial: weak topics',source:{kind:'text',text:remedialText}});
    out.remedialQuiz={status:quiz.status,items:quiz.data?.draft?.items?.length};
  }
  // School reports: admin only.
  const denied=await http('/rest/v1/rpc/generate_school_reports',{token:teacher,method:'POST',body:{}});out.teacherCannotGenerate=denied.status;
  const gen=await rpc(admin,'generate_school_reports',{});out.reports=gen;
  const rows=(await http('/rest/v1/school_reports?select=kind,data,generated_by&order=kind',{token:admin})).data;
  out.reportRows=rows.filter(r=>gen.reports.length).map(r=>({kind:r.kind,rows:r.data.rows.length,by:r.generated_by}));
  out.teacherSeesReports=(await http('/rest/v1/school_reports?select=id',{token:teacher})).data.length;
  // Scheduled paths, triggered now exactly as pg_cron does (SQL for reports, pg_net → worker for summaries).
  const before=(await sql(`select count(*)::int n from public.ai_class_summaries where generated_by='schedule';`))[0].n;
  out.scheduledReports=(await sql('select private.scheduled_school_reports() as r;'))[0].r.periodEnd;
  out.dispatched=(await sql('select private.dispatch_weekly_summaries() as d;'))[0].d;
  let after=before;const t0=Date.now();
  while(after===before&&Date.now()-t0<90000){await new Promise(r=>setTimeout(r,5000));
    after=(await sql(`select count(*)::int n from public.ai_class_summaries where generated_by='schedule';`))[0].n;}
  out.scheduledSummariesCreated=after-before;out.workerSeconds=Math.round((Date.now()-t0)/1000);
  out.workerRejectsNoSecret=(await http('/functions/v1/automation-worker',{method:'POST',body:{job:'weekly_summaries'}})).status;
  // Export bucket: admins can store and sign; teachers cannot.
  const pdf=Buffer.from('%PDF-1.4\n% QA export check\n%%EOF\n');
  const up=async(token,uid)=>fetch(`${url}/storage/v1/object/school-reports/${uid}/qa-check-${Date.now()}.pdf`,
    {method:'POST',headers:{apikey:publicKey,Authorization:`Bearer ${token}`,'Content-Type':'application/pdf'},body:pdf});
  const adminUid=account.staff.find(s=>s.role==='admin').userId,teacherUid=account.staff.find(s=>s.role==='teacher').userId;
  const adminUp=await up(admin,adminUid);const key=(await adminUp.json()).Key;out.adminUpload=adminUp.status;
  const signed=await http(`/storage/v1/object/sign/${key}`,{token:admin,method:'POST',body:{expiresIn:600}});
  out.signedDownload=(await fetch(`${url}/storage/v1${signed.data.signedURL}`)).status;
  out.teacherUpload=(await up(teacher,teacherUid)).status;
  out.anonymousRead=(await fetch(`${url}/storage/v1/object/public/${key}`)).status;
  console.log(JSON.stringify(out,null,2));
}

// Quest attendance: a learner completes a quest day through the real student-api; the teacher
// sees "Present — pending" and confirms it.
async function attendanceCheck() {
  const account=await load();const teacher=await staffToken(account,'teacher');
  const n=Number(args[0]??3);const s=account.students.find(x=>x.n===n);
  const today=(await sql(`select private.school_today()::text d;`))[0].d;
  await sql(`delete from public.attendance where student_id='${uuid(s.studentId)}' and day='${today}';`);
  const token=await refresh(s);await save(account);
  const before=(await game(token,'getStudentQuestTrack')).data.summary.completedDays;
  let summary;for(let i=0;i<12;i++){summary=await earn(token);if(summary.completedDays>before)break;}
  if(summary.completedDays<=before){ // last answer of a day: the next step completes it
    const track=(await game(token,'getStudentQuestTrack')).data;
    await game(token,'completeDay',{_trackId:track.curriculum.trackId});
  }
  const sheet=await rpc(teacher,'attendance_sheet',{target_class:account.classId,target_day:today});
  const row=sheet.students.find(x=>x.id===s.studentId);
  const out={today,learner:s.name,completedDaysBefore:before,sheetPending:sheet.pending,
    mark:{status:row.status,confirmed:row.confirmed,source:row.source,questDayId:row.questDayId}};
  assert.equal(row.status,'present');assert.equal(row.confirmed,false);
  out.confirmAll=await rpc(teacher,'confirm_attendance',{target_class:account.classId,target_day:today});
  const after=(await rpc(teacher,'attendance_sheet',{target_class:account.classId,target_day:today})).students.find(x=>x.id===s.studentId);
  out.afterConfirm={status:after.status,confirmed:after.confirmed};assert.equal(after.confirmed,true);
  console.log(JSON.stringify(out,null,2));
}

// Only the learner side: clear today's mark, then complete one quest day (no confirming).
async function attendancePlay() {
  const account=await load();const n=Number(args[0]??2);const s=account.students.find(x=>x.n===n);
  const today=(await sql(`select private.school_today()::text d;`))[0].d;
  await sql(`delete from public.attendance where student_id='${uuid(s.studentId)}' and day='${today}';`);
  const token=await refresh(s);await save(account);
  const before=(await game(token,'getStudentQuestTrack')).data.summary.completedDays;
  let summary;for(let i=0;i<12;i++){summary=await earn(token);if(summary.completedDays>before)break;}
  if(summary.completedDays<=before){const track=(await game(token,'getStudentQuestTrack')).data;
    await game(token,'completeDay',{_trackId:track.curriculum.trackId});}
  console.log(JSON.stringify({learner:s.name,today,completedDaysBefore:before}));
}

// Audit probe: every new RPC, table and function refuses callers without the right role.
async function probe() {
  const account=await load();const teacher=await staffToken(account,'teacher');
  const s=account.students.find(x=>x.n===1);const student=await refresh(s);await save(account);
  const cls=account.classId,fake='00000000-0000-4000-8000-000000000001';
  const results=[];
  const check=async(label,res,ok)=>{const pass=ok(res);results.push({label,status:res.status,pass});};
  const denied=r=>r.status>=400||(Array.isArray(r.data)&&r.data.length===0)||r.data?.error;
  const rpcAs=(token,name,body)=>http(`/rest/v1/rpc/${name}`,{token,method:'POST',body});
  const fns=(token,name,body,headers)=>http(`/functions/v1/${name}`,{token,method:'POST',body});
  for(const [who,token] of [['anonymous',null],['student',student]]){
    for(const [name,body] of [['class_insights',{class_id:cls,inactive_days:7}],['attendance_sheet',{target_class:cls,target_day:'2026-11-22'}],
      ['confirm_attendance',{target_class:cls,target_day:'2026-11-22'}],['generate_school_reports',{}],['publish_ai_quiz',{draft_id:fake,title:'x',items:[],status:'published',config:{}}],
      ['resolve_answer_review',{review_id:fake,accept:true}],['decide_class_summary',{summary_id:fake,approve:true}],
      ['server_ai_reserve',{actor:fake,usage_kind:'quiz',per_user:999,per_school:999}],['server_claim_answer_reviews',{max_count:20}],['server_class_insights',{class_id:cls}]])
      await check(`${who} → rpc ${name}`,await rpcAs(token,name,body),denied);
    for(const table of ['ai_quiz_drafts','ai_lesson_drafts','answer_reviews','ai_class_summaries','school_reports','attendance'])
      await check(`${who} → read ${table}`,await http(`/rest/v1/${table}?select=*&limit=1`,{token}),denied);
    await check(`${who} → ai-api`,await fns(token,'ai-api',{action:'config'}),r=>r.status===401||r.status===403);
  }
  for(const w of ['grading-worker','automation-worker'])await check(`no secret → ${w}`,await fns(null,w,{job:'weekly_summaries'}),r=>r.status===401);
  await check('teacher → other class insights',await rpcAs(teacher,'class_insights',{class_id:fake,inactive_days:7}),denied);
  await check('teacher → other class attendance',await rpcAs(teacher,'confirm_attendance',{target_class:fake,target_day:'2026-11-22'}),denied);
  await check('teacher → school reports',await rpcAs(teacher,'generate_school_reports',{}),denied);
  await check('teacher → read school_reports',await http('/rest/v1/school_reports?select=id',{token:teacher}),denied);
  await check('student → report export bucket',{status:(await fetch(`${url}/storage/v1/object/school-reports/${s.authUserId}/x.pdf`,
    {method:'POST',headers:{apikey:publicKey,Authorization:`Bearer ${student}`,'Content-Type':'application/pdf'},body:'%PDF-1.4'})).status},r=>r.status>=400);
  const failed=results.filter(r=>!r.pass);
  console.log(JSON.stringify({checks:results.length,passed:results.length-failed.length,failed},null,2));
}

// Audit: response times of the teacher-facing reads and the AI endpoint (mock provider).
async function latency() {
  const account=await load();const teacher=await staffToken(account,'teacher');
  const day=(await sql(`select private.school_today()::text d;`))[0].d;
  const runs=Number(args[0]??10);const out={};
  const time=async(label,fn)=>{const ms=[];for(let i=0;i<runs;i++){const t=performance.now();const r=await fn();
    if(r.status>=400)throw Error(`${label}: HTTP ${r.status}`);ms.push(performance.now()-t);}
    ms.sort((a,b)=>a-b);const q=p=>Math.round(ms[Math.min(ms.length-1,Math.floor(p*ms.length))]);
    out[label]={runs,p50_ms:q(0.5),p95_ms:q(0.95),max_ms:Math.round(ms.at(-1))};};
  await time('rpc teacher_workspace',()=>http('/rest/v1/rpc/teacher_workspace',{token:teacher,method:'POST',body:{}}));
  await time('rpc class_insights',()=>http('/rest/v1/rpc/class_insights',{token:teacher,method:'POST',body:{class_id:account.classId,inactive_days:7}}));
  await time('rpc attendance_sheet',()=>http('/rest/v1/rpc/attendance_sheet',{token:teacher,method:'POST',body:{target_class:account.classId,target_day:day}}));
  await time('ai-api config',()=>http('/functions/v1/ai-api',{token:teacher,method:'POST',body:{action:'config'}}));
  console.log(JSON.stringify(out,null,2));
}

const [command,...args]=process.argv.slice(2);
if(import.meta.url===`file:///${process.argv[1].replace(/\\/g,'/')}`||process.argv[1]?.endsWith('qa-live.mjs')) {
  const run={seed,play:()=>play(args[0]??1,Number(args[1]??1)),status,cleanup,ai:aiCheck,grading:gradingCheck,automation:automationCheck,attendance:attendanceCheck,'attendance-play':attendancePlay,probe,latency}[command];
  if(!run){console.error('Usage: qa-live.mjs seed|play [learner] [times]|status|cleanup');process.exit(2);}
  await run();
}
