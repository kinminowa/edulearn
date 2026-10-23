// One guide is derived from the actual pinned lesson evidence, including teacher edits.
function withLessonGuides(catalog){
 const result=structuredClone(catalog);
 for(const venue of result.markahan.venues)for(const day of venue.days){
  const meta=day.lesson||{},contexts=[...new Set(day.interactions.map(i=>String(i.context||'').trim()).filter(Boolean))];
  const reading=contexts.map((text,n)=>n>0&&meta.reading&&text.startsWith(meta.reading)?text.slice(meta.reading.length).trim():text).join('\n\n');
  const unchanged=!!meta.reading&&day.interactions[0].context===meta.reading;
  day.gabay={version:'context-guide-v1',title:day.title,objective:day.objective,reading,
   english:unchanged?meta.english:`Read the evidence for this Grade ${catalog.gradeLevel||6} lesson. Explain your reasoning using the supplied reading, not a guess.`,
   hint:unchanged?meta.hint:'Balikan ang ebidensiya ng iyong guro. Tukuyin kung aling detalye ang kaugnay ng tanong bago pumili o mag-ugnay.',
   activity:unchanged?meta.activity:'Basahin ang tala, tipunin ang ebidensiya at sagutin ang gawain gamit ang patunay.',
   reflection:unchanged?meta.reflection:'Aling detalye sa binasa ang batayan ng iyong paliwanag?',
   vocabulary:(meta.vocabulary||[]).filter(v=>reading.toLowerCase().includes(v.term.toLowerCase())),
   sources:[...new Map(day.interactions.flatMap(i=>i.references||[]).filter(r=>r.url).map(r=>[r.url,r])).values()],
   reviewStatus:day.interactions.some(i=>(result.teacherEditedInteractionIds||[]).includes(i.id))?'includes-teacher-published-edits':meta.reviewStatus||'teacher-review-pending',
   period:meta.period||null};
 }
 return result;
}
module.exports={withLessonGuides};
