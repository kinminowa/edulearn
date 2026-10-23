import fs from 'node:fs';
import assert from 'node:assert/strict';
import {Navigation} from '../assets/village/navigation.mjs';
const read=p=>JSON.parse(fs.readFileSync(new URL(p,import.meta.url)));
let missions=0;
for(const track of read('../assets/village/grade_quests.json').tracks)for(const v of track.markahan.venues){
 const nav=new Navigation(read('../assets/village/'+v.environment.navigation),v.days.flatMap(d=>d.interactions));
 for(const [index,d] of v.days.entries()){
  if(index+1<v.days.length)assert(nav.route(d.destination,v.days[index+1].entry,Math.min(d.frontierZ,v.days[index+1].frontierZ)).length);
  for(const i of d.interactions){assert(nav.route(d.entry,i.position,d.frontierZ).length);assert(nav.route(i.position,d.destination,d.frontierZ).length);}
  missions++;
 }
}
assert.equal(missions,160);console.log('PASS: all 160 grade-specific days and destinations are reachable in their assigned world.');
