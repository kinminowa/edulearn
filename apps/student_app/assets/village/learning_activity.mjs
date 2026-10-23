/** Accessible native select controls keep matching/order usable on Android touch
 * and keyboard. Answer keys stay in Flutter/local preview or the trusted server. */
export function structuredQuestion(question){return question.type==='match'||question.type==='order';}
export function responseFrom(values,count){
 const selected=values.map(v=>v===''?NaN:Number(v));
 if(selected.length!==count||selected.some(n=>!Number.isInteger(n)||n<0||n>=count)||new Set(selected).size!==count)
  throw Error('Piliin ang bawat sagot nang isang beses.');
 return selected;
}
export function renderActivity(container,question,submit,feedback){
 container.replaceChildren();
 if(!structuredQuestion(question)){
  question.answers.forEach((answer,index)=>{const b=document.createElement('button');b.textContent=answer;b.type='button';b.onclick=()=>submit(index);container.append(b);});
  return;
 }
 const group=document.createElement('div');group.className='structured-activity';
 question.answers.forEach((_,slot)=>{
  const label=document.createElement('label');label.textContent=question.type==='match'?question.prompts[slot]:`Hakbang ${slot+1}`;
  const select=document.createElement('select');select.dataset.slot=slot;select.setAttribute('aria-label',label.textContent);
  const empty=document.createElement('option');empty.value='';empty.textContent='Pumili ng sagot';select.append(empty);
  question.answers.forEach((text,index)=>{const option=document.createElement('option');option.value=index;option.textContent=text;select.append(option);});
  label.append(select);group.append(label);
 });
 const button=document.createElement('button');button.type='button';button.className='submit-activity';button.textContent='Suriin ang aking sagot';
 button.onclick=()=>{try{submit(responseFrom([...group.querySelectorAll('select')].map(s=>s.value),question.answers.length));}catch(e){feedback(e.message);}};
 group.append(button);container.append(group);
}
export function updateActivity(container,data,pending){
 if(structuredQuestion(data.question)){
  for(const select of container.querySelectorAll('select')){
   const hint=(data.revealed||[]).find(r=>r.slot===Number(select.dataset.slot));
   if(hint)select.value=hint.answerIndex;
   select.disabled=pending||data.claimed||!!hint;
  }
  const submit=container.querySelector('.submit-activity');if(submit)submit.disabled=pending||data.claimed;
 }else{
  for(const [index,b] of [...container.children].entries()){
   const eliminated=(data.eliminated||[]).includes(index);b.disabled=pending||data.claimed||eliminated;b.style.opacity=eliminated?'.4':'';
  }
 }
}
