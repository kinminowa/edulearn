// Seeds a fresh Supabase application only. Never resets an occupied school database.
// Administrative keys and session tokens are held only in memory, never printed.
import assert from 'node:assert/strict';
import {readFile,writeFile,mkdir} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
import {randomBytes,randomUUID} from 'node:crypto';

const root=fileURLToPath(new URL('../../',import.meta.url));
const cli=fileURLToPath(new URL('../node_modules/supabase/dist/supabase.js',import.meta.url));
const config=JSON.parse(await readFile(new URL('../client.local.json',import.meta.url),'utf8'));
const url=new URL(config.SUPABASE_URL),projectRef=url.hostname.split('.')[0];
assert.match(projectRef,/^[a-z]{20}$/);
const publicKey=config.SUPABASE_PUBLISHABLE_KEY;
const batch=randomUUID(),createdUsers=[],createdClasses=[];
const folder=new URL('../../work/',import.meta.url);
await mkdir(folder,{recursive:true});

function command(args) {
  const r=spawnSync(process.execPath,[cli,...args,'--workdir',root,'--output-format','json'],
    {cwd:root,encoding:'utf8',timeout:60000,windowsHide:true});
  if(r.status!==0)throw new Error(`Supabase ${args[0]} command failed (details withheld to protect credentials).`);
  try{return JSON.parse(r.stdout);}catch{throw Error('Supabase returned an unexpected response.');}
}
function rows(result) {
  if(Array.isArray(result))return result;
  if(result?.rows)return result.rows;
  if(result?.data)return rows(result.data);
  if(result?.result)return rows(result.result);
  throw Error('Cannot read database query result.');
}
async function sql(statement) {
  const path=fileURLToPath(new URL('supabase-demo-operation.sql',folder));
  await writeFile(path,statement);
  return command(['db','query','--linked','--file',path]);
}
function keys(value,result=[]) {
  if(!value||typeof value!=='object')return result;
  if(typeof value.api_key==='string')result.push(value);
  for(const child of Object.values(value))if(child&&typeof child==='object')keys(child,result);
  return result;
}
const inventory=rows(await sql(`select
  (select count(*) from auth.users) as users,
  (select count(*) from public.profiles) as profiles,
  (select count(*) from public.classes) as classes,
  (select count(*) from public.roster) as roster,
  (select count(*) from public.enrollments) as enrollments,
  (select count(*) from public.student_progress) as progress,
  (select count(*) from private.student_invites) as invites,
  (select count(*) from private.action_receipts) as receipts,
  (select count(*) from private.quest_catalogs) as catalogs,
  (select count(*) from private.quest_archives) as archives,
  (select count(*) from public.class_requests) as requests,
  (select count(*) from public.chapter_gates) as gates,
  (select count(*) from storage.objects) as files;`))[0];
if(Object.values(inventory).some(count=>Number(count)!==0)) {
  throw Error('Refusing to clean or reseed: application data or sign-in accounts exist. Inspect and choose an explicit cleanup scope first.');
}

const available=keys(command(['projects','api-keys','--project-ref',projectRef,'--reveal']));
const server=available.find(k=>k.type==='secret'&&k.api_key.startsWith('sb_secret_'))
  ??available.find(k=>k.name==='service_role'&&k.api_key.split('.').length===3);
if(!server)throw Error('A server-side administrative key could not be obtained through the authenticated CLI.');
const adminHeaders={apikey:server.api_key,'Content-Type':'application/json',
  ...(server.api_key.startsWith('sb_secret_')?{}:{Authorization:`Bearer ${server.api_key}`})};

async function api(path,{method='GET',body,headers}={}) {
  const res=await fetch(new URL(path,url),{method,headers:headers??adminHeaders,
    body:body===undefined?undefined:JSON.stringify(body),signal:AbortSignal.timeout(45000)});
  const data=await res.json();
  if(!res.ok)throw Error(`Supabase request ${path.split('?')[0]} failed (HTTP ${res.status}).`);
  return data;
}
async function createStaff(role,email,name,password) {
  const raw=await api('/auth/v1/admin/users',{method:'POST',body:{email,password,email_confirm:true,
    app_metadata:{role,edulearn_demo:true,demo_batch:batch},user_metadata:{display_name:name}}});
  const user=raw.user??raw;assert.match(user.id,/^[a-f0-9-]{36}$/);createdUsers.push(user.id);
  // Roles and approval records are created by this authenticated operator, never a client.
  await sql(`insert into public.profiles(user_id,role,active,display_name,email)
    values('${user.id}','${role}',true,'${name}','${email}');`);
  const session=await api('/auth/v1/token?grant_type=password',{method:'POST',body:{email,password},
    headers:{apikey:publicKey,'Content-Type':'application/json'}});
  assert.equal(session.user.app_metadata.role,role);
  const profile=await api(`/rest/v1/profiles?select=role,active&user_id=eq.${user.id}`,
    {headers:{apikey:publicKey,Authorization:`Bearer ${session.access_token}`}});
  assert.equal(profile[0]?.active,true);assert.equal(profile[0]?.role,role);
  return {user,session};
}
async function rpc(session,name,body) {
  const result=await api(`/rest/v1/rpc/${name}`,{method:'POST',body,
    headers:{apikey:publicKey,Authorization:`Bearer ${session.access_token}`,'Content-Type':'application/json'}});
  if(result.error)throw Error(`Demo operation ${name} was rejected: ${result.error}`);
  return result;
}

try {
  const cleanup=rows(await sql(`with cleaned as (
    delete from private.rate_limits
    where started_at<now()-interval '1 minute'
      and not exists(select 1 from auth.users)
      and not exists(select 1 from public.roster)
    returning key
  ) select count(*) as removed from cleaned;`))[0];
  const adminPassword=`Edu!${randomBytes(15).toString('base64url')}9a`;
  const teacherPassword=`Edu!${randomBytes(15).toString('base64url')}9a`;
  const admin=await createStaff('admin','demo.admin@edulearn.test','Demo Administrator',adminPassword);
  const teacher=await createStaff('teacher','demo.teacher@edulearn.test','Demo Teacher',teacherPassword);
  const students=[];
  for(const grade of [4,5,6]) {
    const cls=await rpc(admin.session,'create_class',{teacher_id:teacher.user.id,grade_level:grade,section:`Demo Grade ${grade}`,subject:'Araling Panlipunan'});
    assert.match(cls.classId,/^[a-f0-9-]{36}$/);createdClasses.push(cls.classId);
    const student=await rpc(admin.session,'provision_student',{class_id:cls.classId,name:`Demo Learner ${grade}`,student_number:`DEMO-G${grade}-001`});
    // Leave join codes unconsumed: the actual student app creates its Auth session on first join.
    students.push({grade,name:`Demo Learner ${grade}`,studentNumber:student.studentNumber,
      joinCode:student.code,classCode:cls.classCode,classId:cls.classId,studentId:student.studentId,
      expiresInDays:student.expiresInDays});
  }
  const teacherClasses=await api('/rest/v1/classes?select=id,grade_level',{
    headers:{apikey:publicKey,Authorization:`Bearer ${teacher.session.access_token}`}});
  assert.equal(teacherClasses.length,3);
  const verify=rows(await sql(`select
    (select count(*) from auth.users) as staff_accounts,
    (select count(*) from public.classes) as classes,
    (select count(*) from public.roster) as students,
    (select count(*) from private.student_invites where consumed_by is null and not invalidated) as unused_codes;`))[0];
  assert.equal(Number(verify.staff_accounts),2);assert.equal(Number(verify.students),3);assert.equal(Number(verify.unused_codes),3);
  const credentials={project:projectRef,batch,createdAt:new Date().toISOString(),
    staff:[{role:'admin',email:'demo.admin@edulearn.test',password:adminPassword},
      {role:'teacher',email:'demo.teacher@edulearn.test',password:teacherPassword}],students,
    note:'Supabase pilot only. Teacher portal migration is incomplete; teacher email/password is verified against Supabase Auth. Student sign-ins use student number plus join code, not class code.'};
  const destination=new URL('edulearn-demo-accounts.json',folder);
  await writeFile(destination,JSON.stringify(credentials,null,2)+'\n');
  console.log(JSON.stringify({removedStaleTestCounters:Number(cleanup.removed),...verify,
    staffPasswordSignInsVerified:true,teacherClassAccessVerified:true,
    credentialsFile:fileURLToPath(destination)},null,2));
} catch(error) {
  // Remove only resources created during this failed seed; never broad-reset a database.
  if(createdUsers.length) {
    const list=createdUsers.map(id=>`'${id}'`).join(',');
    try {
      await sql(`begin;
        delete from private.student_invites where issued_by in(${list});
        delete from public.roster where class_id in(select id from public.classes where created_by in(${list}));
        delete from public.classes where created_by in(${list});
        delete from public.profiles where user_id in(${list});
        commit;`);
      for(const id of createdUsers)await api(`/auth/v1/admin/users/${id}`,{method:'DELETE'});
    } catch {console.error('Partial seed cleanup failed; inspect the synthetic demo batch before retrying.');}
  }
  throw error;
}
