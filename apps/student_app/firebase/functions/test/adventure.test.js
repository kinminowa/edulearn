const {test}=require('node:test'),assert=require('node:assert/strict');
const {catalogForGrade,applySchoolPlan,refreshSceneLayout}=require('../src/grade-quests');
const {createEngine}=require('../src/progress');
test('evidence is additive, pinned to lesson context, and safe to save repeatedly',()=>{
 const catalog=catalogForGrade(6),engine=createEngine(catalog),day=engine.days[0];
 for(const venue of catalog.markahan.venues)for(const d of venue.days){
  if(venue.quarter>4){assert.equal(d.adventure,undefined);continue;}
  assert(d.adventure.clues.length>0);
  for(const c of d.adventure.clues)assert(d.interactions.some(i=>i.context.includes(c.body)));
 }
 const original=engine.initial('Explorer'),id=day.adventure.clues[0].id;
 const saved=engine.applyAction(original,'collectEvidence',{id}).state;
 assert.deepEqual(saved.journey,original.journey);assert.deepEqual(saved.claims,original.claims);
 assert.equal(engine.summarize(saved).xp,engine.summarize(original).xp);
 assert.deepEqual(saved.explorationClues,[id]);
 assert.deepEqual(engine.applyAction(JSON.parse(JSON.stringify(saved)),'collectEvidence',{id}).state.explorationClues,[id]);
 assert.throws(()=>engine.applyAction(saved,'collectEvidence',{id:engine.days[1].adventure.clues[0].id}),/locked/);
 assert.throws(()=>engine.applyAction(saved,'collectEvidence',{id:'unknown'}),/locked/);
 let complete=saved;for(const c of day.adventure.clues)complete=engine.applyAction(complete,'collectEvidence',{id:c.id}).state;
 assert.equal(engine.summarize(complete).explorerLessons,1);
});

test('Q3 journal collection preserves ongoing progress and restores after serialization',()=>{
 const engine=createEngine(catalogForGrade(6));let state=engine.initial('Q3 learner');
 for(const day of engine.days.slice(0,50)){
  if(state.journey.currentDayId!==day.id)state=engine.applyAction(state,'selectDay',{id:day.id}).state;
  for(const i of day.interactions)state=engine.applyAction(state,'answerLearning',{id:i.id,choice:i.question.correctOrder||i.question.correctIndex}).state;
  state=engine.applyAction(state,'completeDay').state;
  if(state.journey.pending)state=engine.applyAction(state,'arriveDay',{id:state.journey.pending.to}).state;
 }
 const day=engine.days[50];state=engine.applyAction(state,'selectDay',{id:day.id}).state;
 const prior=structuredClone(state),clue=day.adventure.clues[0];
 const result=engine.applyAction(state,'collectEvidence',{id:clue.id});
 assert.deepEqual(result.state.journey,prior.journey);assert.equal(result.summary.xp,engine.summarize(prior).xp);
 assert(JSON.parse(JSON.stringify(result.state)).explorationClues.includes(clue.id));
});
