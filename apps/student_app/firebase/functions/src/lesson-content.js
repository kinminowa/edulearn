const {withLessonGuides}=require('./lesson-guides');
const previous=require('../content/grade_quests_before_distinct.json').tracks.find(t=>t.gradeLevel===6);
const oldInteractions=new Map(previous.markahan.venues.flatMap(v=>v.days.flatMap(d=>d.interactions)).map(i=>[i.id,i]));
function refreshLessonContent(catalog,baseline){
 const result=structuredClone(catalog);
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
