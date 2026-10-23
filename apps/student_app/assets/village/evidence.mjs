// Clues follow the same baked, collision-safe path as the player.
export function evidencePositions(nav, day) {
 const clues=day.adventure?.clues||[];
 if(!clues.length)return [];
 const route=nav.route(day.entry,day.destination,day.frontierZ??-Infinity);
 const lengths=route.slice(1).map((p,i)=>Math.hypot(p.x-route[i].x,p.z-route[i].z));
 const total=lengths.reduce((a,b)=>a+b,0);
 return clues.map((clue,n)=>{
  let remaining=total*(n+1)/(clues.length+1),point=route[0];
  for(let i=0;i<lengths.length;i++){
   if(remaining<=lengths[i]){const t=lengths[i]?remaining/lengths[i]:0;point={x:route[i].x+(route[i+1].x-route[i].x)*t,z:route[i].z+(route[i+1].z-route[i].z)*t};break;}
   remaining-=lengths[i];point=route[i+1];
  }
  const id=nav.nearest(point.x,point.z,day.frontierZ??-Infinity);
  if(id<0)throw Error('Clue must be on walkable ground');
  return {...clue,dayId:day.id,position:nav.point(id),radius:2,label:`Read ${clue.title}`,evidence:true};
 });
}

