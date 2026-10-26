import {test} from 'node:test';
import assert from 'node:assert/strict';
import {nextGameAction} from '../assets/village/gameplay_progression.mjs';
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
