import test from 'node:test';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
import {createEngine,catalogForGrade,publicCatalog} from '../functions/_shared/engine.mjs';
const require=createRequire(import.meta.url);
const original=require('../../apps/student_app/firebase/functions/src/grade-quests.js');
const originalProgress=require('../../apps/student_app/firebase/functions/src/progress.js');

test('Edge bundle preserves the existing grade catalogs, initial state and server action behavior',()=>{
  for(const grade of [4,5,6]) {
    const catalog=catalogForGrade(grade),reference=original.catalogForGrade(grade);
    assert.deepEqual(catalog,reference);
    const engine=createEngine(catalog),old=originalProgress.createEngine(reference);
    assert.deepEqual(engine.initial('Synthetic'),old.initial('Synthetic'));
    const state=engine.initial('Synthetic');
    const result=engine.applyAction(state,'chooseCharacter',{id:'andres'},12345);
    assert.deepEqual(result,old.applyAction(state,'chooseCharacter',{id:'andres'},12345));
    assert.throws(()=>engine.applyAction(state,'chooseCharacter',{id:'rizal'},12345),/still locked/);
    assert.throws(()=>engine.applyAction(state,'completeDay',{},12345));
    const redacted=publicCatalog(catalog);
    for(const venue of redacted.markahan.venues)for(const day of venue.days)for(const interaction of day.interactions) {
      assert.equal(interaction.question.answerKeyRedacted,true);
      assert.equal(interaction.question.explanation,undefined);
      assert.equal(interaction.question.correctOrder,undefined);
    }
  }
});
