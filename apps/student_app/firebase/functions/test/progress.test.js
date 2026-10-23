const { test } = require('node:test');
const assert = require('node:assert/strict');
const { initial, applyAction, days, summarize } = require('../src/progress');
test('wrong answers award nothing; repeated correct answers award only once', () => {
  const i = days[0].interactions[0];
  let p = initial('Ana');
  const wrong = (i.question.correctIndex + 1) % i.question.answers.length;
  assert.equal(applyAction(p, 'answerLearning', {id:i.id, choice:wrong}).correct, false);
  assert.deepEqual(summarize(p).xp, 0);
  p = applyAction(p, 'answerLearning', {id:i.id, choice:i.question.correctIndex}).state;
  const first = summarize(p);
  p = applyAction(p, 'answerLearning', {id:i.id, choice:i.question.correctIndex}).state;
  assert.deepEqual(summarize(p), first);
});
test('five-day journey preserves transition, prerequisites and original totals', () => {
  let p = initial('Ana');
  assert.throws(() => applyAction(p, 'selectDay', {id:days[1].id}), /locked/);
  assert.throws(() => applyAction(p, 'completeDay'), /discoveries/);
  for(let n=0;n<5;n++){
    for(const i of days[n].interactions) p=applyAction(p,'answerLearning',{id:i.id,choice:i.question.correctIndex}).state;
    p=applyAction(p,'completeDay').state;
    if(n<4){assert.equal(p.journey.pending.to,days[n+1].id);p=applyAction(p,'arriveDay',{id:days[n+1].id}).state;}
  }
  assert.equal(summarize(p).completedDays,5);
  assert.equal(summarize(p).xp,195);
  assert.equal(summarize(p).coins,12);
  assert.equal(summarize(p).collectibles,5);
  assert.throws(()=>applyAction(p,'selectDay',{id:days[5].id}),/unavailable/);
});
test('clients cannot submit replacement snapshots, skip arrival, or invent rewards',()=>{
  const p=initial();
  assert.throws(()=>applyAction(p,'save',{xp:99999}),/Unsupported/);
  assert.throws(()=>applyAction(p,'arriveDay',{id:days[1].id}),/arrival/);
  assert.throws(()=>applyAction(p,'answerLearning',{id:'invented',choice:0}),/locked/);
  assert.throws(()=>applyAction(p,'chooseCharacter',{id:'admin'}),/Unknown/);
});
