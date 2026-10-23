'use strict';
function structured(q){return q.type==='match'||q.type==='order';}
function checkResponse(q,response){
 if(structured(q)){
  if(!Array.isArray(response)||response.length!==q.answers.length||
    response.some(n=>!Number.isInteger(n)||n<0||n>=q.answers.length)||new Set(response).size!==response.length)
   throw Error('Choose every item exactly once.');
  return response.every((n,index)=>n===q.correctOrder[index]);
 }
 if(!Number.isInteger(response)||response<0||response>=q.answers.length)throw Error('Invalid answer.');
 return response===q.correctIndex;
}
module.exports={structured,checkResponse};
