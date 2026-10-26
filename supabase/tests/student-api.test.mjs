import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';
import {webcrypto} from 'node:crypto';
import {transform} from 'esbuild';
import * as engine from '../functions/_shared/engine.mjs';

async function handlerFor(context) {
  let handler;
  const calls=[];
  const source=(await readFile(new URL('../functions/student-api/index.ts',import.meta.url),'utf8'))
    .replace(/^import .*;\r?\n/gm,'');
  const {code}=await transform(source,{loader:'ts',target:'es2022'});
  vm.runInNewContext(code,{
    ...engine,Response,TextEncoder,Uint8Array,crypto:webcrypto,console,
    Deno:{env:{get:()=> 'synthetic'},serve:fn=>{handler=fn;}},
    createClient:()=>({auth:{getUser:async()=>({data:{user:{id:'synthetic-student'}},error:null})},
      rpc:async(name,args)=>{calls.push({name,args});return {data:name==='server_game_context'?context:{state:args.state},error:null};}}),
  });
  return {calls,request:body=>handler(new Request('https://synthetic.invalid/student-api',{
    method:'POST',headers:{authorization:'Bearer synthetic','content-type':'application/json'},body:JSON.stringify(body),
  }))};
}
for(const grade of [4,5]){
 test(`Grade ${grade}: Edge handler selects all 120 grade-specific days from enrollment and keeps character identity`,async()=>{
  const catalog=engine.catalogForGrade(grade),runtime=engine.createEngine(catalog),state=runtime.initial('Grade test');
  const context={catalog,state,gradeLevel:grade,revision:1,gates:{}};
  const h=await handlerFor(context),result=await h.request({action:'getStudentQuestTrack'});
  assert.equal(result.status,200);const saved=h.calls.find(c=>c.name==='server_commit_game').args;
  assert.equal(saved.catalog.gradeLevel,grade);assert.equal(saved.catalog.markahan.venues.flatMap(v=>v.days).length,120);
  assert.equal(saved.state.trackId,catalog.trackId);
  const foreign=engine.catalogForGrade(grade===4?5:4).markahan.venues[0].days[0].id;
  const denied=await h.request({action:'studentAction',data:{actionId:'foreign-grade',action:'selectDay',payload:{id:foreign,_trackId:catalog.trackId}}});
  assert.equal(denied.status,400);
  for(const id of ['rizal','gabriela','andres','melchora','emilio_jacinto','emilio_aguinaldo','apolinario_mabini','antonio_luna','gregorio_del_pilar','manuel_quezon','sergio_osmena','josefa_llanes_escoda','jose_abad_santos','manuel_roxas','elpidio_quirino','ramon_magsaysay','carlos_garcia','diosdado_macapagal']){
   const chosen=await h.request({action:'studentAction',data:{actionId:'grade-'+grade+'-'+id,action:'chooseCharacter',payload:{id,_trackId:catalog.trackId}}});
   assert.equal(chosen.status,200);assert.equal((await chosen.json()).state.characterId,id);
  }
 });
}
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
    const f=fixture(false),h=await handlerFor(f.context);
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
