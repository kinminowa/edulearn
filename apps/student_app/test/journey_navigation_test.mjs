import fs from 'node:fs';import assert from 'node:assert/strict';import {Navigation} from '../assets/village/navigation.mjs';import {JourneyTransition} from '../assets/village/journey_transition.mjs';
const read=p=>JSON.parse(fs.readFileSync(new URL(p,import.meta.url)));
const venue=read('../assets/village/curriculum.json').markahan.venues[0];
const days=venue.days,nav=new Navigation(read('../assets/village/'+venue.environment.navigation),days.flatMap(d=>d.interactions));
for(const d of days){
 for(const i of d.interactions){assert(nav.route(d.entry,i.position,d.frontierZ).length);}
 const blocked={...d.entry};nav.move(blocked,0,-150,d.frontierZ);assert(blocked.z>=d.frontierZ);
 assert(nav.height(blocked.x,blocked.z)!==null,'Movement stays on the configured terrain');
 const next=days[d.number];if(next){const route=nav.route(d.destination,next.entry,next.frontierZ),position={...nav.point(nav.nearest(d.destination.x,d.destination.z))};let arrivals=0,jumped=false;const t=new JourneyTransition(route,()=>arrivals++);for(let k=0;k<1800&&arrivals===0;k++){const before={...position};const frame=t.update(1/60,position);jumped ||=frame.jump>.1;assert(Math.hypot(position.x-before.x,position.z-before.z)<=.21,'No teleport');assert(nav.height(position.x,position.z)!==null,'Transition stays on ground');}assert(jumped);assert.equal(arrivals,1);assert(Math.hypot(position.x-next.entry.x,position.z-next.entry.z)<.2);t.update(1,position);assert.equal(arrivals,1);}
}
assert.equal(nav.height(nav.minX-nav.step*2,nav.minZ-nav.step*2),null,'Outside terrain is not walkable');console.log('PASS: all interactions reachable, locked frontiers respected, four transitions stay on ground with one arrival and no teleport');
