// Optional exploration layer. Facts come from the pinned lesson evidence,
// never from its private answer key. No currency or completion rules change.
function withAdventures(catalog) {
 const result=structuredClone(catalog);
 for(const venue of result.markahan.venues){
  const enabled=[1,2,3,4].includes(venue.quarter||1);
  for(const day of venue.days){
   if(!enabled){delete day.adventure;continue;}
   const facts=[...new Set(day.interactions.flatMap(i=>String(i.context||'').split(/(?<=[.!?])\s+|\n+/)).map(s=>s.trim()).filter(s=>s.length>12))].slice(0,3);
   if(!facts.length){delete day.adventure;continue;}
   day.adventure={title:`Misiyon: ${day.title}`,brief:'Tulungan si Gabay na tipunin ang mga tala sa lugar. Basahin ang ebidensiya, saka ipagpatuloy ang aralin.',
    clues:facts.map((body,n)=>({id:`${day.id}.evidence${n+1}`,title:`Tala ${n+1}`,body}))};
  }
 }
 return result;
}
module.exports={withAdventures};
