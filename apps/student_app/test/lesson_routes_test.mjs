import fs from 'node:fs';
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {Navigation} from '../assets/village/navigation.mjs';
const require=createRequire(import.meta.url);
const {catalogForGrade}=require('../firebase/functions/src/grade-quests.js');
const c=catalogForGrade(6);
for(const q of [1,2,3,4])test(`Q${q}: every real lesson discovery and completion point is reachable`,()=>{
 const data=JSON.parse(fs.readFileSync(new URL(`../assets/village/quarters/q${q}/q${q}_gameplay_setting.navigation.json`,import.meta.url)));
 const chapters=c.markahan.venues.filter(v=>v.quarter===q);
 assert.equal(chapters.length,[5,5,7,7][q-1]);
 for(const chapter of chapters){
  const nav=new Navigation(data,chapter.days.flatMap(d=>d.interactions));
  for(const day of chapter.days){
   assert(nav.height(day.entry.x,day.entry.z)!==null,day.id+' entry on terrain');
   for(const i of day.interactions){assert(i.context.length>20,i.id+' contains real lesson evidence');assert(nav.route(day.entry,i.position,day.frontierZ).length,i.id+' reachable');}
   assert(nav.route(day.entry,day.destination,day.frontierZ).length,day.id+' completion reachable');
   const next=chapter.days[day.number];if(next)assert(nav.route(day.destination,next.entry,next.frontierZ).length,day.id+' next lesson reachable');
  }
 }
});
