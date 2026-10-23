// Hosted synthetic-only smoke test. Sessions stay in memory and are never logged.
import assert from 'node:assert/strict';
import {readFile,writeFile,mkdir} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
const root=fileURLToPath(new URL('../../',import.meta.url));
const config=JSON.parse(await readFile(new URL('../client.local.json',import.meta.url),'utf8'));
const key=config.SUPABASE_PUBLISHABLE_KEY,url=config.SUPABASE_URL;
const actors=[];let classId;
const uuid=value=>{assert.match(value,/^[0-9a-f-]{36}$/);return value;};
async function http(path,{session,method='GET',body}={}) {
  const res=await fetch(url+path,{method,headers:{apikey:key,'Content-Type':'application/json',
    ...(session?{Authorization:`Bearer ${session.access_token}`}:{})},body:body===undefined?undefined:JSON.stringify(body),signal:AbortSignal.timeout(60000)});
  const data=await res.json();return {status:res.status,data};
}
async function anon() {
  const r=await http('/auth/v1/signup',{method:'POST',body:{data:{}}});
  assert.equal(r.status,200,`Anonymous sign-in failed: ${r.data?.msg??r.data?.error_code??r.status}`);
  actors.push(uuid(r.data.user.id));return r.data;
}
async function sql(statement) {
  const folder=new URL('../../work/',import.meta.url);await mkdir(folder,{recursive:true});
  const path=fileURLToPath(new URL('supabase-connected-probe.sql',folder));
  await writeFile(path,statement);
  const cli=fileURLToPath(new URL('../node_modules/supabase/dist/supabase.js',import.meta.url));
  const r=spawnSync(process.execPath,[cli,'db','query','--linked','--file',path,'--workdir',root,'--output-format','json'],
    {cwd:root,encoding:'utf8',timeout:60000,windowsHide:true});
  if(r.status!==0)throw Error(`Database test setup failed: ${r.stderr||r.stdout}`);
}
async function rpc(session,name,body) {
  const r=await http(`/rest/v1/rpc/${name}`,{session,method:'POST',body});
  assert.equal(r.status,200,`${name} failed: HTTP ${r.status} ${r.data?.message??''}`);
  assert.equal(r.data.error,undefined,`${name}: ${r.data.error}`);return r.data;
}
async function game(session,action,data={}) {
  return http('/functions/v1/student-api',{session,method:'POST',body:{action,data}});
}
try {
  const admin=await anon(),teacher=await anon(),student=await anon(),outsider=await anon();
  for(const [session,role] of [[admin,'admin'],[teacher,'teacher']]) {
    const id=uuid(session.user.id);
    await sql(`begin; insert into public.profiles(user_id,role,active,display_name)
      values('${id}','${role}',true,'Synthetic connected probe');
      update auth.users set raw_app_meta_data=raw_app_meta_data||'{"role":"${role}"}'::jsonb where id='${id}'; commit;`);
    const fresh=await http('/auth/v1/token?grant_type=refresh_token',{method:'POST',body:{refresh_token:session.refresh_token}});
    assert.equal(fresh.status,200);Object.assign(session,fresh.data);
  }
  const cls=await rpc(admin,'create_class',{teacher_id:teacher.user.id,grade_level:6,section:`Probe ${randomUUID().slice(0,6)}`,subject:'AP'});
  classId=uuid(cls.classId);
  const number=`QA-${randomUUID().slice(0,8).toUpperCase()}`;
  const provision=await rpc(admin,'provision_student',{class_id:classId,name:'Synthetic Learner',student_number:number});
  const enrollment=await rpc(student,'join_student',{student_number:number,code:provision.code});
  assert.equal(enrollment.studentId,provision.studentId);
  const track=await game(student,'getStudentQuestTrack');
  assert.equal(track.status,200,`Quest track failed: HTTP ${track.status} ${JSON.stringify(track.data)}`);
  assert.equal(track.data.curriculum.gradeLevel,6);
  const action={actionId:randomUUID(),action:'chooseCharacter',payload:{id:'rizal',_trackId:track.data.curriculum.trackId}};
  const first=await game(student,'studentAction',action),again=await game(student,'studentAction',action);
  assert.equal(first.status,200,`Game action failed: ${JSON.stringify(first.data)}`);
  assert.equal(first.data.state.characterId,'rizal');assert.deepEqual(first.data,again.data);
  const forged=await http(`/rest/v1/student_progress?student_id=eq.${provision.studentId}`,{
    session:student,method:'PATCH',body:{state:{xp:999999}}});
  assert.ok([401,403].includes(forged.status));
  const hidden=await http('/rest/v1/student_progress?select=*',{session:outsider});
  assert.equal(hidden.status,200);assert.deepEqual(hidden.data,[]);
  await sql(`update public.profiles set active=false where user_id='${uuid(teacher.user.id)}';`);
  const revoked=await game(student,'getStudentQuestTrack');assert.equal(revoked.status,403);
  console.log(JSON.stringify({hostedAuth:true,classCreation:true,studentEnrollment:true,
    grade6Track:true,serverValidatedAction:true,idempotentReplay:true,directProgressWritesDenied:true,
    otherStudentDataHidden:true,teacherDisablementRevokesStudent:true},null,2));
} finally {
  if(actors.length) {
    const list=actors.map(id=>`'${uuid(id)}'`).join(',');
    await sql(`begin;
      delete from private.action_receipts where student_id in(select id from public.roster where auth_user_id in(${list}));
      delete from private.quest_archives where student_id in(select id from public.roster where auth_user_id in(${list}));
      delete from private.quest_catalogs where student_id in(select id from public.roster where auth_user_id in(${list}));
      delete from public.student_progress where student_id in(select id from public.roster where auth_user_id in(${list}));
      delete from private.student_invites where issued_by in(${list});
      delete from public.enrollments where user_id in(${list});
      delete from public.roster where class_id in(select id from public.classes where created_by in(${list}));
      delete from public.classes where created_by in(${list});
      delete from public.profiles where user_id in(${list});
      delete from auth.users where id in(${list});
      commit;`);
  }
}
