import {before,test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFile,readdir} from 'node:fs/promises';
import {PGlite} from '@electric-sql/pglite';
import {pgcrypto} from '@electric-sql/pglite/contrib/pgcrypto';
import {loadEdge,loadShared,makePdf,makeDocx,LESSON} from './helpers/edge.mjs';

// ---------------------------------------------------------------- database rules (real Postgres)
const db=new PGlite({extensions:{pgcrypto}});
const ids=Object.fromEntries(['admin','teacher','otherTeacher','ana'].map(n=>[n,randomUUID()]));
let classA,classB;const roster={};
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
const draftRow=async(cls,teacher,items)=>(await query(`insert into public.ai_quiz_drafts(class_id,teacher_id,title,items,provider)
  values($1,$2,'AI draft',$3,'mock:mock-v1') returning id`,[cls,teacher,JSON.stringify(items)]))[0].id;
const ITEMS=[
  {type:'multipleChoice',question:'Which is the capital of the Philippines?',choices:['Cebu','Manila','Davao','Iloilo'],correctIndex:1,
    explanation:'Manila is the capital city.',topic:'Geography',difficulty:'easy',points:1},
  {type:'trueFalse',question:'The flag has a sun with eight rays.',choices:['True','False'],correctIndex:0,explanation:'Eight rays.',topic:'Symbols',difficulty:'easy',points:1},
  {type:'identification',question:'Who is the national hero?',answer:'José Rizal',acceptable:['Rizal'],explanation:'Rizal is the national hero.',topic:'Heroes',difficulty:'medium',points:2},
];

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
  classA=(await as('admin',()=>rpc('create_class',[ids.teacher,6,'AI A','Araling Panlipunan']))).classId;
  classB=(await as('admin',()=>rpc('create_class',[ids.otherTeacher,6,'AI B','Araling Panlipunan']))).classId;
  const issued=await as('admin',()=>rpc('provision_student',[classA,'Synthetic ana','AI-001']));
  roster.ana=issued.studentId;await as('ana',()=>rpc('join_student',['AI-001',issued.code]));
});

test('usage limits are atomic per teacher and school-wide, and refunds work',async()=>{
  const reserve=(who,perUser,perSchool)=>server(()=>rpc('server_ai_reserve',[ids[who],'quiz',perUser,perSchool]));
  assert.equal((await reserve('teacher',2,100)).remaining,1);
  assert.equal((await reserve('teacher',2,100)).remaining,0);
  assert.deepEqual(await reserve('teacher',2,100),{error:'daily_limit',limit:2});
  await server(()=>rpc('server_ai_release',[ids.teacher]));
  assert.equal((await reserve('teacher',2,100)).remaining,0,'a refunded use can be spent again');
  // School cap: 2 school uses are counted (the refused third and the refund were both undone),
  // so the other teacher is stopped by a shared limit of 2 despite their own allowance of 10.
  assert.deepEqual(await reserve('otherTeacher',10,2),{error:'school_daily_limit',limit:2});
  assert.equal((await reserve('otherTeacher',10,3)).remaining,9);
  const usage=await as('teacher',()=>rpc('ai_usage_today',[]));assert.equal(usage.used,2);
  // Background grading has its own counter: it never spends the teacher's drafting allowance.
  const grade=await server(()=>rpc('server_ai_reserve',[ids.teacher,'grade',50,100]));assert.equal(grade.used,1);
  assert.equal((await as('teacher',()=>rpc('ai_usage_today',[]))).used,2);
  // Clients cannot reserve for themselves or anyone else.
  await rejects(as('teacher',()=>rpc('server_ai_reserve',[ids.teacher,'quiz',999,999])),'42501');
});

test('drafts are private to the owning teacher; students and other teachers see nothing',async()=>{
  const id=await draftRow(classA,ids.teacher,ITEMS);
  assert.equal((await as('teacher',()=>query('select id from public.ai_quiz_drafts where id=$1',[id]))).length,1);
  assert.equal((await as('otherTeacher',()=>query('select id from public.ai_quiz_drafts where id=$1',[id]))).length,0);
  assert.equal((await as('ana',()=>query('select id from public.ai_quiz_drafts'))).length,0);
  await rejects(as('ana',()=>query("update public.ai_quiz_drafts set title='x'")),'42501');
  await rejects(as('otherTeacher',()=>rpc('save_ai_quiz_draft',[id,'Stolen',JSON.stringify(ITEMS)])),'42501');
  await rejects(as('otherTeacher',()=>rpc('publish_ai_quiz',[id,'Stolen',JSON.stringify(ITEMS),'published','{}'])),'42501');
});

test('teacher edits, then publishes; students get the quiz without answer keys or explanations',async()=>{
  const id=await draftRow(classA,ids.teacher,ITEMS);
  const edited=ITEMS.map((it,i)=>i===0?{...it,question:'Which city is the capital of the Philippines?'}:it);
  assert.equal((await as('teacher',()=>rpc('save_ai_quiz_draft',[id,'Philippine basics',JSON.stringify(edited)]))).items,3);
  const published=await as('teacher',()=>rpc('publish_ai_quiz',[id,'Philippine basics',JSON.stringify(edited),'published','{}']));
  assert.equal(published.points,4);
  const [row]=await query('select status,published_work_id from public.ai_quiz_drafts where id=$1',[id]);
  assert.equal(row.status,'published');assert.equal(row.published_work_id,published.workId);
  const [work]=await query('select status,type,title from public.classwork where id=$1',[published.workId]);
  assert.deepEqual(work,{status:'published',type:'quiz',title:'Philippine basics'});
  const [{questions}]=await query('select questions from private.classwork_questions where work_id=$1',[published.workId]);
  assert.deepEqual(questions.map(q=>q.type),['multipleChoice','trueFalse','shortAnswer']);
  assert.equal(questions[2].answer,'José Rizal');assert.equal(questions[0].explanation,'Manila is the capital city.');
  const begun=await as('ana',()=>rpc('begin_student_activity',[published.workId,false]));
  const dto=JSON.stringify(begun.questions);
  for(const secret of ['correctIndex','José Rizal','explanation','acceptable','Manila is the capital'])
    assert.ok(!dto.includes(secret),`student DTO leaks ${secret}`);
  // Exact identification answers still auto-grade with the existing engine.
  const order=begun.questions.map(q=>q.text);
  const answers=order.map(t=>t.startsWith('Which city')?begun.questions.find(q=>q.text===t).choices.indexOf('Manila'):t.startsWith('The flag')?
    begun.questions.find(q=>q.text===t).choices.indexOf('True'):'José Rizal');
  const submitted=await as('ana',()=>rpc('submit_student_activity',[published.workId,JSON.stringify(answers),'']));
  assert.equal(submitted.score,4);
  await rejects(as('teacher',()=>rpc('publish_ai_quiz',[id,'Again',JSON.stringify(edited),'published','{}'])),'22023');
});

test('publishing rejects incomplete or invalid items before anything reaches students',async()=>{
  const bad=[[{...ITEMS[0],correctIndex:9}],[{...ITEMS[2],answer:''}],[{...ITEMS[0],type:'essay'}],[],[{...ITEMS[0],difficulty:'impossible'}]];
  for(const items of bad) {
    const id=await draftRow(classA,ids.teacher,ITEMS);
    await rejects(as('teacher',()=>rpc('publish_ai_quiz',[id,'Bad',JSON.stringify(items),'published','{}'])),'22023');
    assert.equal((await query('select status from public.ai_quiz_drafts where id=$1',[id]))[0].status,'draft');
  }
  const id=await draftRow(classA,ids.teacher,ITEMS);
  assert.deepEqual(await as('teacher',()=>rpc('discard_ai_quiz_draft',[id])),{discarded:true});
  await rejects(as('teacher',()=>rpc('publish_ai_quiz',[id,'Gone',JSON.stringify(ITEMS),'published','{}'])),'22023');
});

// ---------------------------------------------------------------- shared modules
test('extraction reads real PDF and DOCX text and refuses scanned PDFs with a clear message',async()=>{
  const {extractText,ExtractError}=await loadShared('extract_text.ts');
  const pdf=await extractText(makePdf(LESSON.split('\n')),'pdf');
  assert.match(pdf.text,/Luzon is the largest island group/);assert.equal(pdf.pages,1);
  const docx=await extractText(makeDocx(LESSON.split('\n')),'docx');
  assert.match(docx.text,/Andres Bonifacio founded the Katipunan/);
  await assert.rejects(extractText(makePdf([]),'pdf'),e=>e instanceof ExtractError&&e.code==='no_text'&&/scanned/.test(e.message));
  await assert.rejects(extractText(Buffer.from('not a pdf at all'),'pdf'),e=>e.code==='invalid_file');
  await assert.rejects(extractText(Buffer.from('PK but not really a zip file'),'docx'),e=>e.code==='invalid_file');
});

test('normalizeItems keeps only complete, consistent items of the requested types',async()=>{
  const {normalizeItems}=await loadShared('ai_schema.ts');
  const items=normalizeItems({items:[
    {type:'multipleChoice',question:'Capital?',choices:['Cebu','Manila','Manila','Davao'],correctIndex:1,explanation:'x',topic:'Geo',difficulty:'easy'},
    {type:'multipleChoice',question:'Broken answer index',choices:['A','B','C'],correctIndex:7,explanation:'',topic:'',difficulty:'easy'},
    {type:'trueFalse',question:'Rizal is the national hero.',answer:'True',explanation:'',topic:'',difficulty:'weird'},
    {type:'identification',question:'National hero?',answer:'',explanation:'',topic:'',difficulty:'easy'},
    {type:'essay',question:'Write an essay about it.',explanation:'',topic:'',difficulty:'easy'},
    {type:'identification',question:'Capital?',answer:'Manila',explanation:'',topic:'',difficulty:'easy'},
  ]},{types:['multipleChoice','trueFalse','identification'],difficulty:'hard'});
  assert.equal(items.length,2,JSON.stringify(items));
  assert.deepEqual(items[0].choices,['Cebu','Manila','Davao']);assert.equal(items[0].correctIndex,1);
  assert.deepEqual([items[1].correctIndex,items[1].difficulty,items[1].topic],[0,'hard','General']);
});

test('provider is chosen from env only; no key means the offline mock',async()=>{
  const {aiConfig}=await loadShared('ai_service.ts');
  const env=v=>k=>v[k];
  assert.equal(aiConfig(env({})).provider,'mock');
  assert.equal(aiConfig(env({AI_PROVIDER:'claude'})).provider,'mock','claude without a key falls back to mock');
  assert.equal(aiConfig(env({GEMINI_API_KEY:'k'})).provider,'gemini');
  const claude=aiConfig(env({AI_PROVIDER:'claude',ANTHROPIC_API_KEY:'k'}));
  assert.deepEqual([claude.provider,claude.model],['claude','claude-haiku-5-5']);
  assert.equal(aiConfig(env({GEMINI_API_KEY:'k'})).model,'gemini-3.5-flash-lite');
  assert.equal(aiConfig(env({AI_MAX_ITEMS:'500'})).maxItems,30,'item cap cannot be raised above 30');
});

test('mock provider drafts the requested mix with valid answers drawn from the lesson',async()=>{
  const {generateQuiz,aiConfig,checkAnswer,summarizeLesson,classInsights}=await loadShared('ai_service.ts');
  const config=aiConfig(()=>undefined);
  const items=await generateQuiz(config,{sourceText:LESSON,count:9,types:['multipleChoice','trueFalse','identification'],difficulty:'mixed'});
  assert.equal(items.length,9);
  assert.deepEqual([...new Set(items.map(i=>i.type))].sort(),['identification','multipleChoice','trueFalse']);
  for(const i of items){
    if(i.type==='identification')assert.ok(LESSON.includes(i.answer));
    else assert.ok(i.correctIndex>=0&&i.correctIndex<i.choices.length);
    assert.ok(i.explanation.length>10);
  }
  const avoid=items.map(i=>i.question);
  const fresh=await generateQuiz(config,{sourceText:LESSON,count:1,types:['identification'],difficulty:'easy',avoid});
  assert.ok(!avoid.includes(fresh[0].question),'regeneration avoids existing questions');
  const topic=await generateQuiz(config,{sourceText:'',topic:'Philippine heroes',count:3,types:['multipleChoice'],difficulty:'easy'});
  assert.equal(topic.length,3);
  assert.equal((await checkAnswer(config,{question:'Hero?',expected:'José Rizal',response:'jose rizal'})).confidence,1);
  const typo=await checkAnswer(config,{question:'Hero?',expected:'Bonifacio',response:'Bonifasio'});
  assert.ok(typo.correct&&typo.confidence>=0.85);
  assert.equal((await checkAnswer(config,{question:'Hero?',expected:'Bonifacio',response:'Magellan'})).correct,false);
  const lesson=await summarizeLesson(config,LESSON,'philippine-geography.pdf');
  assert.equal(lesson.title,'philippine geography');assert.ok(lesson.sections.length>=1&&lesson.objectives.length>=1);
  const insight=await classInsights(config,{className:'G6',students:3,activeLast7Days:1,inactive:[{label:'Learner 2',daysIdle:9}],
    weakTopics:[{topic:'Geography',accuracy:0.4,attempts:10}],missedItems:[],averageXp:50});
  assert.match(insight.summary,/Geography/);assert.match(insight.recommendations.join(' '),/Learner 2/);
});

// ---------------------------------------------------------------- ai-api endpoint (stubbed database)
function stubDb({role='teacher',profileRole='teacher',active=true,owns=true,limit=10}={}) {
  const state={drafts:[],used:0,releases:0,inserts:0};
  const me='11111111-1111-4111-8111-111111111111',cls='33333333-3333-4333-8333-333333333333';
  const tables={classes:()=>owns?[{id:cls,status:'active',teacher_id:me}]:[],profiles:()=>[{user_id:me,active,role:profileRole}],
    ai_quiz_drafts:()=>state.drafts};
  const builder=table=>{const filters=[];let insert=null;const q={
    select:()=>q,eq:(k,v)=>{filters.push([k,v]);return q;},
    insert:row=>{insert=row;return q;},
    maybeSingle:async()=>({data:tables[table]().find(r=>filters.every(([k,v])=>r[k]===v))??null}),
    single:async()=>{state.inserts++;const row={id:randomUUID(),status:'draft',...insert};state.drafts.push(row);return {data:row,error:null};}};return q;};
  const client={auth:{getUser:async()=>({data:{user:{id:me,app_metadata:{role}}},error:null})},from:builder,
    rpc:async(name)=>{if(name==='server_ai_reserve'){if(state.used>=limit)return {data:{error:'daily_limit',limit}};state.used++;return {data:{used:state.used,limit,remaining:limit-state.used}};}
      if(name==='server_ai_release'){state.used--;state.releases++;return {data:null};}return {data:null};}};
  return {state,client:()=>client,cls};
}

test('ai-api drafts a quiz from pasted text, a PDF, a DOCX or a topic and saves it only as a draft',async()=>{
  const s=stubDb();const api=await loadEdge('ai-api',{client:s.client});
  const base={action:'generateQuiz',classId:s.cls,count:6,types:['multipleChoice','trueFalse','identification'],difficulty:'mixed'};
  for(const source of [{kind:'text',text:LESSON},{kind:'file',fileName:'lesson.pdf',contentType:'application/pdf',base64:makePdf(LESSON.split('\n')).toString('base64')},
    {kind:'file',fileName:'lesson.docx',contentType:'',base64:makeDocx(LESSON.split('\n')).toString('base64')},{kind:'topic',topic:'Philippine geography'}]) {
    const r=await api.call({...base,source});
    assert.equal(r.status,200,JSON.stringify(r.body));
    assert.equal(r.body.draft.status,'draft');assert.equal(r.body.draft.items.length,6);
    assert.equal(r.body.draft.provider,'mock:mock-v1');
  }
  assert.equal(s.state.used,4);
  const regen=await api.call({action:'regenerateItem',draftId:s.state.drafts[0].id,index:2});
  assert.equal(regen.status,200,JSON.stringify(regen.body));
  assert.notEqual(regen.body.item.question,s.state.drafts[0].items[2].question);
  assert.equal(s.state.used,5,'regenerating an item counts toward the limit');
});

test('ai-api refuses scanned PDFs, PowerPoint, non-teachers, other classes and over-limit requests',async()=>{
  const base={action:'generateQuiz',count:5,types:['multipleChoice'],difficulty:'easy'};
  let s=stubDb();let api=await loadEdge('ai-api',{client:s.client});
  let r=await api.call({...base,classId:s.cls,source:{kind:'file',fileName:'scan.pdf',contentType:'application/pdf',base64:makePdf([]).toString('base64')}});
  assert.equal(r.status,422);assert.equal(r.body.error,'no_text');assert.match(r.body.message,/scanned/);
  r=await api.call({...base,classId:s.cls,source:{kind:'file',fileName:'slides.pptx',contentType:'application/vnd.openxmlformats-officedocument.presentationml.presentation',base64:'UEs='}});
  assert.equal(r.status,400);assert.match(r.body.message,/PowerPoint/);
  r=await api.call({...base,classId:s.cls,count:31,source:{kind:'text',text:LESSON}});assert.equal(r.status,400);
  r=await api.call({...base,classId:s.cls,source:{kind:'text',text:'too short'}});assert.equal(r.status,422);
  assert.equal(s.state.used,0,'rejected requests use no allowance');
  s=stubDb({owns:false});api=await loadEdge('ai-api',{client:s.client});
  assert.equal((await api.call({...base,classId:s.cls,source:{kind:'text',text:LESSON}})).status,403);
  s=stubDb({role:'student'});api=await loadEdge('ai-api',{client:s.client});
  assert.equal((await api.call({...base,classId:s.cls,source:{kind:'text',text:LESSON}})).status,403);
  // A teacher who is also an administrator has role 'admin' in the token but still teaches.
  s=stubDb({role:'admin'});api=await loadEdge('ai-api',{client:s.client});
  assert.equal((await api.call({...base,classId:s.cls,source:{kind:'text',text:LESSON}})).status,200);
  assert.equal((await api.call({action:'draftLesson',classId:s.cls,source:{kind:'text',text:LESSON}})).status,200);
  // An administrator without a teacher profile, or a disabled teacher, is still refused.
  s=stubDb({role:'admin',profileRole:'admin'});api=await loadEdge('ai-api',{client:s.client});
  assert.equal((await api.call({...base,classId:s.cls,source:{kind:'text',text:LESSON}})).status,403);
  s=stubDb({active:false});api=await loadEdge('ai-api',{client:s.client});
  assert.equal((await api.call({...base,classId:s.cls,source:{kind:'text',text:LESSON}})).status,403);
  s=stubDb({limit:1});api=await loadEdge('ai-api',{client:s.client});
  assert.equal((await api.call({...base,classId:s.cls,source:{kind:'text',text:LESSON}})).status,200);
  r=await api.call({...base,classId:s.cls,source:{kind:'text',text:LESSON}});
  assert.equal(r.status,429);assert.equal(r.body.error,'daily_limit');assert.equal(s.state.inserts,1);
  assert.equal((await api.call({...base,classId:s.cls,source:{kind:'text',text:LESSON}},{bearer:null})).status,401);
});

test('a provider failure refunds the reserved use and saves no draft',async()=>{
  const s=stubDb();
  const api=await loadEdge('ai-api',{client:s.client,env:{AI_PROVIDER:'gemini',GEMINI_API_KEY:'fake-test-key'}});
  const realFetch=globalThis.fetch;globalThis.fetch=async()=>new Response('{}',{status:503});
  try {
    const r=await api.call({action:'generateQuiz',classId:s.cls,count:3,types:['trueFalse'],difficulty:'easy',source:{kind:'text',text:LESSON}});
    assert.equal(r.status,502);assert.equal(r.body.error,'provider_unavailable');
    assert.deepEqual([s.state.used,s.state.releases,s.state.inserts],[0,1,0]);
  } finally {globalThis.fetch=realFetch;}
});
