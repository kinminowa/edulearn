const {withLessonGuides}=require('./lesson-guides');
const previous=require('../content/grade_quests_before_distinct.json').tracks.find(t=>t.gradeLevel===6);
const oldInteractions=new Map(previous.markahan.venues.flatMap(v=>v.days.flatMap(d=>d.interactions)).map(i=>[i.id,i]));
function expandGradeCourse(catalog,baseline,state){
 if(![4,5].includes(baseline.gradeLevel)||catalog.gradeLevel!==baseline.gradeLevel||catalog.trackId!==baseline.trackId||!baseline.courseExpansion)return structuredClone(catalog);
 const oldDays=catalog.markahan.venues.flatMap(v=>v.days),newDays=baseline.markahan.venues.flatMap(v=>v.days);
 if(oldDays.length>=newDays.length)return structuredClone(catalog);
 const expected=new Set(baseline.courseExpansion.previousDayIds);
 // Only the known starter layout can be upgraded automatically. Never drop unknown teacher content.
 if(oldDays.length!==expected.size||oldDays.some(d=>!expected.has(d.id)))return structuredClone(catalog);
 const result=structuredClone(baseline),prior=new Map(oldDays.map(d=>[d.id,d]));
 for(const venue of result.markahan.venues)for(let n=0;n<venue.days.length;n++){
  const day=venue.days[n],old=prior.get(day.id);
  if(old)venue.days[n]={...structuredClone(old),gradeLevel:baseline.gradeLevel,chapter:venue.chapter,
   interactions:old.interactions.map(i=>({...structuredClone(i),references:i.references??structuredClone(day.lesson.sources)})),
   // Preserve pinned evidence/keys/rewards; only add the derived guide metadata.
   lesson:old.lesson??structuredClone(day.lesson)};
 }
 for(const key of ['schoolPlanRevision','teacherEditedInteractionIds'])if(catalog[key]!==undefined)result[key]=structuredClone(catalog[key]);
 const completed=new Set(state?.journey?.completed||[]),claims=new Set(state?.journey?.claims||[]),valid=new Set(),earned=[];
 // These credits are derived from the authenticated server's old pinned catalog and state.
 // They preserve earned starter rewards without granting any newly added lesson.
 let precedingVenueComplete=true;
 for(const venue of catalog.markahan.venues){
  let precedingDayComplete=precedingVenueComplete;
  for(const day of venue.days){
   if(precedingDayComplete){
    earned.push(...day.interactions.filter(i=>claims.has(i.id)).map(i=>i.id));
    if(completed.has(day.id)&&day.interactions.length&&day.interactions.every(i=>claims.has(i.id)))valid.add(day.id);
   }
   precedingDayComplete=precedingDayComplete&&valid.has(day.id);
  }
  precedingVenueComplete=precedingVenueComplete&&venue.days.every(d=>valid.has(d.id));
 }
 result.progressRetention={revision:baseline.courseExpansion.revision,completed:[...valid],claims:earned};
 return result;
}
function refreshLessonContent(catalog,baseline,state){
 const result=expandGradeCourse(catalog,baseline,state);
 if(result.trackId!==baseline.trackId||result.gradeLevel!==6||result.contentRevision===baseline.contentRevision)return withLessonGuides(result);
 const custom=new Set(result.teacherEditedInteractionIds||[]);
 for(const venue of result.markahan.venues){
  const next=baseline.markahan.venues.find(v=>v.id===venue.id);if(!next)continue;
  for(const day of venue.days){
   const lesson=next.days.find(d=>d.id===day.id);if(!lesson)continue;
   for(const interaction of day.interactions){
    const old=oldInteractions.get(interaction.id),fresh=lesson.interactions.find(i=>i.id===interaction.id);if(!fresh)continue;
    const teacherChanged=custom.has(interaction.id)||!old||interaction.context!==old.context||JSON.stringify(interaction.question)!==JSON.stringify(old.question);
    if(teacherChanged){custom.add(interaction.id);continue;}
    for(const key of ['context','question','label','references','activityTag']){if(fresh[key]!==undefined)interaction[key]=structuredClone(fresh[key]);else delete interaction[key];}
   }
   for(const key of ['title','objective','location','lesson'])day[key]=structuredClone(lesson[key]);
   if(day.interactions.some(i=>custom.has(i.id)))day.objective=day.interactions[0].question.prompt;
  }
 }
 result.teacherEditedInteractionIds=[...custom];result.contentRevision=baseline.contentRevision;
 result.contentStatus=baseline.contentStatus;result.coverageNote=baseline.coverageNote;
 return withLessonGuides(result);
}
module.exports={refreshLessonContent};
