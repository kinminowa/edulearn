import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';
import {transform} from 'esbuild';

const me='11111111-1111-4111-8111-111111111111', cls='33333333-3333-4333-8333-333333333333';
const png=(w,h)=>{const b=Buffer.alloc(33);Buffer.from([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a]).copy(b,0);b.writeUInt32BE(13,8);b.write('IHDR',12,'latin1');b.writeUInt32BE(w,16);b.writeUInt32BE(h,20);return b;};
const jpeg=(w,h)=>Buffer.from([0xff,0xd8,0xff,0xe0,0,16,...Buffer.from('JFIF\0'),1,1,0,0,1,0,1,0,0,0xff,0xc0,0,17,8,h>>8,h&255,w>>8,w&255,3,1,0x22,0,2,0x11,1,3,0x11,1,0xff,0xd9]);
const webp=(w,h)=>{const b=Buffer.alloc(30);b.write('RIFF',0,'latin1');b.writeUInt32LE(22,4);b.write('WEBP',8,'latin1');b.write('VP8X',12,'latin1');b.writeUIntLE(w-1,24,3);b.writeUIntLE(h-1,27,3);return b;};
const b64=b=>Buffer.from(b).toString('base64');
async function harness({rpcError=null,previous=null,uploadFails=false}={}){
  let serve;const log=[];
  const client={auth:{getUser:async()=>({data:{user:{id:me}},error:null})},
    rpc:async(name,args)=>{log.push({rpc:name,args:JSON.parse(JSON.stringify(args))});return rpcError?{data:null,error:rpcError}:{data:{previous},error:null};},
    storage:{from:bucket=>({upload:async(path,bytes,o)=>{log.push({upload:bucket,path,type:o.contentType,size:bytes.length});return {error:uploadFails?{message:'x'}:null};},
      remove:async paths=>{log.push({remove:bucket,paths:[...paths]});return {error:null};}})}};
  const source=(await readFile(new URL('../functions/media-api/index.ts',import.meta.url),'utf8')).replace(/^import .*;\r?\n/gm,'');
  const {code}=await transform(source,{loader:'ts',target:'es2022'});
  vm.runInNewContext(code,{Response,Uint8Array,String,JSON,Math,Date,atob,Deno:{env:{get:()=>'synthetic'},serve:fn=>serve=fn},createClient:()=>client});
  const call=async(body,{bearer=true}={})=>{const r=await serve(new Request('https://x.invalid/media-api',{method:'POST',
    headers:bearer?{authorization:'Bearer t'}:{},body:JSON.stringify(body)}));return {status:r.status,body:await r.json()};};
  return {log,call};
}

test('media-api accepts real JPEG, PNG and WebP images and stores them under the caller',async()=>{
  for(const [bytes,type,ext] of [[jpeg(640,480),'image/jpeg','jpg'],[png(256,256),'image/png','png'],[webp(800,600),'image/webp','webp']]){
    const h=await harness();const r=await h.call({action:'setStaffPhoto',base64:b64(bytes),contentType:type});
    assert.equal(r.status,200,JSON.stringify(r.body));
    assert.match(r.body.photoPath,new RegExp(`^${me}/photo-[0-9]+[.]${ext}$`));
    assert.equal(h.log[0].upload,'staff-media');assert.equal(h.log[0].type,type);
    assert.deepEqual(h.log[1],{rpc:'server_set_staff_photo',args:{actor:me,path:r.body.photoPath}});
  }
});

test('media-api rejects disguised, oversized, tiny and huge-dimension files before storing anything',async()=>{
  const cases=[
    [{base64:b64(Buffer.from('<script>alert(1)</script>'.repeat(4))),contentType:'image/png'},'type'],
    [{base64:b64(Buffer.concat([Buffer.from('%PDF-1.7\n'),Buffer.alloc(64)])),contentType:'image/jpeg'},'type'],
    [{base64:b64(png(256,256)),contentType:'image/jpeg'},'mismatch'],
    [{base64:b64(png(20000,20000)),contentType:'image/png'},'dimensions'],
    [{base64:b64(jpeg(8,8)),contentType:'image/jpeg'},'dimensions'],
    [{base64:b64(Buffer.concat([png(256,256),Buffer.alloc(2*1024*1024)])),contentType:'image/png'},'size'],
    [{base64:'',contentType:'image/png'},'size'],
  ];
  for(const [body,reason] of cases){
    const h=await harness();const r=await h.call({action:'setStaffPhoto',...body});
    assert.equal(r.status,400);assert.deepEqual(r.body,{error:'invalid_image',reason});assert.equal(h.log.length,0,reason);
  }
});

test('media-api: a teacher who may not manage the class gets 403 and the upload is removed',async()=>{
  const h=await harness({rpcError:{code:'42501'}});
  const r=await h.call({action:'setClassCover',classId:cls,base64:b64(png(1200,400)),contentType:'image/png'});
  assert.equal(r.status,403);
  const up=h.log.find(e=>e.upload);assert.equal(up.upload,'class-media');assert.match(up.path,new RegExp(`^${cls}/cover-`));
  assert.deepEqual(h.log.at(-1),{remove:'class-media',paths:[up.path]});
});

test('media-api replaces and removes: the previous file is deleted, removal stores nothing',async()=>{
  const old=`${cls}/cover-1.jpg`;
  const h=await harness({previous:old});
  const r=await h.call({action:'setClassCover',classId:cls,base64:b64(webp(1200,400)),contentType:'image/webp'});
  assert.equal(r.status,200);assert.deepEqual(h.log.at(-1),{remove:'class-media',paths:[old]});
  const g=await harness({previous:`${me}/photo-1.png`});const removed=await g.call({action:'removeStaffPhoto'});
  assert.deepEqual(removed.body,{photoPath:null});assert.ok(!g.log.some(e=>e.upload));
  assert.deepEqual(g.log[0],{rpc:'server_set_staff_photo',args:{actor:me,path:null}});
});

test('media-api requires sign-in, a known action and a valid class id',async()=>{
  const h=await harness();
  assert.equal((await h.call({action:'setStaffPhoto'},{bearer:false})).status,401);
  assert.equal((await h.call({action:'deleteEverything'})).status,400);
  assert.equal((await h.call({action:'removeClassCover',classId:'../x'})).status,400);
  assert.equal(h.log.length,0);
});
