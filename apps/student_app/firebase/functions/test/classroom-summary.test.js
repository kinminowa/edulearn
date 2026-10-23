const {test}=require('node:test'),assert=require('node:assert/strict');
const {workSummary}=require('../src/classroom-work');
const timestamp=n=>({toMillis:()=>n});
test('classwork status uses server time and preserves final returned feedback',()=>{
 const work={title:'Quiz',type:'quiz',dueDate:timestamp(100),points:10,showScoreImmediately:false};
 assert.equal(workSummary('w',work,null,99).status,'Assigned');
 assert.equal(workSummary('w',work,null,101).status,'Missing');
 const hidden=workSummary('w',work,{status:'pending',score:8,privateFeedback:'hidden'},101);
 assert.equal(hidden.status,'Turned in');assert.equal(hidden.score,null);assert.equal(hidden.feedback,'');
 assert.equal(workSummary('w',{...work,showScoreImmediately:true},{status:'pending',score:8},101).score,null,'teacher draft grades stay private');
 const returned=workSummary('w',work,{status:'returned',score:8,privateFeedback:'Well done'},101);
 assert.equal(returned.status,'Returned');assert.equal(returned.score,8);assert.equal(returned.feedback,'Well done');
 assert.equal(returned.questions,undefined);assert.equal(returned.correctIndex,undefined);
});
