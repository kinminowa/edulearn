const {test}=require('node:test');
const assert=require('node:assert/strict');
const fs=require('node:fs');
const {catalogForGrade,refreshSceneLayout,migrateState,publicCatalog}=require('../src/grade-quests');
const {createEngine}=require('../src/progress');
const starters=require('../content/grade_quests_starters.json').tracks;
const translations=require('../../../assets/village/gabay_translations.json').lessons;
function finish(engine,state,day){
 if(state.journey.currentDayId!==day.id)state=engine.applyAction(state,'selectDay',{id:day.id}).state;
 for(const i of day.interactions)state=engine.applyAction(state,'answerLearning',{id:i.id,choice:i.question.correctOrder||i.question.correctIndex}).state;
 state=engine.applyAction(state,'completeDay').state;
 if(state.journey.pending)state=engine.applyAction(state,'arriveDay',{id:state.journey.pending.to}).state;
 return state;
}
for(const grade of [4,5]){
 test(`Grade ${grade}: 120 distinct readings and questions; source-linked bilingual guides; shared worlds`,()=>{
  const c=catalogForGrade(grade),e=createEngine(c),old=createEngine(starters.find(c=>c.gradeLevel===grade));
  assert.equal(e.days.length,120);assert.deepEqual([1,2,3,4].map(q=>e.days.filter(d=>d.venue.quarter===q).length),[25,25,35,35]);
  for(const field of ['title','reading','objective'])assert.equal(new Set(e.days.map(d=>d.lesson[field])).size,120,field);
  for(const d of e.days){
   assert.equal(d.gradeLevel,grade);assert(d.gabay.reading.length>20);assert(d.gabay.sources.length);
   assert.equal(translations[d.id].sourceReading,d.gabay.reading,d.id);
   for(const lang of ['zh-Hans','zh-Hant'])assert(translations[d.id][lang].explanation.length>10);
   assert(d.venue.environment.model.endsWith(`q${d.venue.quarter}_gameplay_setting.glb`));
   assert.equal(d.lesson.reviewStatus,'teacher-review-pending');
  }
  for(const i of old.interactions){const next=e.interactions.find(n=>n.id===i.id);assert.equal(next.context,i.context);assert.deepEqual(next.question,i.question);assert.deepEqual(next.grants,i.grants);}
  const pub=publicCatalog(c);for(const v of pub.markahan.venues)for(const d of v.days)for(const i of d.interactions){assert.equal(i.question.explanation,undefined);assert.equal(i.question.correctOrder,undefined);}
 });
 test(`Grade ${grade}: every starter progress position upgrades without losing earned credit or unlocking new lessons`,()=>{
  const old=starters.find(c=>c.gradeLevel===grade),e=createEngine(old),base=catalogForGrade(grade);
  let state=e.initial('Existing learner');state.characterId='andres';
  for(let count=0;count<=20;count++){
   const before=structuredClone(state),pinned=refreshSceneLayout(old,base,state),next=migrateState(state,pinned),runtime=createEngine(pinned);
   assert.deepEqual(state,before);assert.equal(next.characterId,'andres');assert.equal(next.name,state.name);
   assert.deepEqual(next.journey.completed,state.journey.completed);assert.deepEqual(next.journey.claims,state.journey.claims);
   assert.equal(runtime.summarize(next).xp,e.summarize(state).xp);
   assert.equal(pinned.progressRetention.completed.length,count);
   assert.deepEqual(refreshSceneLayout(pinned,base,next),pinned);assert.deepEqual(migrateState(next,pinned),next);
   const firstNew=runtime.days.find(d=>!next.journey.completed.includes(d.id));
   assert.equal(next.journey.currentDayId,firstNew.id);
   assert.throws(()=>runtime.applyAction(next,'selectDay',{id:runtime.days.at(-1).id}),/locked|unavailable/);
   if(count<20)state=finish(e,state,e.days[count]);
  }
 });
 test(`Grade ${grade}: fully completed starter can complete all 120 expanded days with exact rewards`,()=>{
  const old=starters.find(c=>c.gradeLevel===grade),e=createEngine(old);let state=e.initial('Returning learner');
  for(const d of e.days)state=finish(e,state,d);
  const c=refreshSceneLayout(old,catalogForGrade(grade),state),runtime=createEngine(c);state=migrateState(state,c);
  for(const d of runtime.days)if(!state.journey.completed.includes(d.id))state=finish(runtime,state,d);
  const summary=runtime.summarize(state);assert.equal(summary.completedDays,120);assert.equal(summary.yearComplete,true);
  assert.equal(summary.xp,runtime.interactions.reduce((n,i)=>n+i.grants.xp,0));
 });
 test(`Grade ${grade}: pinned teacher keys, partial answers, custom reward values and cross-grade isolation survive`,()=>{
  const old=structuredClone(starters.find(c=>c.gradeLevel===grade)),i=old.markahan.venues[0].days[0].interactions[0];
  i.context='Teacher-supplied local evidence.';i.question={prompt:'Teacher question?',answers:['Evidence','Guess','Rumor'],correctIndex:0,explanation:'Teacher feedback'};i.grants.xp=23;
  old.teacherEditedInteractionIds=[i.id];old.schoolPlanRevision=7;
  const e=createEngine(old);let state=e.initial('Teacher course');state=e.applyAction(state,'answerLearning',{id:i.id,choice:0}).state;
  const c=refreshSceneLayout(old,catalogForGrade(grade),state),updated=createEngine(c).interactions.find(n=>n.id===i.id);
  assert.equal(updated.context,i.context);assert.deepEqual(updated.question,i.question);assert.deepEqual(updated.grants,i.grants);
  assert.equal(c.schoolPlanRevision,7);assert(c.teacherEditedInteractionIds.includes(i.id));assert.equal(c.progressRetention.claims.length,1);
  assert.deepEqual(refreshSceneLayout(old,catalogForGrade(grade===4?5:4),state),old);
  assert(!Object.values(c).includes(undefined));
 });
}
