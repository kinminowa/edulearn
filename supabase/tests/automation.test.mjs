import {before,test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFile,readdir} from 'node:fs/promises';
import {PGlite} from '@electric-sql/pglite';
import {pgcrypto} from '@electric-sql/pglite/contrib/pgcrypto';
import {loadEdge,loadShared} from './helpers/edge.mjs';

const db=new PGlite({extensions:{pgcrypto}});
const ids=Object.fromEntries(['admin','teacher','otherTeacher','ana','ben','cara'].map(n=>[n,randomUUID()]));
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
const rejects=(p,code)=>assert.rejects(p,e=>{assert.equal(e.code,code,e.message);return true;});

before(async()=>{
  await db.exec(`
    create role anon; create role authenticated; create role service_role bypassrls; create role authenticator;
    create schema auth;
    create table auth.users(id uuid primary key, raw_app_meta_data jsonb default '{}', email text, email_confirmed_at timestamptz, last_sign_in_at timestamptz);
    create table auth.sessions(id uuid primary key,user_id uuid references auth.users(id) on delete cascade,not_after timestamptz);
    create function auth.jwt() returns jsonb language sql stable as $$select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb$$;
    create function auth.uid() returns uuid language sql stable as $$select (auth.jwt()->>'sub')::uuid$$;
    create function auth.role() returns text language sql stable as $$select auth.jwt()->>'role'$$;
    grant usage on schema auth to anon, authenticated, service_role;
    grant execute on function auth.jwt(), auth.uid(), auth.role() to anon, authenticated, service_role;`);
  const dir=new URL('../migrations/',import.meta.url);
  for(const f of (await readdir(dir)).filter(f=>f.endsWith('.sql')).sort())await db.exec(await readFile(new URL(f,dir),'utf8'));
  for(const [name,id] of Object.entries(ids)) {
    await query('insert into auth.users(id,raw_app_meta_data,last_sign_in_at) values ($1,$2,$3)',[id,{role:staff(name)},name==='otherTeacher'?null:new Date()]);
    if(staff(name)!=='student')await query('insert into public.profiles(user_id,role,active,display_name,email) values ($1,$2,true,$3,$4)',
      [id,staff(name),`Synthetic ${name}`,`${name}@edulearn.test`]);
  }
  classA=(await as('admin',()=>rpc('create_class',[ids.teacher,6,'Insights A','Araling Panlipunan']))).classId;
  classB=(await as('admin',()=>rpc('create_class',[ids.otherTeacher,5,'Insights B','Araling Panlipunan']))).classId;
  for(const [i,name] of ['ana','ben','cara'].entries()){
    const issued=await as('admin',()=>rpc('provision_student',[classA,`Synthetic ${name}`,`I-00${i}`]));
    roster[name]=issued.studentId;await as(name,()=>rpc('join_student',[`I-00${i}`,issued.code]));
  }
  // Game progress: ana and ben played recently; cara never did.
  for(const [name,xp] of [['ana',320],['ben',90]])
    await query(`insert into public.student_progress(student_id,state,summary,updated_at) values($1,'{}',$2,now())
      on conflict(student_id) do update set summary=excluded.summary,updated_at=now()`,[roster[name],{xp,completedDays:xp/20}]);
  const questions=[
    {id:'q1',text:'Largest island group?',type:'multipleChoice',choices:['Luzon','Mindanao'],correctIndex:0,points:1,topic:'Geography',explanation:'Luzon is the largest.'},
    {id:'q2',text:'Capital city?',type:'multipleChoice',choices:['Cebu','Manila'],correctIndex:1,points:1,topic:'Geography',explanation:'Manila is the capital.'},
    {id:'q3',text:'National hero?',type:'shortAnswer',answer:'Rizal',points:1,topic:'Heroes',explanation:'Rizal is the national hero.'},
  ];
  const work=(await as('teacher',()=>rpc('save_classwork',[classA,'Week 1 check','quiz','published','{}',JSON.stringify(questions),null,null]))).workId;
  for(const [name,answers] of [['ana',[0,1,'Rizal']],['ben',[1,0,'Rizal']]]){
    await as(name,()=>rpc('begin_student_activity',[work,false]));
    await as(name,()=>rpc('submit_student_activity',[work,JSON.stringify(answers),'']));
  }
});

test('class insights come from real answers and activity, for the owning teacher only',async()=>{
  const insight=await as('teacher',()=>rpc('class_insights',[classA,7]));
  assert.equal(insight.students,3);assert.equal(insight.activeLast7Days,2);
  assert.deepEqual(insight.inactive.map(l=>l.name),['Synthetic cara']);
  const geo=insight.weakTopics.find(t=>t.topic==='Geography');
  assert.equal(Number(geo.accuracy),0.5);assert.equal(geo.attempts,4);
  assert.ok(!insight.weakTopics.some(t=>t.topic==='Heroes'),'a topic everyone got right is not weak');
  assert.deepEqual(insight.missedItems.map(m=>m.question).sort(),['Capital city?','Largest island group?']);
  assert.equal(insight.missedItems[0].explanation.length>0,true);
  assert.equal(Number(insight.averageXp),136.7);
  await rejects(as('otherTeacher',()=>rpc('class_insights',[classA,7])),'42501');
  await rejects(as('ana',()=>rpc('class_insights',[classA,7])),'42501');
  assert.equal((await as('admin',()=>rpc('class_insights',[classA,7]))).students,3);
});

test('weekly summaries are drafts the owning teacher approves or dismisses',async()=>{
  const [{id}]=await query(`insert into public.ai_class_summaries(class_id,week_start,insight,generated_by) values($1,current_date,$2,'schedule') returning id`,
    [classA,{summary:'Draft',highlights:[],recommendations:[]}]);
  assert.equal((await as('ana',()=>query('select id from public.ai_class_summaries'))).length,0);
  assert.equal((await as('otherTeacher',()=>query('select id from public.ai_class_summaries'))).length,0);
  await rejects(as('otherTeacher',()=>rpc('decide_class_summary',[id,true,null])),'42501');
  await as('teacher',()=>rpc('decide_class_summary',[id,true,{summary:'Edited by teacher',highlights:['x'],recommendations:[]}]));
  const [row]=await query('select status,insight from public.ai_class_summaries where id=$1',[id]);
  assert.equal(row.status,'approved');assert.equal(row.insight.summary,'Edited by teacher');
  const due=await as(null,()=>rpc('server_classes_due_summary',[]),'service_role');
  assert.deepEqual(due.map(d=>d.classId).sort(),[classA,classB].sort(),'teacher-made summaries do not block the weekly scheduled one');
});

test('school reports: admin only, idempotent per week, built from real data',async()=>{
  await rejects(as('teacher',()=>rpc('generate_school_reports',[null])),'42501');
  const first=await as('admin',()=>rpc('generate_school_reports',['2026-11-21']));
  const again=await as('admin',()=>rpc('generate_school_reports',['2026-11-21']));
  assert.deepEqual(first.reports,again.reports,'same week refreshes the same rows');
  assert.equal(first.periodStart,'2026-11-15');
  const rows=await as('admin',()=>query('select kind,data,generated_by from public.school_reports order by kind'));
  assert.deepEqual(rows.map(r=>r.kind),['inactive_users','top_performers','weekly_activity']);
  const top=rows.find(r=>r.kind==='top_performers').data;
  assert.deepEqual(top.rows.slice(0,2).map(r=>[r[0],r[1],r[3]]),[[1,'Synthetic ana',320],[2,'Synthetic ben',90]]);
  const inactive=rows.find(r=>r.kind==='inactive_users').data.rows.map(r=>[r[0],r[1]]);
  assert.ok(inactive.some(([t,n])=>t==='Learner'&&n==='Synthetic cara'));
  assert.ok(inactive.some(([t,n])=>t==='Teacher'&&n==='Synthetic otherTeacher'),'teacher who never signed in');
  assert.ok(!inactive.some(([,n])=>n==='Synthetic ana'));
  const activity=rows.find(r=>r.kind==='weekly_activity').data;
  assert.deepEqual(activity.columns.slice(0,3),['Class','Teacher','Learners']);
  assert.equal(activity.rows.find(r=>r[1]==='Synthetic teacher')[2],3);
  assert.equal((await as('teacher',()=>query('select id from public.school_reports'))).length,0,'teachers cannot read school reports');
  const scheduled=await query('select private.scheduled_school_reports() as r');
  assert.equal(scheduled[0].r.reports.length,3);
});

test('the AI only ever receives anonymous class data',async()=>{
  const {anonymize,relabel}=await loadShared('insights.ts');
  const raw={className:'6 – A',students:3,activeLast7Days:1,averageXp:50,
    inactive:[{studentId:'s1',name:'Maria Clara',daysIdle:9},{studentId:'s2',name:'Juan Dela Cruz',daysIdle:null}],
    weakTopics:[{topic:'Geography',accuracy:0.4,attempts:10}],missedItems:[{question:'Capital?',missRate:0.8,workId:'w'}]};
  const sent=JSON.stringify(anonymize(raw));
  for(const secret of ['Maria','Juan','s1','s2','studentId'])assert.ok(!sent.includes(secret),`prompt leaks ${secret}`);
  assert.match(sent,/Learner 1/);
  const shown=relabel({summary:'Check on Learner 2.',highlights:['Learner 1 is idle'],recommendations:[]},raw);
  assert.equal(shown.summary,'Check on Juan Dela Cruz.');assert.equal(shown.highlights[0],'Maria Clara is idle');
});

function stub(stats) {
  const me='11111111-1111-4111-8111-111111111111',cls='33333333-3333-4333-8333-333333333333';
  const state={summaries:[],reserved:0};
  const builder=table=>{const filters=[];let insert=null;const rows={classes:[{id:cls,status:'active',teacher_id:me}],profiles:[{user_id:me,active:true,role:'teacher'}],ai_class_summaries:state.summaries}[table];
    const q={select:()=>q,eq:(k,v)=>{filters.push([k,v]);return q;},insert:row=>{insert=row;if(table==='ai_class_summaries'){state.summaries.push(row);}return q;},
      maybeSingle:async()=>({data:rows.find(r=>filters.every(([k,v])=>r[k]===v))??null}),
      single:async()=>({data:{id:randomUUID(),status:'draft',...insert},error:null}),
      then:(ok)=>ok({error:null})};return q;};
  const client={auth:{getUser:async()=>({data:{user:{id:me,app_metadata:{role:'teacher'}}},error:null})},from:builder,
    rpc:async(name)=>{if(name==='server_class_insights')return {data:stats};if(name==='server_classes_due_summary')return {data:[{classId:cls,teacherId:me}]};
      if(name==='server_ai_reserve'){state.reserved++;return {data:{used:1,limit:10,remaining:9}};}return {data:null};}};
  return {state,client:()=>client,cls};
}
const STATS={className:'6 – A',students:3,activeLast7Days:1,averageXp:136,inactive:[{studentId:'s3',name:'Synthetic cara',daysIdle:null}],
  weakTopics:[{topic:'Geography',accuracy:0.5,attempts:4}],missedItems:[{question:'Capital city?',missRate:0.5}]};

test('teachers get an on-demand summary draft; the weekly worker needs the dispatch secret',async()=>{
  let s=stub(STATS);const api=await loadEdge('ai-api',{client:s.client});
  const r=await api.call({action:'classInsights',classId:s.cls});
  assert.equal(r.status,200,JSON.stringify(r.body));
  assert.match(r.body.summary.insight.summary,/Geography/);
  assert.match(r.body.summary.insight.recommendations.join(' '),/Synthetic cara/,'names are restored for the teacher only');
  assert.equal(s.state.summaries[0].generated_by,'teacher');
  s=stub({...STATS,students:0});const empty=await loadEdge('ai-api',{client:s.client});
  assert.equal((await empty.call({action:'classInsights',classId:s.cls})).status,422);
  s=stub(STATS);const worker=await loadEdge('automation-worker',{client:s.client,env:{EDULEARN_AUTOMATION_SECRET:'weekly-secret'}});
  assert.equal((await worker.call({job:'weekly_summaries'},{bearer:null})).status,401);
  const ok=await worker.call({job:'weekly_summaries'},{bearer:null,headers:{'x-edulearn-dispatch':'weekly-secret'}});
  assert.equal(ok.status,200,JSON.stringify(ok.body));assert.deepEqual([ok.body.created,ok.body.failed],[1,0]);
  assert.equal(s.state.summaries[0].generated_by,'schedule');
});
