const {test}=require('node:test'),assert=require('node:assert/strict');
const {catalogForGrade,refreshSceneLayout,migrateState}=require('../src/grade-quests');
const {createEngine}=require('../src/progress');
test('Q2 setting refresh preserves pinned teaching content, rewards, keys and saved progress',()=>{
 const baseline=catalogForGrade(6),old=structuredClone(baseline);
 for(const v of old.markahan.venues.filter(v=>v.quarter===2)){
  v.environment={model:'old/world.glb'};
  for(const d of v.days){d.entry={x:0,z:0};d.destination={x:0,z:0};d.frontierZ=0;d.interactions.forEach(i=>i.position={x:0,z:0});}
 }
 const target=old.markahan.venues.find(v=>v.quarter===2).days[0].interactions[0];
 target.context='Pinned teacher evidence';target.question.prompt='Pinned teacher question';
 const state=createEngine(old).initial();state.journey.claims=[target.id];state.characterId='gabriela';
 const previous=structuredClone(old),result=refreshSceneLayout(old,baseline);
 assert.deepEqual(old,previous);
 for(const [n,v] of result.markahan.venues.entries()){
  const original=old.markahan.venues[n];
  if(v.quarter!==2){assert.deepEqual(v,original);continue;}
  assert.equal(v.environment.layoutRevision,'q2-full-background-five-levels-v004');
  for(const [dayIndex,d] of v.days.entries())for(const [iIndex,i] of d.interactions.entries()){
   const prior=original.days[dayIndex].interactions[iIndex];
   assert.equal(i.id,prior.id);assert.deepEqual(i.question,prior.question);assert.deepEqual(i.grants,prior.grants);assert.equal(i.context,prior.context);
  }
 }
 assert.deepEqual(migrateState(state,result),state);
});


test('Q3 setting refresh preserves pinned teaching content, rewards, keys and saved progress',()=>{
 const baseline=catalogForGrade(6),old=structuredClone(baseline);
 for(const v of old.markahan.venues.filter(v=>v.quarter===3)){
  v.environment={model:'old/world.glb'};
  for(const d of v.days){d.entry={x:0,z:0};d.destination={x:0,z:0};d.frontierZ=0;d.interactions.forEach(i=>i.position={x:0,z:0});}
 }
 const target=old.markahan.venues.find(v=>v.quarter===3).days[0].interactions[0];
 target.context='Pinned teacher evidence';target.question.prompt='Pinned teacher question';
 const state=createEngine(old).initial();state.journey.claims=[target.id];state.characterId='gabriela';
 const previous=structuredClone(old),result=refreshSceneLayout(old,baseline);
 assert.deepEqual(old,previous);
 for(const [n,v] of result.markahan.venues.entries()){
  const original=old.markahan.venues[n];
  if(v.quarter!==3){assert.deepEqual(v,original);continue;}
  assert.equal(v.environment.layoutRevision,'q3-full-background-five-levels-v003');
  for(const [dayIndex,d] of v.days.entries())for(const [iIndex,i] of d.interactions.entries()){
   const prior=original.days[dayIndex].interactions[iIndex];
   assert.equal(i.id,prior.id);assert.deepEqual(i.question,prior.question);assert.deepEqual(i.grants,prior.grants);assert.equal(i.context,prior.context);
  }
 }
 assert.deepEqual(migrateState(state,result),state);
});


test('Q4 setting refresh preserves pinned teaching content, rewards, keys and saved progress',()=>{
 const baseline=catalogForGrade(6),old=structuredClone(baseline);
 for(const v of old.markahan.venues.filter(v=>v.quarter===4)){
  v.environment={model:'old/world.glb'};
  for(const d of v.days){d.entry={x:0,z:0};d.destination={x:0,z:0};d.frontierZ=0;d.interactions.forEach(i=>i.position={x:0,z:0});}
 }
 const target=old.markahan.venues.find(v=>v.quarter===4).days[0].interactions[0];
 target.context='Pinned teacher evidence';target.question.prompt='Pinned teacher question';
 const state=createEngine(old).initial();state.journey.claims=[target.id];state.characterId='gabriela';
 const previous=structuredClone(old),result=refreshSceneLayout(old,baseline);
 assert.deepEqual(old,previous);
 for(const [n,v] of result.markahan.venues.entries()){
  const original=old.markahan.venues[n];
  if(v.quarter!==4){assert.deepEqual(v,original);continue;}
  assert.equal(v.environment.layoutRevision,'q4-full-background-five-levels-v003');
  for(const [dayIndex,d] of v.days.entries())for(const [iIndex,i] of d.interactions.entries()){
   const prior=original.days[dayIndex].interactions[iIndex];
   assert.equal(i.id,prior.id);assert.deepEqual(i.question,prior.question);assert.deepEqual(i.grants,prior.grants);assert.equal(i.context,prior.context);
  }
 }
 assert.deepEqual(migrateState(state,result),state);
});


test('Q2-Q4 always retain full Blender backgrounds with five spacious markers per page',()=>{
 const catalog=catalogForGrade(6);
 const images={2:'assets/images/q2-whole-map-v002.png',3:'assets/images/q3-themepark-whole-map-v001.png',4:'assets/images/q4-themepark-whole-map-v001.png'};
 for(const v of catalog.markahan.venues.filter(v=>v.quarter>=2)){
  assert.equal(v.environment.mapImage,images[v.quarter]);assert.equal(v.environment.mapScope,'chapter');assert.equal(v.environment.mapPoints.length,5);
  const p=v.environment.mapPoints;
  for(let i=0;i<p.length;i++)for(const b of p.slice(i+1))assert(Math.hypot((p[i].x-b.x)*360,(p[i].y-b.y)*780)>=48,v.code+' overlapping markers');
 }
});
