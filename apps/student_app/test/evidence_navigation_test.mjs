import assert from 'node:assert/strict';
import fs from 'node:fs';
import {Navigation} from '../assets/village/navigation.mjs';
import {evidencePositions} from '../assets/village/evidence.mjs';
const tracks=JSON.parse(fs.readFileSync('assets/village/grade_quests.json')).tracks;
let count=0;
for(const track of tracks)for(const venue of track.markahan.venues.filter(v=>[1,2,3,4].includes(v.quarter))){
 const nav=new Navigation(JSON.parse(fs.readFileSync('assets/village/'+venue.environment.navigation)),venue.days.flatMap(d=>d.interactions));
 for(const day of venue.days){const clues=evidencePositions(nav,day);assert.equal(clues.length,day.adventure.clues.length);
  for(const c of clues){assert(nav.valid(nav.cell(c.position.x,c.position.z),day.frontierZ));assert(nav.route(day.entry,c.position,day.frontierZ).length>0);count++;}
 }
}
console.log(`PASS: ${count} evidence locations reachable across Q1/Q2/Q3/Q4 for all grades`);

