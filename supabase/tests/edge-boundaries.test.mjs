import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';
import {webcrypto} from 'node:crypto';
import {deflateSync} from 'node:zlib';
import {transform} from 'esbuild';

const admin='11111111-1111-4111-8111-111111111111';
const target='22222222-2222-4222-8222-222222222222';
// A stateful stand-in for the Supabase client: profile `active` flags, Auth bans and email
// requests change as the handler calls it, so tests can check the resulting state.
async function harness(name,{authorized=true,uploadFails=false,publishFails=false,targetActive=true,targetBanned=false,
  banFailures=0,profileFails=false,emailFails=false}={}) {
  let serve;const writes=[];
  const state={active:{[admin]:true,[target]:targetActive},banned:{[admin]:false,[target]:targetBanned},banFailures,emails:[]};
  const profile=id=>id in state.active?{user_id:id,role:id===admin?'admin':'teacher',active:state.active[id],email:'synthetic@example.invalid'}:null;
  const client={
    auth:{getUser:async()=>({data:{user:{id:admin,app_metadata:{role:authorized?'admin':'student'}}},error:null}),
      resetPasswordForEmail:async(email,options)=>{writes.push({email,redirectTo:options?.redirectTo});
        if(emailFails)return {error:{message:'synthetic mail outage'}};state.emails.push(email);return {error:null};},
      admin:{
        updateUserById:async(uid,attributes)=>{writes.push({authUpdate:[uid,attributes]});
          if(state.banFailures>0){state.banFailures--;return {error:{message:'synthetic auth outage'}};}
          state.banned[uid]=attributes.ban_duration!=='none';return {error:null};},
        getUserById:async uid=>({data:{user:{id:uid,banned_until:state.banned[uid]?'2999-01-01T00:00:00Z':null}},error:null}),
        createUser:async()=>{writes.push({createUser:true});return {data:{user:{id:target}},error:null};},
        deleteUser:async uid=>{writes.push({deleteUser:uid});return {error:null};}}},
    from:table=>{let id;const filters={};let deleting=false;
      const query={select:()=>query,delete:()=>{deleting=true;return query;},
        eq:(key,value)=>{if(key==='user_id'||key==='email')id=key==='email'?target:value;filters[key]=value;return query;},
        is:(key,value)=>{filters[key]=value;return query;},
        then:(resolve,reject)=>{if(deleting)writes.push({deleted:table,filters});return Promise.resolve({error:null}).then(resolve,reject);},
        maybeSingle:async()=>({data:profile(id)})};return query;},
    rpc:async(name,args)=>{writes.push({name,args});
      if(publishFails&&args?.publish===true)return {data:null,error:{code:'42501'}};
      if(name==='server_set_teacher_status'){if(profileFails)return {data:null,error:{code:'XX000'}};state.active[args.target_user]=!args.disabled;return {data:{},error:null};}
      return {data:name==='get_lesson_for_read'?{body:'Synthetic lesson',contentType:'text/plain'}:
      {lessonId:target,storagePath:'synthetic/source'},error:null};},
    storage:{from:()=>({upload:async()=>(uploadFails?{error:{message:'synthetic outage'}}:{error:null}),
      remove:async paths=>{writes.push({removed:paths});return {error:null};}})},
  };
  const source=(await readFile(new URL('../functions/'+name+'/index.ts',import.meta.url),'utf8')).replace(/^import .*;\r?\n/gm,'');
  const {code}=await transform(source,{loader:'ts',target:'es2022'});
  vm.runInNewContext(code,{Response,TextEncoder,TextDecoder,Uint8Array,Blob,DecompressionStream,String,crypto:webcrypto,atob,btoa,console,
    setTimeout:fn=>setTimeout(fn,0),Deno:{env:{get:()=> 'synthetic'},serve:fn=>serve=fn},createClient:()=>client});
  return {writes,state,request:(body,{raw=false,bearer=true,method='POST'}={})=>serve(new Request('https://synthetic.invalid/'+name,{
    method,headers:{...(bearer?{authorization:'Bearer synthetic'}:{}),'content-type':'application/json'},
    ...(['GET','OPTIONS'].includes(method)?{}:{body:raw?body:JSON.stringify(body)}),
  }))};
}
for(const name of ['staff-admin','lesson-api']) {
  for(const [label,body,raw] of [['null',null,false],['array',[],false],['boolean',true,false],['malformed JSON','{',true]]) {
    test(name+' rejects '+label+' before privileged writes',async()=>{
      const h=await harness(name),r=await h.request(body,{raw});
      assert.equal(r.status,400);assert.equal(h.writes.length,0);
    });
  }
  test(name+' rejects unauthenticated and unsupported-method requests',async()=>{
    const h=await harness(name);
    assert.equal((await h.request(null,{bearer:false})).status,401);
    assert.equal((await h.request(null,{method:'GET'})).status,405);
    assert.equal((await h.request(null,{method:'OPTIONS',bearer:false})).status,204);
    assert.equal(h.writes.length,0);
  });
}
for(const value of [undefined,null,'true',0,1]) {
  for(const action of ['setTeacherStatus','setAdminRole']) {
    test(action+' rejects nonboolean '+String(value)+' without changing an account',async()=>{
      const h=await harness('staff-admin'),r=await h.request(action==='setTeacherStatus'?
        {action,uid:target,disabled:value}:{action,email:'synthetic@example.invalid',admin:value});
      assert.equal(r.status,400);assert.equal(h.writes.length,0);
    });
  }
}
for(const value of [false,true]) {
  for(const action of ['setTeacherStatus','setAdminRole']) {
    test(action+' preserves explicit boolean '+value,async()=>{
      const h=await harness('staff-admin',{targetActive:!(action==='setTeacherStatus'&&value===false),targetBanned:action==='setTeacherStatus'&&value===false}),
        r=await h.request(action==='setTeacherStatus'?
        {action,uid:target,disabled:value}:{action,email:'synthetic@example.invalid',admin:value});
      assert.equal(r.status,200);
      const call=h.writes.find(w=>w.name);
      assert.equal(call.args[action==='setTeacherStatus'?'disabled':'make_admin'],value);
    });
  }
}
test('nonadministrator cannot change staff regardless of body',async()=>{
  const h=await harness('staff-admin',{authorized:false});
  assert.equal((await h.request({action:'setTeacherStatus',uid:target,disabled:false})).status,403);
  assert.equal(h.writes.length,0);
});

// ---- F-01: teacher disable/enable stays consistent when one step fails -----------------------
const setStatus=disabled=>({action:'setTeacherStatus',uid:target,disabled});
test('disable survives transient sign-in failures and verifies both layers',async()=>{
  const h=await harness('staff-admin',{banFailures:2}),r=await h.request(setStatus(true)),body=await r.json();
  assert.equal(r.status,200);assert.equal(body.verified,true);
  assert.equal(h.state.active[target],false);assert.equal(h.state.banned[target],true);
  assert.equal(h.writes.filter(w=>w.authUpdate).length,3,'two failures then success');
});
test('disable blocks classroom access first, even when the sign-in block keeps failing',async()=>{
  const h=await harness('staff-admin',{banFailures:99}),r=await h.request(setStatus(true)),body=await r.json();
  assert.equal(r.status,503);assert.equal(body.accessBlocked,true);assert.equal(body.signInBlocked,false);
  assert.equal(h.state.active[target],false,'the authoritative server-side lockout is in place');
  const order=h.writes.map(w=>w.name??(w.authUpdate?'auth':null)).filter(Boolean);
  assert.equal(order[0],'server_set_teacher_status','profile is updated before the Auth call');
});
test('a repeated disable converges after the sign-in block recovers',async()=>{
  const h=await harness('staff-admin',{banFailures:3});
  assert.equal((await h.request(setStatus(true))).status,503);
  const retry=await h.request(setStatus(true));
  assert.equal(retry.status,200);assert.equal(h.state.active[target],false);assert.equal(h.state.banned[target],true);
});
test('enable leaves the teacher fully disabled when lifting the sign-in block fails',async()=>{
  const h=await harness('staff-admin',{targetActive:false,targetBanned:true,banFailures:99}),r=await h.request(setStatus(false));
  assert.equal(r.status,503);
  assert.equal(h.writes.some(w=>w.name==='server_set_teacher_status'),false,'profile is not touched');
  assert.equal(h.state.active[target],false);assert.equal(h.state.banned[target],true);
});
test('enable restores the sign-in block when the profile update fails',async()=>{
  const h=await harness('staff-admin',{targetActive:false,targetBanned:true,profileFails:true}),r=await h.request(setStatus(false));
  assert.equal(r.status,403);
  assert.equal(h.state.active[target],false);assert.equal(h.state.banned[target],true,'both layers agree: still disabled');
});
test('enable succeeds and verifies both layers',async()=>{
  const h=await harness('staff-admin',{targetActive:false,targetBanned:true}),r=await h.request(setStatus(false)),body=await r.json();
  assert.equal(r.status,200);assert.equal(body.verified,true);
  assert.equal(h.state.active[target],true);assert.equal(h.state.banned[target],false);
});

// ---- F-12: password links go straight to the teacher, never to the administrator ------------
test('a new teacher account emails the link to the teacher and returns no link',async()=>{
  const h=await harness('staff-admin'),r=await h.request({action:'createTeacherAccount',displayName:'Synthetic Teacher',email:'Teacher@Example.invalid'});
  const body=await r.json();
  assert.equal(r.status,200);assert.equal(body.emailed,true);
  assert.equal('resetLink' in body,false);assert.equal(JSON.stringify(body).includes('http'),false,'no URL in the response');
  assert.deepEqual([...h.state.emails],['teacher@example.invalid']);
  assert.equal(h.writes.find(w=>w.email).redirectTo,'synthetic','redirects to the configured teacher portal');
});
for(const action of ['teacherPasswordLink','emailTeacherPasswordLink']) {
  test(action+' emails the teacher and returns no link',async()=>{
    const h=await harness('staff-admin'),r=await h.request({action,uid:target}),body=await r.json();
    assert.equal(r.status,200);assert.deepEqual(body,{emailed:true});
    assert.deepEqual([...h.state.emails],['synthetic@example.invalid']);
  });
}
test('a failed password email is reported, with no link fallback',async()=>{
  const h=await harness('staff-admin',{emailFails:true}),r=await h.request({action:'emailTeacherPasswordLink',uid:target}),body=await r.json();
  assert.equal(r.status,503);assert.equal('resetLink' in body,false);assert.match(body.message,/password email/);
});
test('an account created while email is down says so and keeps the account',async()=>{
  const h=await harness('staff-admin',{emailFails:true}),r=await h.request({action:'createTeacherAccount',displayName:'Synthetic',email:'t@example.invalid'});
  const body=await r.json();
  assert.equal(r.status,202);assert.equal(body.emailed,false);assert.equal(h.writes.some(w=>w.deleteUser),false);
});
test('a disabled teacher is not sent a password link',async()=>{
  const h=await harness('staff-admin',{targetActive:false}),r=await h.request({action:'emailTeacherPasswordLink',uid:target});
  assert.equal(r.status,400);assert.equal(h.state.emails.length,0);
});
test('a malformed teacher id is refused before any lookup',async()=>{
  const h=await harness('staff-admin'),r=await h.request({action:'emailTeacherPasswordLink',uid:'not-a-uuid'});
  assert.equal(r.status,404);assert.equal(h.state.emails.length,0);
});

// ---- Lesson files ---------------------------------------------------------------------------
test('valid lesson read and upload retain the authorized success path',async()=>{
  const h=await harness('lesson-api');
  assert.equal((await h.request({action:'read',lessonId:target})).status,200);
  assert.equal((await h.request({action:'upload',classId:target,title:'Synthetic',contentType:'text/plain',base64:btoa('lesson')})).status,200);
  assert.equal(h.writes.some(w=>w.deleted),false,'a successful upload keeps its lesson');
});
const upload={action:'upload',classId:target,title:'Synthetic',contentType:'text/plain',base64:btoa('lesson')};
const draftDeletion=h=>h.writes.find(w=>w.deleted==='lessons');
test('a failed file upload removes only its own unverified draft',async()=>{
  const h=await harness('lesson-api',{uploadFails:true}),r=await h.request(upload);
  assert.equal(r.status,503);
  assert.deepEqual(draftDeletion(h)?.filters,{id:target,status:'draft',file_verified_at:null});
  assert.equal(h.writes.some(w=>w.args?.publish===true),false,'nothing is published after a failed upload');
});
test('a failed publish removes the stored file and its draft',async()=>{
  const h=await harness('lesson-api',{publishFails:true}),r=await h.request(upload);
  assert.equal(r.status,403);
  assert.deepEqual([...(h.writes.find(w=>w.removed)?.removed??[])],['synthetic/source']);
  assert.deepEqual(draftDeletion(h)?.filters,{id:target,status:'draft',file_verified_at:null});
});

// ---- F-04: upload scan before any draft exists ---------------------------------------------
const pdf=(...parts)=>Buffer.concat([Buffer.from('%PDF-1.4\n'),...parts.map(p=>Buffer.isBuffer(p)?p:Buffer.from(p,'latin1')),Buffer.from('\ntrailer<</Root 1 0 R>>\n%%EOF\n')]);
const catalog=(extra='')=>`1 0 obj<</Type/Catalog/Pages 2 0 R${extra}>>endobj\n2 0 obj<</Type/Pages/Kids[]/Count 0>>endobj\n`;
const flate=(dict,content)=>{const data=deflateSync(Buffer.from(content,'latin1'));
  return Buffer.concat([Buffer.from(`3 0 obj<<${dict}/Filter/FlateDecode/Length ${data.length}>>stream\n`,'latin1'),data,Buffer.from('\nendstream endobj\n')]);};
const fixtures={
  clean:pdf(catalog()),
  cleanCompressedText:pdf(catalog(),flate('','BT /F1 12 Tf (Learn JS basics: Ang Pilipinas) Tj ET')),
  jsonNameIsFine:pdf(catalog('/JSON true')),
  javascript:pdf(catalog('/OpenAction<</S/JavaScript/JS(app.alert(1))>>')),
  hexEscaped:pdf(catalog('/OpenAction<</S/J#61vaScript/J#53(app.alert(1))>>')),
  hiddenInObjectStream:pdf(catalog(),flate('/Type/ObjStm/N 1/First 4','4 0 <</S/JavaScript/JS(app.alert(1))>>')),
  // Indirect /Length (common in real files): the scanner must trim the EOL before `endstream`.
  hiddenWithIndirectLength:pdf(catalog(),Buffer.concat([Buffer.from('3 0 obj<</Type/ObjStm/N 1/First 4/Filter/FlateDecode/Length 7 0 R>>stream\r\n','latin1'),
    deflateSync(Buffer.from('4 0 <</S/Launch/F(cmd.exe)>>','latin1')),Buffer.from('\r\nendstream endobj\n7 0 obj 40 endobj\n')])),
  embeddedFile:pdf(catalog('/Names<</EmbeddedFiles 4 0 R>>')),
  launch:pdf(catalog('/OpenAction<</S/Launch/F(cmd.exe)>>')),
  automaticAction:pdf(catalog('/AA<</O 5 0 R>>')),
  encrypted:Buffer.concat([pdf(catalog()).subarray(0,-6),Buffer.from('trailer<</Encrypt 6 0 R>>\n%%EOF\n')]),
};
const send=(h,buf,contentType='application/pdf')=>h.request({action:'upload',classId:target,title:'Synthetic',contentType,base64:buf.toString('base64')});
for(const name of ['clean','cleanCompressedText','jsonNameIsFine']) {
  test(`scan accepts a ${name} PDF`,async()=>{
    const h=await harness('lesson-api'),r=await send(h,fixtures[name]);
    assert.equal(r.status,200,JSON.stringify(await r.clone().json()));
  });
}
for(const [name,reason] of [['javascript','active_content'],['hexEscaped','active_content'],['hiddenInObjectStream','active_content'],['hiddenWithIndirectLength','active_content'],
  ['embeddedFile','active_content'],['launch','active_content'],['automaticAction','active_content'],['encrypted','encrypted_pdf']]) {
  test(`scan refuses a ${name} PDF before creating a draft`,async()=>{
    const h=await harness('lesson-api'),r=await send(h,fixtures[name]),body=await r.json();
    assert.equal(r.status,400);assert.deepEqual({...body},{error:'unsafe_file',reason});
    assert.equal(h.writes.length,0,'no draft, upload or cleanup happens for a refused file');
  });
}
test('scan refuses text with hidden control characters and accepts ordinary text',async()=>{
  const h=await harness('lesson-api');
  const bad=await send(h,Buffer.from('Aralin 1\u0000\u001b[2J','utf8'),'text/plain');
  assert.equal(bad.status,400);assert.deepEqual({...await bad.json()},{error:'unsafe_file',reason:'control_characters'});
  assert.equal(h.writes.length,0);
  const ok=await send(h,Buffer.from('Aralin 1\tAng Pilipinas\r\nay kapuluan.\n','utf8'),'text/plain');
  assert.equal(ok.status,200);
});
