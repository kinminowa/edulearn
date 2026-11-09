import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';
import {webcrypto} from 'node:crypto';
import {transform} from 'esbuild';

const admin='11111111-1111-4111-8111-111111111111';
const target='22222222-2222-4222-8222-222222222222';
async function harness(name,{authorized=true,uploadFails=false,publishFails=false}={}) {
  let serve;const writes=[];
  const client={
    auth:{getUser:async()=>({data:{user:{id:admin,app_metadata:{role:authorized?'admin':'student'}}},error:null}),
      admin:{updateUserById:async(...args)=>{writes.push({authUpdate:args});return {error:null};}}},
    from:table=>{let id;const filters={};let deleting=false;
      const query={select:()=>query,delete:()=>{deleting=true;return query;},
        eq:(key,value)=>{if(key==='user_id')id=value;filters[key]=value;return query;},
        is:(key,value)=>{filters[key]=value;return query;},
        then:(resolve,reject)=>{if(deleting)writes.push({deleted:table,filters});return Promise.resolve({error:null}).then(resolve,reject);},
        maybeSingle:async()=>({data:{user_id:id,role:id===admin?'admin':'teacher',active:true,email:'synthetic@example.invalid'}})};return query;},
    rpc:async(name,args)=>{writes.push({name,args});
      if(publishFails&&args?.publish===true)return {data:null,error:{code:'42501'}};
      return {data:name==='get_lesson_for_read'?{body:'Synthetic lesson',contentType:'text/plain'}:
      {lessonId:target,storagePath:'synthetic/source'},error:null};},
    storage:{from:()=>({upload:async()=>(uploadFails?{error:{message:'synthetic outage'}}:{error:null}),
      remove:async paths=>{writes.push({removed:paths});return {error:null};}})},
  };
  const source=(await readFile(new URL('../functions/'+name+'/index.ts',import.meta.url),'utf8')).replace(/^import .*;\r?\n/gm,'');
  const {code}=await transform(source,{loader:'ts',target:'es2022'});
  vm.runInNewContext(code,{Response,TextEncoder,TextDecoder,Uint8Array,crypto:webcrypto,atob,btoa,console,
    Deno:{env:{get:()=> 'synthetic'},serve:fn=>serve=fn},createClient:()=>client});
  return {writes,request:(body,{raw=false,bearer=true,method='POST'}={})=>serve(new Request('https://synthetic.invalid/'+name,{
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
      const h=await harness('staff-admin'),r=await h.request(action==='setTeacherStatus'?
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
