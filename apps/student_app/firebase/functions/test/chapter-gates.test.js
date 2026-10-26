'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {gateForAction,checkChapterGate}=require('../src/chapter-gates');
const {catalogForGrade}=require('../src/grade-quests');
test('AUD-001: clue collection obeys teacher chapter gates in every grade',async()=>{
 for(const grade of [4,5,6]){
  const venue=catalogForGrade(grade).markahan.venues[0];
  const state={journey:{currentDayId:venue.days[0].id}};
  assert.equal(gateForAction(state,'collectEvidence',{}),venue.id);
  const tx={get:async()=>({data:()=>({locked:true})})};
  const db={doc:path=>path};
  await assert.rejects(checkChapterGate(tx,db,{classId:'synthetic'},state,'collectEvidence',{}),/locked this chapter/);
  await checkChapterGate({get:async()=>({data:()=>({locked:false})})},db,{classId:'synthetic'},state,'collectEvidence',{});
 }
});
