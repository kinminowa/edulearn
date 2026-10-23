import assert from 'node:assert/strict';
import {responseFrom,structuredQuestion} from '../assets/village/learning_activity.mjs';
assert.deepEqual(responseFrom(['2','0','1'],3),[2,0,1]);
for(const values of [['','',''],['0','0','1'],['0','1','3'],['0','1']])assert.throws(()=>responseFrom(values,3));
assert.equal(structuredQuestion({type:'match'}),true);assert.equal(structuredQuestion({type:'order'}),true);assert.equal(structuredQuestion({}),false);
console.log('PASS: matching/ordering submissions require a complete permutation.');
