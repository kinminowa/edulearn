import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';
import {webcrypto} from 'node:crypto';
import {transform} from 'esbuild';
import * as engine from '../functions/_shared/engine.mjs';

async function handlerFor(context,{failures=[]}={}) {
  let handler;
  const calls=[];
  const source=(await readFile(new URL('../functions/student-api/index.ts',import.meta.url),'utf8'))
    .replace(/^import .*;\r?\n/gm,'');
  const {code}=await transform(source,{loader:'ts',target:'es2022'});
  vm.runInNewContext(code,{
    ...engine,Response,TextEncoder,Uint8Array,crypto:webcrypto,console,setTimeout,
    Deno:{env:{get:()=> 'synthetic'},serve:fn=>{handler=fn;}},
    createClient:()=>({auth:{getUser:async()=>({data:{user:{id:'synthetic-student'}},error:null})},
      rpc:async(name,args)=>{calls.push({name,args});if(failures.length)return {data:null,error:failures.shift()};return {data:name==='server_game_context'?context:{state:args.state},error:null};}}),
  });
  return {calls,request:body=>handler(new Request('https://synthetic.invalid/student-api',{
    method:'POST',headers:{authorization:'Bearer synthetic','content-type':'application/json'},body:JSON.stringify(body),
  }))};
}
for(const grade of [4,5]){
 test(`Grade ${grade}: Edge handler selects all 120 grade-specific days from enrollment and keeps character identity`,async()=>{
  const catalog=engine.catalogForGrade(grade),runtime=engine.createEngine(catalog),state=runtime.initial('Grade test');
  state.journey.completed=runtime.days.map(d=>d.id); // every hero unlocked (ST-08 server-side unlock rules)
  const context={catalog,state,gradeLevel:grade,revision:1,gates:{}};
  const h=await handlerFor(context),result=await h.request({action:'getStudentQuestTrack'});
  assert.equal(result.status,200);const body=await result.json();
  assert.equal(body.curriculum.gradeLevel,grade);assert.equal(body.curriculum.markahan.venues.flatMap(v=>v.days).length,120);
  assert.equal(body.state.trackId,catalog.trackId);
  const foreign=engine.catalogForGrade(grade===4?5:4).markahan.venues[0].days[0].id;
  const denied=await h.request({action:'studentAction',data:{actionId:'foreign-grade',action:'selectDay',payload:{id:foreign,_trackId:catalog.trackId}}});
  assert.equal(denied.status,400);
  for(const id of ['rizal','gabriela','andres','melchora','emilio_jacinto','emilio_aguinaldo','apolinario_mabini','antonio_luna','gregorio_del_pilar','manuel_quezon','sergio_osmena','josefa_llanes_escoda','jose_abad_santos','manuel_roxas','elpidio_quirino','ramon_magsaysay','carlos_garcia','diosdado_macapagal']){
   const chosen=await h.request({action:'studentAction',data:{actionId:'grade-'+grade+'-'+id,action:'chooseCharacter',payload:{id,_trackId:catalog.trackId}}});
   assert.equal(chosen.status,200);assert.equal((await chosen.json()).state.characterId,id);
  }
 });
}
// ---- F-09: the ~645 KB catalog is written only when it changes --------------------------------
test('a first quest-track read for a new student stores the grade catalog',async()=>{
  const h=await handlerFor({catalog:null,state:null,gradeLevel:6,revision:0,gates:{},name:'Synthetic'});
  const r=await h.request({action:'getStudentQuestTrack'});
  assert.equal(r.status,200);
  const commit=h.calls.find(c=>c.name==='server_commit_game');
  assert.ok(commit,'a new student is saved');assert.equal(commit.args.catalog.gradeLevel,6);
  assert.equal(commit.args.state.name,'Synthetic');
});
test('an unchanged quest-track read returns the same data without writing',async()=>{
  const f=fixture(false),h=await handlerFor(f.context),r=await h.request({action:'getStudentQuestTrack'});
  assert.equal(r.status,200);
  assert.equal(h.calls.some(c=>c.name==='server_commit_game'),false,'no write for a pure read');
  const body=await r.json();
  assert.equal(body.curriculum.gradeLevel,6);assert.deepEqual(body.state,JSON.parse(JSON.stringify(f.state)));
  assert.ok(body.summary,'summary is still returned');
});
test('a game action sends no catalog when the catalog is unchanged',async()=>{
  const f=fixture(false),h=await handlerFor(f.context);
  const r=await h.request({action:'studentAction',data:{actionId:'pick-1',action:'chooseCharacter',payload:{id:'andres',_trackId:f.catalog.trackId}}});
  assert.equal(r.status,200);
  const commit=h.calls.find(c=>c.name==='server_commit_game');
  assert.equal(commit.args.catalog,null);assert.equal(commit.args.state.characterId,'andres');
});
test('a moved learning track still sends its new catalog',async()=>{
  const old=engine.catalogForGrade(5),runtime=engine.createEngine(old),state=runtime.initial('Moved');
  const h=await handlerFor({catalog:old,state,gradeLevel:6,revision:3,gates:{},archives:{}});
  const r=await h.request({action:'getStudentQuestTrack'});
  assert.equal(r.status,200);
  const commit=h.calls.find(c=>c.name==='server_commit_game');
  assert.equal(commit.args.catalog.gradeLevel,6,'grade changed: the Grade 6 catalog is written');
});

function fixture(locked) {
  const catalog=engine.catalogForGrade(6),runtime=engine.createEngine(catalog),state=runtime.initial('Synthetic');
  const day=runtime.days[0];
  return {catalog,runtime,state,day,context:{catalog,state,gradeLevel:6,revision:1,gates:{[day.venue.id]:locked}}};
}

test('AUD-001: locked chapters reject clue collection before committing progress',async()=>{
  const f=fixture(true),h=await handlerFor(f.context);
  const response=await h.request({action:'studentAction',data:{actionId:'locked-clue',action:'collectEvidence',
    payload:{id:f.day.adventure.clues[0].id,_trackId:f.catalog.trackId}}});
  assert.equal(response.status,403);
  assert.equal((await response.json()).error,'chapter_locked');
  assert.equal(h.calls.some(c=>c.name==='server_commit_game'),false);
});
test('unlocked chapter clue collection still commits the real engine result',async()=>{
  const f=fixture(false),h=await handlerFor(f.context),clue=f.day.adventure.clues[0].id;
  const response=await h.request({action:'studentAction',data:{actionId:'open-clue',action:'collectEvidence',payload:{id:clue,_trackId:f.catalog.trackId}}});
  assert.equal(response.status,200);
  assert.ok((await response.json()).state.explorationClues.includes(clue));
  assert.equal(h.calls.filter(c=>c.name==='server_commit_game').length,1);
});
test('all Home character IDs commit their matching selection through the Edge handler',async()=>{
  const source=await readFile(new URL('../../apps/student_app/lib/features/home/characters.dart',import.meta.url),'utf8');
  const ids=[...source.matchAll(/HomeCharacter\(\s*'([^']+)'/g)].map(m=>m[1]);
  assert.equal(ids.length,18);
  for(const id of ids){
    const f=fixture(false);f.state.journey.completed=f.runtime.days.map(d=>d.id); // all heroes unlocked
    const h=await handlerFor(f.context);
    const response=await h.request({action:'studentAction',data:{
      actionId:'character-'+id,action:'chooseCharacter',payload:{id,_trackId:f.catalog.trackId}}});
    assert.equal(response.status,200,id);
    assert.equal((await response.json()).state.characterId,id);
    assert.equal(h.calls.find(c=>c.name==='server_commit_game').args.state.characterId,id);
  }
});
for(const body of [null,[],{action:'studentAction',data:null},{action:'studentAction',data:[]},
  {action:'getStudentQuestTrack',data:{actionId:'forged-receipt'}}]) {
  test(`AUD-002: rejects invalid request shape ${JSON.stringify(body)}`,async()=>{
    const h=await handlerFor(fixture(false).context),response=await h.request(body);
    assert.equal(response.status,400);
    assert.equal(h.calls.length,0);
  });
}

// ---- Transient database failures (statement timeout under load) are retried once -------------
test('a statement timeout on the game RPCs is retried once instead of failing with 503',async()=>{
  const catalog=engine.catalogForGrade(6),state=engine.createEngine(catalog).initial('Retry test');
  const context={catalog,state,gradeLevel:6,revision:1,gates:{}};
  const quiet=console.warn;console.warn=()=>{};
  try {
    const h=await handlerFor(context,{failures:[{code:'57014',message:'canceling statement due to statement timeout'}]});
    const r=await h.request({action:'studentAction',data:{actionId:'retry-1',action:'chooseCharacter',payload:{id:'andres',_trackId:catalog.trackId}}});
    assert.equal(r.status,200);
    assert.deepEqual(h.calls.map(c=>c.name),['server_game_context','server_game_context','server_commit_game']);
    const twice=await handlerFor(context,{failures:[{code:'57014'},{code:'57014'}]});
    const failed=await twice.request({action:'getStudentQuestTrack'});
    assert.equal(failed.status,503,'only one retry');
    const denied=await handlerFor(context,{failures:[{code:'42501',message:'permission denied'}]});
    const r403=await denied.request({action:'getStudentQuestTrack'});
    assert.equal(r403.status,403);assert.equal(denied.calls.length,1,'permission errors are not retried');
  } finally {console.warn=quiet;}
});
