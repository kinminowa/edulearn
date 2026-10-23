const {test}=require('node:test'),assert=require('node:assert/strict');
const {catalogForGrade,publicCatalog}=require('../src/grade-quests');
const {createEngine}=require('../src/progress');
const {checkResponse}=require('../src/question-response');
const c=catalogForGrade(6),engine=createEngine(c);
test('all 24 source topics retain the supplied order and every day has a source',()=>{
 assert.equal(c.trackId,'ap6-pcc-2025-v1');assert.equal(c.source.url,'https://docs.google.com/document/d/1XlWfTO76evq9JXJloxLffb_wMjkFKpqr/edit');
 assert.deepEqual([1,2,3,4].map(q=>c.markahan.venues.filter(v=>v.quarter===q).length),[5,5,7,7]);
 assert.equal(engine.days.length,120);assert.equal(engine.interactions.length,127);
 assert(engine.interactions.every(i=>i.lessonSource?.url===c.source.url));
 assert.equal(engine.days[0].interactions.length,2); // preserved territory chapter
 assert.equal(new Set(c.markahan.venues.map(v=>v.environment.model)).size,4);
 assert.match(c.markahan.venues.find(v=>v.quarter===3).title,/Hapones/);
});
test('matching/order keys are private and invalid structured submissions cannot earn rewards',()=>{
 const qs=engine.interactions.filter(i=>i.question.correctOrder).map(i=>i.question);
 assert.equal(qs.length,46);
 for(const q of qs){assert.equal(checkResponse(q,q.correctOrder),true);assert.equal(checkResponse(q,q.correctOrder.slice(1).concat(q.correctOrder[0])),false);
  for(const invalid of [[0,0,0],[0,1],['0',1,2],0,[0,1,3]])assert.throws(()=>checkResponse(q,invalid));
 }
 for(const v of publicCatalog(c).markahan.venues)for(const d of v.days)for(const i of d.interactions){assert.equal(i.question.correctOrder,undefined);assert.equal(i.question.explanation,undefined);}
});
test('structured hints reveal one placement, persist and share the three-hint budget',()=>{
 const e=createEngine(c);let s=e.initial();
 // Complete first chapter and select a matching day in the next chapter.
 for(const d of e.days.slice(0,6)){
  if(s.journey.currentDayId!==d.id)s=e.applyAction(s,'selectDay',{id:d.id}).state;
  for(const i of d.interactions)s=e.applyAction(s,'answerLearning',{id:i.id,choice:i.question.correctOrder||i.question.correctIndex}).state;
  s=e.applyAction(s,'completeDay').state;
  if(s.journey.pending)s=e.applyAction(s,'arriveDay',{id:s.journey.pending.to}).state;
 }
 const i=e.days[6].interactions[0];assert.equal(i.question.type,'match');
 for(let n=0;n<3;n++){s=e.applyAction(s,'useHint',{id:i.id},1000).state;assert.equal(s.hints.lastHint.slot,n);assert.equal(s.hints.revealed[i.id].length,n+1);}
 assert.equal(s.hints.remaining,0);assert.equal(s.hints.refillAt,1000+12*60*60*1000);
 assert.throws(()=>e.applyAction(s,'useHint',{id:i.id},1001),/three hints/);
});
