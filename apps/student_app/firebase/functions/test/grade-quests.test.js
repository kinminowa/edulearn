const {test}=require('node:test');
const assert=require('node:assert/strict');
const {createEngine,initial}=require('../src/progress');
const {tracks,catalogForGrade,applySchoolPlan,validateSchoolEdits,publicCatalog,migrateState}=require('../src/grade-quests');
test('three distinct grades have four playable quarters and 360 unique days',()=>{
 const ids=new Set();
 for(const c of tracks){
  assert.equal(new Set(c.markahan.venues.map(v=>v.quarter)).size,4);
  for(const v of c.markahan.venues){assert.equal(v.playable,true);assert.equal(v.days.length,5);
   for(const d of v.days){assert(!ids.has(d.id));ids.add(d.id);assert.equal(d.gradeLevel,c.gradeLevel);assert(d.interactions.length>0);}
  }
 }
 assert.equal(ids.size,360);assert.throws(()=>catalogForGrade(3),/supports/);
});
test('each grade completes all four quarters with correct authoritative rewards and replay safety',()=>{
 for(const c of tracks){
  const e=createEngine(c);let s=e.initial('Learner');
  const foreign=createEngine(catalogForGrade(c.gradeLevel===6?4:6)).interactions[0];
  assert.throws(()=>e.applyAction(s,'answerLearning',{id:foreign.id,choice:0}),/locked/);
  for(const d of e.days){
   if(s.journey.currentDayId!==d.id)s=e.applyAction(s,'selectDay',{id:d.id}).state;
   for(const i of d.interactions){
    const key=i.question.correctOrder||i.question.correctIndex;
    const wrong=Array.isArray(key)?key.slice(1).concat(key[0]):(key+1)%i.question.answers.length;
    assert.equal(e.applyAction(s,'answerLearning',{id:i.id,choice:wrong}).correct,false);
    s=e.applyAction(s,'answerLearning',{id:i.id,choice:key}).state;
    const xp=e.summarize(s).xp;
    s=e.applyAction(s,'answerLearning',{id:i.id,choice:key}).state;
    assert.equal(e.summarize(s).xp,xp);
   }
   s=e.applyAction(s,'completeDay').state;
   if(s.journey.pending)s=e.applyAction(s,'arriveDay',{id:s.journey.pending.to}).state;
  }
  assert.equal(e.summarize(s).completedDays,e.days.length);
  assert.equal(e.summarize(s).xp,e.interactions.reduce((n,i)=>n+i.grants.xp,0));
  assert.equal(e.summarize(s).quarterProgress.length,4);assert.equal(e.summarize(s).yearComplete,true);
 }
});
test('school questions are validated, never mutate baseline, and answer keys are redacted',()=>{
 const c=catalogForGrade(5),i=createEngine(c).interactions[0];
 const edit={id:i.id,context:'School lesson evidence',prompt:'Which source?',answers:['Artifact','Guess','Rumor'],correctIndex:0,explanation:'Artifacts supply evidence.'};
 const custom=applySchoolPlan(c,{gradeLevel:5,revision:2,edits:[edit]});
 assert.equal(createEngine(custom).interactions[0].question.prompt,'Which source?');
 assert.notEqual(i.question.prompt,'Which source?');
 const redacted=createEngine(publicCatalog(custom)).interactions[0];
 assert.equal(redacted.question.explanation,undefined);
 assert.throws(()=>validateSchoolEdits(c,[{...edit,answers:['same','same','other']}]),/different/);
 assert.throws(()=>validateSchoolEdits(c,[{...edit,id:'g6.q1.a.d1.mission'}]),/unique/);
 const pinned=structuredClone(custom);edit.prompt='Changed later';
 assert.equal(createEngine(pinned).interactions[0].question.prompt,'Which source?');
});
test('migration keeps identity, separates legacy rewards, and is idempotent',()=>{
 const old=initial('Ana');old.characterId='gabriela';old.journey.claims=['m1.a.d1.fisher'];
 const c=catalogForGrade(4),m=migrateState(old,c);
 assert.equal(m.name,'Ana');assert.equal(m.characterId,'gabriela');assert.deepEqual(m.journey.claims,[]);
 assert.deepEqual(migrateState(m,c),m);assert.deepEqual(old.journey.claims,['m1.a.d1.fisher']);
});
