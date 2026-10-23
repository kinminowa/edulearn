const {test}=require('node:test'),assert=require('node:assert/strict');
const {grade,canRetake,workSummary}=require('../src/classroom-work');
const at=ms=>({toMillis:()=>ms});
test('retakes: auto-graded quizzes within the attempt limit and due date',()=>{
 const now=Date.UTC(2026,9,23),quiz={type:'quiz',attempts:2,dueDate:at(now+86400000)};
 assert.equal(canRetake(quiz,null,now),false,'nothing turned in yet');
 assert.equal(canRetake(quiz,{attemptCount:1},now),true);
 assert.equal(canRetake(quiz,{attemptCount:2},now),false,'limit reached');
 assert.equal(canRetake(quiz,{attemptCount:2,extraAttempts:1},now),true,'teacher reopened');
 assert.equal(canRetake({...quiz,attempts:undefined},{},now),false,'default is one attempt');
 assert.equal(canRetake({...quiz,dueDate:at(now-1)},{attemptCount:1},now),false,'past due');
 assert.equal(canRetake({...quiz,dueDate:at(now-1),allowLate:true},{attemptCount:1},now),true);
 assert.equal(canRetake({...quiz,dueDate:null},{attemptCount:1},now),true,'no due date');
 assert.equal(canRetake({...quiz,type:'activity'},{attemptCount:1},now),false,'text activities are teacher-graded');
 assert.equal(canRetake({...quiz,autoGrade:false},{attemptCount:1},now),false);
 const s=workSummary('w',quiz,{attemptCount:1,status:'returned',score:3,maxScore:5},now);
 assert.deepEqual([s.attemptsUsed,s.attemptsAllowed,s.canRetake,s.score],[1,2,true,3]);
});
test('quiz grading uses teacher answer keys and weighted points',()=>{
 const q=[{type:'multipleChoice',choices:['A','B'],correctIndex:1,points:3},{type:'shortAnswer',answer:'Pilipinas',points:2}];
 assert.deepEqual(grade(q,[1,' PILIPINAS ']),{score:5,maxScore:5});
 assert.deepEqual(grade(q,[0,'Other']),{score:0,maxScore:5});
 assert.throws(()=>grade(q,[9,'Pilipinas']),/valid answer/);
 assert.throws(()=>grade(q,[1]),/every question/);
});
