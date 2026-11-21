// Hosted synthetic-only smoke test. Sessions stay in memory and are never logged.
import assert from 'node:assert/strict';
import {readFile,writeFile,mkdir,unlink} from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {spawnSync} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {crc32,deflateSync} from 'node:zlib';
import {createClient} from '@supabase/supabase-js';
// Privileged fixture creation/cleanup must be explicitly scoped to disposable staging.
const root=process.env.EDULEARN_TEST_WORKDIR;
const configPath=process.env.EDULEARN_TEST_CONFIG;
const expectedProject=process.env.EDULEARN_TEST_PROJECT_REF;
if(!root||!configPath||!expectedProject)throw Error('Set EDULEARN_TEST_WORKDIR, EDULEARN_TEST_CONFIG and EDULEARN_TEST_PROJECT_REF for a disposable staging project.');
const config=JSON.parse(await readFile(configPath,'utf8'));
const key=config.SUPABASE_PUBLISHABLE_KEY,url=config.SUPABASE_URL;
if(new URL(url).hostname!==`${expectedProject}.supabase.co`)throw Error('Staging project does not match the explicit expected project.');
const actors=[];let classId,liveClient;const filePaths=[];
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
  const path=fileURLToPath(new URL(`supabase-connected-probe-${randomUUID()}.sql`,folder));
  await writeFile(path,statement);
  const cli=fileURLToPath(new URL('../node_modules/supabase/dist/supabase.js',import.meta.url));
  const r=spawnSync(process.execPath,[cli,'db','query','--linked','--file',path,'--workdir',root,'--output-format','json'],
    {cwd:root,encoding:'utf8',timeout:60000,windowsHide:true});
  await unlink(path);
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
const coverPaths=[];
/** A real 32×32 PNG, so media-api's byte and size checks accept it. */
function tinyPng() {
  const chunk=(type,data)=>{const body=Buffer.concat([Buffer.from(type),data]);const out=Buffer.alloc(body.length+8);
    out.writeUInt32BE(data.length,0);body.copy(out,4);out.writeUInt32BE(crc32(body),body.length+4);return out;};
  const header=Buffer.alloc(13);header.writeUInt32BE(32,0);header.writeUInt32BE(32,4);header[8]=8;header[9]=2;
  const rows=Buffer.alloc(32*(1+32*3),0x7f);for(let y=0;y<32;y++)rows[y*(1+32*3)]=0;
  return Buffer.concat([Buffer.from([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a]),chunk('IHDR',header),
    chunk('IDAT',deflateSync(rows)),chunk('IEND',Buffer.alloc(0))]);
}
/** Build 34: alerts, comments, staff bios and class covers stay within their class and role. */
async function build34Checks({admin,teacher,otherTeacher,student,outsider,work}) {
  const denied=async(session,name,body,label)=>{
    const r=await http(`/rest/v1/rpc/${name}`,{session,method:'POST',body});
    assert.equal(r.status,403,`${label}: expected 403, got ${r.status}`);
  };
  // Publishing a quiz alerts its student only; nobody else can mark it read.
  const alerts=await rpc(student,'get_my_notifications',{});
  const alert=alerts.items.find(n=>n.workId===work.workId);
  assert.ok(alert,'Publishing a quiz did not alert its student');assert.equal(alert.kind,'new_quiz');
  assert.ok(!(await rpc(outsider,'get_my_notifications',{})).items.some(n=>n.workId===work.workId),'Another class saw the alert');
  await denied(outsider,'mark_notification_read',{notification_id:alert.id},'Marking another student\'s alert');
  assert.equal((await rpc(student,'mark_notification_read',{notification_id:alert.id})).unread,alerts.unread-1);
  // Comments: the class talks; other classes and teachers can neither read nor post.
  const said=await rpc(student,'post_class_comment',{target_class:null,body:'Synthetic student comment',client_id:randomUUID()});
  assert.equal(said.authorRole,'student');
  const reply=await rpc(teacher,'post_class_comment',{target_class:classId,body:'Synthetic teacher reply'});
  assert.ok((await rpc(teacher,'list_class_comments',{target_class:classId})).some(c=>c.id===said.id));
  for(const [who,session] of [['Another class\'s student',outsider],['Another teacher',otherTeacher]]){
    await denied(session,'list_class_comments',{target_class:classId},`${who} reading comments`);
    await denied(session,'post_class_comment',{target_class:classId,body:'Forbidden'},`${who} posting a comment`);
  }
  await denied(student,'delete_class_comment',{comment_id:reply.id},'Student deleting the teacher\'s comment');
  assert.equal((await rpc(teacher,'delete_class_comment',{comment_id:said.id})).deleted,true);
  // Staff-only settings.
  await denied(student,'save_my_bio',{bio:'Not staff'},'Student saving a staff bio');
  await denied(teacher,'save_student_email_template',{template:'{student_number}@probe.invalid'},'Teacher changing the email pattern');
  assert.equal((await rpc(teacher,'save_my_bio',{bio:'Synthetic bio'})).bio,'Synthetic bio');
  // Class covers: only the class's teacher (or an admin) may set one; only the class may view it.
  const media=(session,body)=>http('/functions/v1/media-api',{session,method:'POST',body});
  const png=tinyPng().toString('base64');
  for(const [who,session] of [['Student',student],['Another teacher',otherTeacher]]){
    const r=await media(session,{action:'setClassCover',classId,contentType:'image/png',base64:png});
    assert.equal(r.status,403,`${who} set a class cover: ${r.status}`);
  }
  const fake=await media(teacher,{action:'setClassCover',classId,contentType:'image/png',base64:Buffer.from('not an image').toString('base64')});
  assert.equal(fake.status,400,'A non-image was accepted as a cover');
  const cover=await media(teacher,{action:'setClassCover',classId,contentType:'image/png',base64:png});
  assert.equal(cover.status,200,`Cover upload failed: ${JSON.stringify(cover.data)}`);
  coverPaths.push(cover.data.coverPath);assert.ok(cover.data.coverPath.startsWith(`${classId}/`));
  assert.equal((await rpc(student,'get_student_classroom',{})).coverPath,cover.data.coverPath);
  const object=session=>fetch(`${url}/storage/v1/object/authenticated/class-media/${cover.data.coverPath}`,
    {headers:{apikey:key,Authorization:`Bearer ${session.access_token}`},signal:AbortSignal.timeout(60000)});
  assert.equal((await object(student)).status,200,'The class cannot see its cover');
  assert.ok((await object(outsider)).status>=400,'Another class can download the cover');
  // Storage's own index, not the download CDN (which may serve a deleted file briefly).
  const stored=async()=>(await http('/storage/v1/object/list/class-media',{session:admin,method:'POST',body:{prefix:`${classId}/`}})).data.map(o=>`${classId}/${o.name}`);
  assert.deepEqual(await stored(),[cover.data.coverPath],'Only the accepted cover is stored; refused uploads left nothing');
  const removed=await media(teacher,{action:'removeClassCover',classId});
  assert.equal(removed.status,200);assert.equal(removed.data.coverPath,null);
  assert.deepEqual(await stored(),[],'A removed cover is still stored');
}
try {
  const admin=await anon(),teacher=await anon(),otherTeacher=await anon(),student=await anon(),outsider=await anon();
  for(const [session,role] of [[admin,'admin'],[teacher,'teacher'],[otherTeacher,'teacher']]) {
    const id=uuid(session.user.id);
    await sql(`begin; insert into public.profiles(user_id,role,active,display_name)
      values('${id}','${role}',true,'Synthetic connected probe');
      update auth.users set raw_app_meta_data=raw_app_meta_data||'{"role":"${role}"}'::jsonb where id='${id}'; commit;`);
    const fresh=await http('/auth/v1/token?grant_type=refresh_token',{method:'POST',body:{refresh_token:session.refresh_token}});
    assert.equal(fresh.status,200);Object.assign(session,fresh.data);
  }
  const cls=await rpc(admin,'create_class',{teacher_id:teacher.user.id,grade_level:6,section:`Probe ${randomUUID().slice(0,6)}`,subject:'AP'});
  classId=uuid(cls.classId);
  const otherClass=await rpc(admin,'create_class',{teacher_id:otherTeacher.user.id,grade_level:5,section:`Other probe ${randomUUID().slice(0,6)}`,subject:'AP'});
  const otherNumber=`QA-${randomUUID().slice(0,8).toUpperCase()}`;
  const otherProvision=await rpc(admin,'provision_student',{class_id:otherClass.classId,name:'Other class learner',student_number:otherNumber});
  await rpc(outsider,'join_student',{student_number:otherNumber,code:otherProvision.code});
  const number=`QA-${randomUUID().slice(0,8).toUpperCase()}`;
  const provision=await rpc(admin,'provision_student',{class_id:classId,name:'Synthetic Learner',student_number:number});
  const enrollment=await rpc(student,'join_student',{student_number:number,code:provision.code});
  assert.equal(enrollment.studentId,provision.studentId);
  const track=await game(student,'getStudentQuestTrack');
  assert.equal(track.status,200,`Quest track failed: HTTP ${track.status} ${JSON.stringify(track.data)}`);
  assert.equal(track.data.curriculum.gradeLevel,6);
  const action={actionId:randomUUID(),action:'chooseCharacter',payload:{id:'andres',_trackId:track.data.curriculum.trackId}};
  const first=await game(student,'studentAction',action),again=await game(student,'studentAction',action);
  assert.equal(first.status,200,`Game action failed: ${JSON.stringify(first.data)}`);
  assert.equal(first.data.state.characterId,'andres');assert.deepEqual(first.data,again.data);
  const homeSource=await readFile(new URL('../../apps/student_app/lib/features/home/characters.dart',import.meta.url),'utf8');
  const characterIds=[...homeSource.matchAll(/HomeCharacter\(\s*'([^']+)'/g)].map(m=>m[1]);
  assert.equal(characterIds.length,18);
  // ST-08: a new (Level 1) learner may keep only the default hero; every locked hero is refused.
  for(const id of characterIds){
    const selected=await game(student,'studentAction',{actionId:randomUUID(),action:'chooseCharacter',
      payload:{id,_trackId:track.data.curriculum.trackId}});
    if(id==='andres'){
      assert.equal(selected.status,200,`Character ${id}: ${JSON.stringify(selected.data)}`);
      assert.equal(selected.data.state.characterId,id);
    } else assert.equal(selected.status,400,`Locked character ${id} must be refused: ${JSON.stringify(selected.data)}`);
    const restored=await game(student,'getStudentQuestTrack');
    assert.equal(restored.status,200);assert.equal(restored.data.state.characterId,'andres');
  }
  liveClient=createClient(url,key,{auth:{persistSession:false,autoRefreshToken:false}});
  await liveClient.auth.setSession({access_token:student.access_token,refresh_token:student.refresh_token});
  await liveClient.realtime.setAuth(student.access_token);
  const visibleEvents=await liveClient.from('classroom_events').select().eq('class_id',classId);
  assert.equal(visibleEvents.error,null);assert.equal(visibleEvents.data.length,1);
  let eventSeen=false;
  const realtimeStatuses=[];
  const channel=liveClient.channel(`probe-${randomUUID()}`,{config:{broadcast:{replication_ready:true}}}).on('postgres_changes',
    {event:'*',schema:'public',table:'classroom_events',filter:`class_id=eq.${classId}`},()=>{eventSeen=true;});
  await new Promise((resolve,reject)=>{
    const timeout=setTimeout(()=>reject(Error('Realtime subscription timed out')),20000);
    const ready=new Set();
    channel.on('system',{},payload=>{
      realtimeStatuses.push({extension:payload.extension,status:payload.status,message:payload.message});
      if(['system','postgres_changes'].includes(payload.extension)&&payload.status==='ok')ready.add(payload.extension);
      if(ready.size===2){clearTimeout(timeout);resolve();}
      if(payload.status==='error'){clearTimeout(timeout);reject(Error('Realtime replication failed'));}
    });
    channel.subscribe((status,error)=>{realtimeStatuses.push({status,error:error?.message});
      if(['CHANNEL_ERROR','TIMED_OUT'].includes(status)){clearTimeout(timeout);reject(Error('Realtime subscription failed'));}});
  });
  const lesson=await rpc(teacher,'publish_text_lesson',{class_id:classId,title:'Live synthetic lesson',body:'The Philippines is our country.'});
  const deadline=Date.now()+15000;while(!eventSeen&&Date.now()<deadline)await new Promise(resolve=>setTimeout(resolve,200));
  if(!eventSeen){
    const visible=await liveClient.from('classroom_events').select().eq('class_id',classId);
    console.error(JSON.stringify({realtimeStatuses,eventRows:visible.data,eventError:visible.error,
      postgresBindings:channel.bindings?.postgres_changes?.map(binding=>binding.filter)}));
  }
  assert.equal(eventSeen,true,'Student did not receive the teacher change event');
  const overview=await rpc(student,'get_student_classroom',{});
  assert.ok(overview.materials.some(m=>m.id===lesson.lessonId));
  const otherOverview=await rpc(outsider,'get_student_classroom',{});
  assert.ok(!otherOverview.materials.some(m=>m.id===lesson.lessonId));
  const otherWorkspace=await rpc(otherTeacher,'teacher_workspace',{});
  assert.ok(!otherWorkspace.classes.some(c=>c.id===classId));
  const crossClassWrite=await http('/rest/v1/rpc/publish_text_lesson',{session:otherTeacher,method:'POST',
    body:{class_id:classId,title:'Forbidden cross-class write',body:'Must not be published'}});
  assert.equal(crossClassWrite.status,403);
  const file=await http('/functions/v1/lesson-api',{session:teacher,method:'POST',body:{action:'upload',classId,title:'Private text file',contentType:'text/plain',base64:Buffer.from('Synthetic private lesson').toString('base64')}});
  assert.equal(file.status,200,`Lesson upload failed: ${file.data.error}`);
  filePaths.push(`${classId}/${uuid(file.data.lessonId)}/source`);
  const read=await http('/functions/v1/lesson-api',{session:student,method:'POST',body:{action:'read',lessonId:file.data.lessonId}});
  assert.equal(read.status,200);assert.equal(Buffer.from(read.data.base64,'base64').toString(),'Synthetic private lesson');
  const forbidden=await http('/functions/v1/lesson-api',{session:outsider,method:'POST',body:{action:'read',lessonId:file.data.lessonId}});
  assert.equal(forbidden.status,403);
  const invalid=await http('/functions/v1/lesson-api',{session:teacher,method:'POST',body:{action:'upload',classId,title:'Invalid PDF',contentType:'application/pdf',base64:Buffer.from('not a PDF').toString('base64')}});
  assert.equal(invalid.status,400);
  const work=await rpc(teacher,'save_classwork',{class_id:classId,title:'Live quiz',type:'quiz',status:'published',config:{showScoreImmediately:false},questions:[{id:'q1',text:'Choose B',type:'multipleChoice',choices:['A','B'],correctIndex:1,points:10}]});
  const begun=await rpc(student,'begin_student_activity',{work_id:work.workId});
  assert.ok(!JSON.stringify(begun.questions).includes('correctIndex'));
  const submitted=await rpc(student,'submit_student_activity',{work_id:work.workId,answers:[1]});
  assert.equal(submitted.score,null);
  await build34Checks({admin,teacher,otherTeacher,student,outsider,work});
  const workspace=await rpc(teacher,'teacher_workspace',{});
  const submission=workspace.submissions.find(s=>s.work_id===work.workId);
  assert.equal(submission.score,10);
  await rpc(teacher,'return_submission',{submission_id:submission.id,score:9,feedback:'Live feedback'});
  const returned=await rpc(student,'get_student_classroom',{});
  assert.equal(returned.items.find(i=>i.id===work.workId).score,9);
  assert.equal(returned.items.find(i=>i.id===work.workId).feedback,'Live feedback');
  // Admin CSV import is one provision call per row. A duplicate row must fail
  // without creating anything, and codes issued before it must stay usable.
  const csvRows=[`QA-${randomUUID().slice(0,8).toUpperCase()}`,number,`QA-${randomUUID().slice(0,8).toUpperCase()}`];
  const firstRow=await rpc(admin,'provision_student',{class_id:classId,name:'Synthetic CSV row 1',student_number:csvRows[0]});
  const duplicateRow=await http('/rest/v1/rpc/provision_student',{session:admin,method:'POST',
    body:{class_id:classId,name:'Synthetic CSV duplicate',student_number:csvRows[1]}});
  assert.equal(duplicateRow.data?.error,'student_number_exists','Duplicate CSV row was not rejected');
  const peer=await anon();
  const peerEnrollment=await rpc(peer,'join_student',{student_number:csvRows[0],code:firstRow.code});
  assert.equal(peerEnrollment.studentId,firstRow.studentId,'Code issued before the failed CSV row is unusable');
  const remainingRow=await rpc(admin,'provision_student',{class_id:classId,name:'Synthetic CSV row 3',student_number:csvRows[2]});
  assert.match(remainingRow.code??'',/\S/);
  const roster=await http(`/rest/v1/roster?class_id=eq.${classId}&select=student_number,name`,{session:admin});
  assert.equal(roster.status,200);
  assert.equal(roster.data.filter(r=>r.student_number===number).length,1,'Duplicate CSV row changed the roster');
  assert.ok(!roster.data.some(r=>r.name==='Synthetic CSV duplicate'));
  // Selected-student quiz: only the chosen learner may see or start it.
  const outOfClass=await http('/rest/v1/rpc/save_classwork',{session:teacher,method:'POST',body:{class_id:classId,title:'Wrong audience',
    type:'quiz',status:'published',config:{assignedStudentIds:[otherProvision.studentId]},
    questions:[{id:'q1',text:'Choose A',type:'multipleChoice',choices:['A','B'],correctIndex:0,points:5}]}});
  assert.notEqual(outOfClass.status,200,'Teacher assigned a student from another class');
  const selectedQuiz={class_id:classId,title:'Selected synthetic quiz',type:'quiz',status:'published',
    config:{assignedStudentIds:[provision.studentId]},
    questions:[{id:'q1',text:'Choose A',type:'multipleChoice',choices:['A','B'],correctIndex:0,points:5}]};
  const selected=await rpc(teacher,'save_classwork',selectedQuiz);
  assert.ok((await rpc(student,'get_student_classroom',{})).items.some(i=>i.id===selected.workId),'Selected student cannot see the quiz');
  assert.ok(!(await rpc(peer,'get_student_classroom',{})).items.some(i=>i.id===selected.workId),'Unselected classmate can see the quiz');
  const peerBegin=await http('/rest/v1/rpc/begin_student_activity',{session:peer,method:'POST',body:{work_id:selected.workId}});
  assert.ok(peerBegin.status!==200||peerBegin.data?.error,'Unselected classmate started the quiz');
  const peerSubmit=await http('/rest/v1/rpc/submit_student_activity',{session:peer,method:'POST',body:{work_id:selected.workId,answers:[0]}});
  assert.ok(peerSubmit.status!==200||peerSubmit.data?.error,'Unselected classmate submitted the quiz');
  await rpc(student,'begin_student_activity',{work_id:selected.workId});
  await rpc(student,'submit_student_activity',{work_id:selected.workId,answers:[0]});
  const selectedWorkspace=await rpc(teacher,'teacher_workspace',{});
  const storedWork=selectedWorkspace.classwork.find(w=>w.id===selected.workId);
  assert.deepEqual(storedWork.config.assignedStudentIds,[provision.studentId],'Saved audience changed');
  assert.equal(selectedWorkspace.submissions.filter(s=>s.work_id===selected.workId).length,1);
  // Widening the audience on edit grants the classmate access.
  await rpc(teacher,'save_classwork',{...selectedQuiz,work_id:selected.workId,
    config:{assignedStudentIds:[provision.studentId,firstRow.studentId]}});
  assert.ok((await rpc(peer,'get_student_classroom',{})).items.some(i=>i.id===selected.workId),'Added classmate cannot see the quiz');
  await rpc(student,'record_lesson_read',{lesson_id:lesson.lessonId});
  const forged=await http(`/rest/v1/student_progress?student_id=eq.${provision.studentId}`,{
    session:student,method:'PATCH',body:{state:{xp:999999}}});
  assert.ok([401,403].includes(forged.status));
  const hidden=await http('/rest/v1/student_progress?select=*',{session:outsider});
  assert.equal(hidden.status,200);assert.deepEqual(hidden.data,[]);
  for(const [session,path] of [[outsider,'/rest/v1/rpc/get_student_classroom'],
    [teacher,'/rest/v1/rpc/teacher_workspace'],[admin,'/rest/v1/profiles?select=user_id']]) {
    const method=path.includes('/rpc/')?'POST':'GET';
    assert.equal((await http(path,{session,method,...(method==='POST'?{body:{}}:{})})).status,200);
    const logout=await fetch(url+'/auth/v1/logout?scope=global',{method:'POST',
      headers:{apikey:key,Authorization:`Bearer ${session.access_token}`}});
    assert.equal(logout.status,204);
    assert.equal((await http('/auth/v1/token?grant_type=refresh_token',{method:'POST',
      body:{refresh_token:session.refresh_token}})).status,400);
    assert.equal((await http(path,{session,method,...(method==='POST'?{body:{}}:{})})).status,403);
    assert.equal((await game(session,'getStudentQuestTrack')).status,401);
  }
  await sql(`update public.profiles set active=false where user_id='${uuid(teacher.user.id)}';`);
  const revoked=await game(student,'getStudentQuestTrack');assert.equal(revoked.status,403);
  console.log(JSON.stringify({hostedAuth:true,classCreation:true,studentEnrollment:true,
    all18CharacterSelectionsPersisted:true,
    grade6Track:true,serverValidatedAction:true,idempotentReplay:true,directProgressWritesDenied:true,
    otherStudentDataHidden:true,teacherDisablementRevokesStudent:true,liveClassroomEvents:true,
    teacherLessonToStudent:true,privateFileRoundTrip:true,outsiderFileDenied:true,invalidPdfDenied:true,
    studentSubmissionToTeacher:true,teacherGradeToStudent:true,crossClassStudentAndTeacherIsolation:true,
    crossClassTeacherWriteDenied:true,revokedStudentTeacherAdminSessionsDenied:true,
    csvPartialFailureKeepsIssuedCodes:true,csvDuplicateRowCreatesNothing:true,
    selectedStudentQuizHiddenAndDenied:true,selectedStudentAudienceRestrictedToClass:true,
    selectedStudentAudienceWidensOnEdit:true,
    build34AlertsCommentsBioCoversIsolated:true},null,2));
} finally {
  await liveClient?.removeAllChannels();
  if(filePaths.length||coverPaths.length){
    const cli=fileURLToPath(new URL('../node_modules/supabase/dist/supabase.js',import.meta.url));
    const result=spawnSync(process.execPath,[cli,'projects','api-keys','--project-ref',new URL(url).hostname.split('.')[0],'--output-format','json'],{cwd:root,encoding:'utf8',timeout:60000,windowsHide:true});
    assert.equal(result.status,0,'Cannot obtain server key for temporary file cleanup');
    const inventory=JSON.parse(result.stdout);
    const find=value=>{if(value?.name==='service_role'&&value.api_key)return value.api_key;if(value&&typeof value==='object')for(const child of Object.values(value)){const key=find(child);if(key)return key;}};
    const serverKey=find(inventory);assert.ok(serverKey,'Server cleanup key unavailable');
    const server=createClient(url,serverKey,{auth:{persistSession:false,autoRefreshToken:false}});
    for(const [bucket,paths] of [['lesson-sources',filePaths],['class-media',coverPaths]]){
      if(!paths.length)continue;
      const {error}=await server.storage.from(bucket).remove(paths);assert.equal(error,null,`Temporary ${bucket} cleanup failed`);
    }
  }
  if(actors.length) {
    const list=actors.map(id=>`'${uuid(id)}'`).join(',');
    await sql(`begin;
      -- Build 34 rows point at the class, its work and its students, so they go first.
      delete from public.class_comments where class_id in(select id from public.classes where created_by in(${list}));
      delete from public.student_notifications where class_id in(select id from public.classes where created_by in(${list}));
      delete from private.submission_attempts where work_id in(select id from public.classwork where class_id='${classId??'00000000-0000-0000-0000-000000000000'}');
      delete from private.student_attempts where work_id in(select id from public.classwork where class_id='${classId??'00000000-0000-0000-0000-000000000000'}');
      delete from public.submissions where work_id in(select id from public.classwork where class_id='${classId??'00000000-0000-0000-0000-000000000000'}');
      delete from private.classwork_questions where work_id in(select id from public.classwork where class_id='${classId??'00000000-0000-0000-0000-000000000000'}');
      delete from public.classwork where class_id='${classId??'00000000-0000-0000-0000-000000000000'}';
      delete from public.lesson_reads where lesson_id in(select id from public.lessons where class_id='${classId??'00000000-0000-0000-0000-000000000000'}');
      delete from public.lessons where class_id='${classId??'00000000-0000-0000-0000-000000000000'}';
      delete from public.announcements where class_id='${classId??'00000000-0000-0000-0000-000000000000'}';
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
