import {test} from 'node:test';
import assert from 'node:assert/strict';
import {nextGameAction,pickTarget,finishGuidance,nextDestination,destinationAngle} from '../assets/village/gameplay_progression.mjs';
test('Next waits for completion, walks pending arrivals and loads the next group',()=>{
 const s={currentDayId:'level-5',completed:[],levelNumber:5};
 assert.equal(nextGameAction(s),null);
 s.completed.push(s.currentDayId);
 s.nextLevel='level-6';
 assert.deepEqual(nextGameAction(s),{type:'nextLevel',label:'Next · Level 6'});
 s.pending={from:'level-5',to:'level-6'};
 assert.deepEqual(nextGameAction(s),{type:'walk',label:'Next · Level 6'});
});
test('Quarter and year ends return to map instead of silently changing quarter',()=>{
 const s={currentDayId:'level-25',completed:['level-25'],levelNumber:25};
 assert.deepEqual(nextGameAction(s),{type:'map',label:'Markahan complete · Journey map'});
 s.yearComplete=true;
 assert.deepEqual(nextGameAction(s),{type:'map',label:'AP Explorer · Journey map'});
});

// Level 1 (pcc6.q1.c1.d1) geometry: the fisher stands 3.06 units from the
// finish point, inside his own 2.1 radius but outside the 2.4 finish radius.
const distance=(a,b)=>Math.hypot(a.x-b.x,a.z-b.z);
const day={id:'pcc6.q1.c1.d1',number:1,destination:{x:23,z:21.2}};
const fisher={id:'fisher',kind:'npc',label:'Mapa at mga simbolo',position:{x:22.4,z:18.2},radius:2.1};
const chest={id:'shore',kind:'chest',position:{x:24.2,z:19.4},radius:2.1};
const byFisher={x:22.4,z:18.6};
test('An answered character no longer hides the finish once the level is ready',()=>{
 const ready={readyToComplete:true,claims:['fisher','shore'],completed:[]};
 assert.equal(pickTarget({state:ready,day,items:[fisher,chest],at:byFisher,distance}),undefined);
 assert.deepEqual(pickTarget({state:ready,day,items:[fisher,chest],at:{x:23,z:20.4},distance}),
  {id:day.id,destination:true,label:'Finish Day 1'});
});
test('Before the level is ready, characters stay available to talk to again',()=>{
 const partway={readyToComplete:false,claims:['fisher'],completed:[]};
 assert.equal(pickTarget({state:partway,day,items:[fisher,chest],at:byFisher,distance}).id,'fisher');
 assert.equal(pickTarget({state:partway,day,items:[fisher,chest],at:{x:24.2,z:19.6},distance}).id,'shore');
});
test('Finish guidance appears only while the level is ready and unfinished',()=>{
 assert.equal(finishGuidance({readyToComplete:false,completed:[]},day),null);
 assert.match(finishGuidance({readyToComplete:true,completed:[]},day),/Walk to the Day 1 marker to finish/);
 assert.equal(finishGuidance({readyToComplete:true,completed:[day.id]},day),null);
});

test('The pointer advances from unclaimed interaction to the finish marker',()=>{
 const level={...day,interactions:[fisher,chest]};
 const state={claims:[],completed:[],readyToComplete:false};
 assert.equal(nextDestination(state,level)?.id,'fisher');
 state.claims.push('fisher');
 assert.equal(nextDestination(state,level)?.id,'shore');
 state.claims.push('shore');
 assert.equal(nextDestination(state,level),null);
 state.readyToComplete=true;
 assert.equal(nextDestination(state,level)?.id,day.id);
 state.completed.push(day.id);
 assert.equal(nextDestination(state,level),null);
});

test('The single pointer rotates with camera yaw and world bearing',()=>{
 const from={x:0,z:0};
 const close=(actual,expected)=>assert.ok(Math.abs(actual-expected)<1e-9);
 close(destinationAngle(from,{x:0,z:-1},0),0);
 close(destinationAngle(from,{x:1,z:0},0),Math.PI/2);
 close(destinationAngle(from,{x:-1,z:0},Math.PI/2),0);
});

test('The pointer uses a one-way arrow, not a rotationally symmetric glyph',async()=>{
 // A rotated equilateral triangle looks the same every 120°, so a correctly
 // rotated ▲ can appear to point somewhere else entirely.
 const {readFile}=await import('node:fs/promises');
 const html=await readFile(new URL('../assets/village/index.html',import.meta.url),'utf8');
 const arrow=html.match(/<span id="destinationArrow"[^>]*>([\s\S]*?)<\/span>/)?.[1]??'';
 assert.doesNotMatch(arrow,/[▲△▴▵⏶]/);
 assert.match(arrow,/<svg[\s\S]*<path d="M20 3 L36 36 L20 27 L4 36 Z"/);
});
