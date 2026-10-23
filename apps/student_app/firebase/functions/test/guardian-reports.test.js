const {test}=require('node:test'),assert=require('node:assert/strict');
const {reportText,weekKey}=require('../src/guardian-reports');
test('weekly report dates use Manila week boundary',()=>{
 assert.equal(weekKey(new Date('2026-10-18T16:00:00Z')),'2026-10-19');
 assert.equal(weekKey(new Date('2026-10-18T15:59:00Z')),'2026-10-12');
});
test('reports distinguish quest progress from grades and include real supplied counts',()=>{
 const text=reportText('Synthetic Learner',{completedDays:2,xp:80,coins:4},{present:3,late:1});
 assert.match(text,/Completed quest days: 2/);assert.match(text,/present: 3, late: 1/);assert.match(text,/not a quiz grade/);
});
