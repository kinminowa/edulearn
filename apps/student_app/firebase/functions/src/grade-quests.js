'use strict';
const {createEngine}=require('./progress');
const {withAdventures}=require('./adventure');
const {withLessonGuides}=require('./lesson-guides');
const {refreshLessonContent}=require('./lesson-content');
const tracks=require('../content/grade_quests.json').tracks;
function catalogForGrade(grade) {
 const catalog=tracks.find(t=>t.gradeLevel===grade);
 if(!catalog)throw Error('This quest program supports Grades 4, 5 and 6. Ask your teacher to check the class grade.');
 return withLessonGuides(withAdventures(catalog));
}
function validateSchoolEdits(catalog,edits) {
 const all=catalog.markahan.venues.flatMap(v=>v.days.flatMap(d=>d.interactions));
 if(!Array.isArray(edits)||edits.length>all.length)throw Error('Choose missions from this course.');
 const seen=new Set();
 const text=(value,max)=>typeof value==='string'&&value.trim().length>0&&value.length<=max;
 return edits.map(e=>{
  if(!e||!all.some(i=>i.id===e.id&&!['match','order'].includes(i.question.type))||seen.has(e.id))throw Error('Choose a unique choice mission from this grade.');
  seen.add(e.id);
  if(!text(e.context,1600)||!text(e.prompt,400)||!text(e.explanation,1600)||
    !Array.isArray(e.answers)||e.answers.length<2||e.answers.length>6||e.answers.some(a=>!text(a,240))||
    new Set(e.answers.map(a=>a.trim().toLocaleLowerCase())).size!==e.answers.length||
    !Number.isInteger(e.correctIndex)||e.correctIndex<0||e.correctIndex>=e.answers.length)
    throw Error('Each mission needs evidence, a question, different answers, a correct choice and feedback.');
  return {id:e.id,context:e.context.trim(),question:{prompt:e.prompt.trim(),answers:e.answers.map(a=>a.trim()),correctIndex:e.correctIndex,explanation:e.explanation.trim()}};
 });
}
function applySchoolPlan(catalog,plan) {
 const result=structuredClone(catalog);
 // Persisted edits are validated again; no client-supplied positions, rewards or grade.
 if(plan?.gradeLevel===catalog.gradeLevel&&(!plan.trackId?catalog.schemaVersion!==4:plan.trackId===catalog.trackId)) {
  const edits=validateSchoolEdits(catalog,plan.edits||[]);
  for(const v of result.markahan.venues)for(const d of v.days)for(const i of d.interactions) {
   const edit=edits.find(e=>e.id===i.id);
   if(edit){i.context=edit.context;i.question=edit.question;d.objective=edit.question.prompt;}
  }
  result.schoolPlanRevision=plan.revision||0;
  result.teacherEditedInteractionIds=edits.map(e=>e.id);
 }
 return withLessonGuides(withAdventures(result));
}
function publicCatalog(catalog) {
 const result=structuredClone(catalog);
 for(const v of result.markahan.venues)for(const d of v.days)for(const i of d.interactions) {
  // Shape placeholder only. Cloud answers and hint elimination are server validated.
  i.question.correctIndex=0;delete i.question.explanation;
  delete i.question.correctOrder;i.question.answerKeyRedacted=true;
 }
 return result;
}
// Art-only layout refresh: retain pinned teacher edits, keys, rewards and IDs.
function refreshSceneLayout(catalog,baseline,state) {
 if(catalog.trackId!==baseline.trackId||catalog.gradeLevel!==baseline.gradeLevel)return structuredClone(catalog);
 const result=refreshLessonContent(catalog,baseline,state);
 if(result.trackId!==baseline.trackId)return result;
 for(const venue of result.markahan.venues){
  const current=baseline.markahan.venues.find(v=>v.id===venue.id);
  if(!current?.environment.layoutRevision||venue.environment.layoutRevision===current.environment.layoutRevision)continue;
  if(venue.days.length!==current.days.length||venue.days.some(d=>!current.days.some(n=>n.id===d.id)))continue;
  venue.environment=structuredClone(current.environment);
  for(const day of venue.days){
   const layout=current.days.find(d=>d.id===day.id);
   day.entry=structuredClone(layout.entry);day.destination=structuredClone(layout.destination);day.frontierZ=layout.frontierZ;
   for(const interaction of day.interactions){
    const spatial=layout.interactions.find(i=>i.id===interaction.id);
    if(spatial)interaction.position=structuredClone(spatial.position);
   }
  }
 }
 return withLessonGuides(withAdventures(result));
}
function migrateState(previous,catalog) {
 if(previous?.trackId===catalog.trackId){
  const next=structuredClone(previous),revision=catalog.courseExpansion?.revision;
  if(revision&&next.journey?.catalogRevision!==revision){
   const days=catalog.markahan.venues.flatMap(v=>v.days),done=new Set(next.journey.completed||[]);
   const first=days.find(d=>!done.has(d.id));
   // Added prerequisites must be learned; retained old rewards are never erased or duplicated.
   const current=days.findIndex(d=>d.id===next.journey.currentDayId),firstIndex=first?days.indexOf(first):-1;
   if(first&&(current<0||current>firstIndex||done.has(next.journey.currentDayId))){next.journey.currentDayId=first.id;next.journey.pending=null;}
   next.journey.catalogRevision=revision;
  }
  return next;
 }
 const next=createEngine(catalog).initial(previous?.name||'');
 next.characterId=previous?.characterId||null;
 // Unlocked characters belong to the student, not to one grade's progress.
 if(previous?.ownedCharacters||previous?.characterId)Object.assign(next,{ownedCharacters:[...new Set([...(previous.ownedCharacters||[]),previous.characterId].filter(Boolean))]});
 // Archive is written as its own server-only document by the caller.
 return next;
}
module.exports={tracks,catalogForGrade,validateSchoolEdits,applySchoolPlan,publicCatalog,migrateState,refreshSceneLayout};
