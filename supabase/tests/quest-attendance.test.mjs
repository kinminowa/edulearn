import {before,test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFile,readdir} from 'node:fs/promises';
import {PGlite} from '@electric-sql/pglite';
import {pgcrypto} from '@electric-sql/pglite/contrib/pgcrypto';

// Attendance from daily quests: pending until the teacher confirms; teacher marks always win.
const db=new PGlite({extensions:{pgcrypto}});
const ids=Object.fromEntries(['admin','teacher','otherTeacher','ana','ben','cara'].map(n=>[n,randomUUID()]));
const roster={};let classA;let today;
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
// What student-api's server_commit_game (security definer, table owner) does: write the summary.
const play=(name,completed)=>(query(`insert into public.student_progress(student_id,state,revision,summary) values($1,'{}',1,$2)
  on conflict(student_id) do update set summary=excluded.summary,revision=public.student_progress.revision+1,updated_at=now()`,
  [roster[name],{xp:completed.length*20,completedDayIds:completed}]));
const row=async name=>(await query('select status,confirmed,source,quest_day_id from public.attendance where student_id=$1 and day=$2',[roster[name],today]))[0];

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
  classA=(await as('admin',()=>rpc('create_class',[ids.teacher,6,'Attendance A','Araling Panlipunan']))).classId;
  await as('admin',()=>rpc('create_class',[ids.otherTeacher,6,'Attendance B','Araling Panlipunan']));
  for(const [i,name] of ['ana','ben','cara'].entries()){
    const issued=await as('admin',()=>rpc('provision_student',[classA,`Synthetic ${name}`,`QA-00${i}`]));
    roster[name]=issued.studentId;await as(name,()=>rpc('join_student',[`QA-00${i}`,issued.code]));
  }
  today=(await query("select private.school_today()::text as d"))[0].d;
});

test('completing a quest day marks the learner Present — pending, for today in Asia/Manila',async()=>{
  await play('ana',[]);
  assert.equal(await row('ana'),undefined,'starting the game without completing a day marks nothing');
  await play('ana',['q1-d1']);
  assert.deepEqual(await row('ana'),{status:'present',confirmed:false,source:'quest',quest_day_id:'q1-d1'});
  await play('ana',['q1-d1','q1-d2']);
  assert.equal((await query('select count(*)::int n from public.attendance where student_id=$1',[roster.ana]))[0].n,1,'one record per day');
  const sheet=await as('teacher',()=>rpc('attendance_sheet',[classA,today]));
  assert.equal(sheet.pending,1);assert.equal(sheet.savedAt,null,'pending marks are not a saved (final) sheet');
  const ana=sheet.students.find(s=>s.id===roster.ana);
  assert.deepEqual([ana.status,ana.confirmed,ana.source,ana.questDayId],['present',false,'quest','q1-d1']);
  assert.equal(sheet.students.find(s=>s.id===roster.cara).status,null,'learners who did not play stay unmarked');
  assert.equal(ana.week.length,7,'the week view covers Monday to Sunday');
  assert.ok(ana.week.some(w=>w.day===today&&w.status==='present'),"today's pending mark appears in the week, even on a weekend");
});

test('a teacher mark is never overwritten by a quest, and teacher saves are always final',async()=>{
  await as('teacher',()=>rpc('save_attendance',[classA,today,JSON.stringify([{studentId:roster.ben,status:'excused',remark:'Clinic'}])]));
  await play('ben',['q1-d1']);
  assert.deepEqual(await row('ben'),{status:'excused',confirmed:true,source:'teacher',quest_day_id:null});
  // Changing a pending quest mark makes it final with the teacher's status.
  await play('cara',['q1-d1']);
  await as('teacher',()=>rpc('save_attendance',[classA,today,JSON.stringify([{studentId:roster.cara,status:'late',remark:''}])]));
  assert.deepEqual(await row('cara'),{status:'late',confirmed:true,source:'teacher',quest_day_id:'q1-d1'},'teacher decided; quest origin kept');
});

test('Confirm all finalises only pending marks, for the owning teacher only',async()=>{
  await rejects(as('otherTeacher',()=>rpc('confirm_attendance',[classA,today])),'42501');
  await rejects(as('ana',()=>rpc('confirm_attendance',[classA,today])),'42501');
  assert.equal((await as('ana',()=>query('select * from public.attendance'))).length,0,'students cannot read attendance');
  const r=await as('teacher',()=>rpc('confirm_attendance',[classA,today]));
  assert.equal(r.confirmed,1);
  assert.equal((await row('ana')).confirmed,true);
  assert.equal((await as('teacher',()=>rpc('attendance_sheet',[classA,today]))).pending,0);
});

test('attendance works read-only through the API and never blocks a game save',async()=>{
  await as('teacher',async()=>0);   // registers the session outside the read-only transaction
  await query("select set_config('request.jwt.claims',$1,false)",[JSON.stringify({sub:ids.teacher,session_id:ids.teacher,role:'authenticated',app_metadata:{role:'teacher'}})]);
  await db.exec('begin read only');
  try{await db.exec('set local role authenticated');await rpc('attendance_sheet',[classA,today]);}finally{await db.exec('rollback');}
  // An inactive class must not make the progress write fail.
  await query("update public.classes set status='archived' where id=$1",[classA]);
  try{await play('cara',['q1-d1','q1-d2','q1-d3']);}finally{await query("update public.classes set status='active' where id=$1",[classA]);}
  const events=(await query('select count(*)::int n from public.classroom_events where class_id=$1',[classA]))[0].n;
  assert.ok(events>0,'attendance changes raise classroom events for live dashboards');
});
