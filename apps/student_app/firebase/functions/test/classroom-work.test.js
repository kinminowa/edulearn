const {test}=require('node:test'),assert=require('node:assert/strict');
const {grade}=require('../src/classroom-work');
test('quiz grading uses teacher answer keys and weighted points',()=>{
 const q=[{type:'multipleChoice',choices:['A','B'],correctIndex:1,points:3},{type:'shortAnswer',answer:'Pilipinas',points:2}];
 assert.deepEqual(grade(q,[1,' PILIPINAS ']),{score:5,maxScore:5});
 assert.deepEqual(grade(q,[0,'Other']),{score:0,maxScore:5});
 assert.throws(()=>grade(q,[9,'Pilipinas']),/valid answer/);
 assert.throws(()=>grade(q,[1]),/every question/);
});
