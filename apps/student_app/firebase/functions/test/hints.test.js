'use strict';
const {test}=require('node:test');
const assert=require('node:assert/strict');
const {initial,applyAction,days}=require('../src/progress');
test('three server-authoritative hints persist and refill at twelve hours',()=>{
 const interaction=days[0].interactions[0], start=1000000;
 let state=initial();
 for(let n=0;n<3;n++) {
   state=applyAction(state,'useHint',{id:interaction.id,now:9e15},start+n).state;
   assert.equal(state.hints.remaining,2-n);
   assert.notEqual(state.hints.lastHint.eliminatedIndex,interaction.question.correctIndex);
 }
 assert.equal(state.hints.refillAt,start+43200000);
 const next=days[0].interactions[1];
 assert.throws(()=>applyAction(state,'useHint',{id:next.id},start+43199999),/three hints/);
 state=applyAction(state,'useHint',{id:next.id},start+43200000).state;
 assert.equal(state.hints.remaining,2);
 assert.equal(state.hints.refillAt,start+86400000);
});
test('hints reject locked or already-completed activities without mutating state',()=>{
 const state=initial(),i=days[0].interactions[0];
 assert.throws(()=>applyAction(state,'useHint',{id:days[1].interactions[0].id}),/unavailable/);
 const completed=applyAction(state,'answerLearning',{id:i.id,choice:i.question.correctIndex}).state;
 assert.throws(()=>applyAction(completed,'useHint',{id:i.id}),/unavailable/);
 assert.equal(state.hints,undefined);
});
