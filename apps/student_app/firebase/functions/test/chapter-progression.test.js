const {test}=require('node:test');
const assert=require('node:assert/strict');
const {catalogForGrade}=require('../src/grade-quests');
const {createEngine}=require('../src/progress');
test('AP6 actual game actions unlock 5/5/7/7 chapters and complete all 120 lessons',()=>{
 const catalog=catalogForGrade(6),engine=createEngine(catalog);
 const counts=[1,2,3,4].map(q=>catalog.markahan.venues.filter(v=>v.quarter===q).length);
 assert.deepEqual(counts,[5,5,7,7]);assert.equal(engine.days.length,120);
 let state=engine.initial('Course test');
 for(let n=0;n<catalog.markahan.venues.length;n++){
  const chapter=catalog.markahan.venues[n];
  for(const day of chapter.days){
   if(state.journey.currentDayId!==day.id)state=engine.applyAction(state,'selectDay',{id:day.id}).state;
   for(const i of day.interactions)state=engine.applyAction(state,'answerLearning',{id:i.id,choice:i.question.correctOrder||i.question.correctIndex}).state;
   state=engine.applyAction(state,'completeDay').state;
   if(state.journey.pending)state=engine.applyAction(state,'arriveDay',{id:state.journey.pending.to}).state;
  }
  const next=catalog.markahan.venues[n+1];
  assert(chapter.days.every(d=>state.journey.completed.includes(d.id)));
  if(next){state=engine.applyAction(state,'selectDay',{id:next.days[0].id}).state;assert.equal(state.journey.currentDayId,next.days[0].id);}
 }
 assert.equal(engine.summarize(state).yearComplete,true);
 assert.equal(state.journey.completed.length,120);
});
