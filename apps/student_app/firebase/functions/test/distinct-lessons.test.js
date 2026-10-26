const {test}=require('node:test'),assert=require('node:assert/strict');
const {catalogForGrade,publicCatalog,refreshSceneLayout,applySchoolPlan}=require('../src/grade-quests');
const {createEngine}=require('../src/progress');
const before=require('../content/grade_quests_before_distinct.json').tracks.find(t=>t.gradeLevel===6);
test('120 genuinely separate lesson records retain exact quarter sequence, IDs, art and rewards',()=>{
 const c=catalogForGrade(6),e=createEngine(c),old=createEngine(before);
 for(const field of ['title','reading','objective'])assert.equal(new Set(e.days.map(d=>d.lesson[field])).size,120,field);
 assert.equal(new Set(e.interactions.map(i=>i.question.prompt)).size,127);
 assert.deepEqual(c.markahan.venues.map(v=>[v.quarter,v.title]),before.markahan.venues.map(v=>[v.quarter,v.title]));
 assert.deepEqual(e.days.map(d=>d.id),old.days.map(d=>d.id));
 for(const [n,v] of c.markahan.venues.entries()){
  const prior=before.markahan.venues[n].environment;
  assert.equal(v.environment.source,prior.source);assert.equal(v.environment.settingNote,prior.settingNote);
  assert(v.environment.model.endsWith(`q${v.quarter}_gameplay_setting.glb`));
  assert(v.environment.navigation.endsWith(`q${v.quarter}_gameplay_setting.navigation.json`));
 }
 for(const [n,i] of e.interactions.entries()){assert.equal(i.id,old.interactions[n].id);assert.deepEqual(i.grants,old.interactions[n].grants);assert(Number.isFinite(i.position.x)&&Number.isFinite(i.position.z));}
 for(const d of e.days){assert(d.lesson.reading.length>120);assert(d.gabay.reading.includes(d.interactions[0].context));assert(d.gabay.sources.length);assert(d.lesson.english.length>25);assert(d.lesson.hint);assert.equal(d.lesson.reviewStatus,'teacher-review-pending');}
 for(const v of publicCatalog(c).markahan.venues)for(const d of v.days){assert(!JSON.stringify(d.gabay).includes('correctIndex'));for(const i of d.interactions){assert.equal(i.question.correctOrder,undefined);assert.equal(i.question.explanation,undefined);}}
});
test('content refresh updates normal lessons without losing teacher edits, progress or existing rewards',()=>{
 const old=structuredClone(before),baseline=catalogForGrade(6),custom=old.markahan.venues[0].days[0].interactions[0];
 custom.context='Teacher-approved evidence: community port and safe route.';custom.question={type:'choice',prompt:'Teacher-specific question?',answers:['Port','Hill','Road'],correctIndex:0,explanation:'Teacher explanation'};
 const original=structuredClone(old),state=createEngine(old).initial('Ana');state.journey.claims=[custom.id];state.characterId='gabriela';state.explorationClues=[old.markahan.venues[0].days[0].adventure.clues[0].id];
 const snapshot=structuredClone(state),updated=refreshSceneLayout(old,baseline);
 assert.deepEqual(old,original);assert.equal(updated.contentRevision,'ap6-distinct-v001');
 const day=updated.markahan.venues[0].days[0];assert.equal(day.interactions[0].context,custom.context);assert.deepEqual(day.interactions[0].question,custom.question);
 assert(day.gabay.reading.includes(custom.context));assert(!day.gabay.english.includes('map legend'));assert(updated.teacherEditedInteractionIds.includes(custom.id));
 assert.equal(updated.markahan.venues[1].days[0].title,baseline.markahan.venues[1].days[0].title);
 assert.deepEqual(state,snapshot);assert.equal(createEngine(updated).summarize(state).xp,createEngine(old).summarize(state).xp);
 assert.deepEqual(refreshSceneLayout(updated,baseline),updated);
 const validate=(value)=>{if(value&&typeof value==='object')for(const [key,item] of Object.entries(value)){assert.notEqual(item,undefined,'Firestore-incompatible field '+key);validate(item);}};validate(updated);
});
test('teacher publishing and all grades derive Gabay from their actual lesson evidence',()=>{
 for(const grade of [4,5,6]){
  const c=catalogForGrade(grade),day=c.markahan.venues[0].days[0],i=day.interactions[0];
  const edited=applySchoolPlan(c,{gradeLevel:grade,trackId:c.trackId,revision:2,edits:[{id:i.id,context:'Custom classroom evidence about a community source.',prompt:'Which classroom source?',answers:['Record','Guess','Rumor'],correctIndex:0,explanation:'A record supplies evidence.'}]});
  const d=edited.markahan.venues[0].days[0];assert(d.gabay.reading.includes('Custom classroom evidence'));assert.equal(d.gabay.objective,'Which classroom source?');assert.equal(d.gabay.reviewStatus,'includes-teacher-published-edits');
 }
});
