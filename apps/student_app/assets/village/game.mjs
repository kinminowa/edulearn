import { TerritoryWorld } from './territory_world.mjs';

import { TouchController } from './touch_controller.mjs';

import {nextGameAction,pickTarget,finishGuidance,nextDestination,destinationAngle} from './gameplay_progression.mjs';

import { JourneyTransition } from './journey_transition.mjs';

import {renderActivity,updateActivity} from './learning_activity.mjs';

const $=id=>document.getElementById(id);

const send=data=>{const text=JSON.stringify(data);if(window.EduBridge)window.EduBridge.postMessage(text);else parent.postMessage(text,location.origin);};

let evidenceOpen=false;

let world,venue,state,ready=false,paused=false,appPaused=false,pageHidden=document.hidden,contextLost=false,question=null,pending=false,near=null,transition=null,arrivalFailed=false,finishing=false;
let pointerTargetId=null,pointerWaypoint=null,pointerOrigin=null;
function syncPause(){paused=appPaused||pageHidden||contextLost;controls.reset();}

const controls=new TouchController($('world'),$('stick'),$('knob'),interact,closeQuestion);

const position=()=>({x:world.player.position.x,z:world.player.position.z});

const distance=(a,b)=>Math.hypot(a.x-b.x,a.z-b.z);

const currentDay=()=>venue.days.find(d=>d.id===state.currentDayId);

function fail(message){$('loadText').textContent=message;$('loading').hidden=false;$('retry').hidden=false;}

$('retry').onclick=()=>location.reload();

const timeout=setTimeout(()=>{if(!ready)fail('The world could not finish loading. Please retry.');},30000);

function sync(next){state=next;world?.sync(state);pointerTargetId=null;const day=currentDay(),n=day.interactions.filter(i=>state.claims.includes(i.id)).length;$('level').textContent=`Level ${state.levelNumber || day.number} · ${venue.code}`;$('progress').textContent=`${n}/${day.interactions.length} discoveries`;$('balance').textContent=`${state.xp} XP · ${state.coins} coins · ${state.collectibles} treasures`;$('hint').textContent=finishGuidance(state,day)??(day.adventure?`${day.adventure.title} · ${(day.adventure.clues||[]).filter(c=>(state.explorationClues||[]).includes(c.id)).length}/${day.adventure.clues.length} clues`:day.title);$('journal').hidden=!day.adventure;}

function updateDestination(){
 const target=nextDestination(state,currentDay()),panel=$('destination');
 if(!target||question||evidenceOpen||transition||finishing){panel.hidden=true;return;}
 const at=position();
 if(target.id!==pointerTargetId||!pointerWaypoint||!pointerOrigin||distance(at,pointerOrigin)>1.2||distance(at,pointerWaypoint)<.75){
  pointerTargetId=target.id;pointerOrigin=at;
  try{
   const route=world.nav.route(at,target.position,state.frontier);
   pointerWaypoint=route.find(p=>distance(at,p)>.75)??target.position;
  }catch(_){pointerWaypoint=target.position;}
 }
 $('destinationArrow').style.transform=`rotate(${destinationAngle(at,pointerWaypoint,world.yaw)}rad)`;
 const metres=Math.ceil(distance(at,target.position));
 $('destinationDistance').textContent=`${metres} m`;
 panel.setAttribute('aria-label',`Next destination ${metres} metres`);
 panel.hidden=false;
}

function toast(text){$('toast').textContent=text;$('toast').hidden=false;clearTimeout(toast.timer);toast.timer=setTimeout(()=>$('toast').hidden=true,5000);}

async function initialize(data){

  if(ready)return;

  venue=data.venue;state=data.state;world=new TerritoryWorld($('world'));await world.load(venue,data.modelUrl);

  const day=currentDay();world.setPosition(state.pending?day.destination:day.entry);sync(state);ready=true;clearTimeout(timeout);$('loading').hidden=true;

  if(state.pending||state.completed.includes(state.currentDayId))showLevelComplete();else toast([day.gabay?.activity||day.adventure?.brief,venue.environment.settingNote,day.objective].filter(Boolean).join(' '));

}

function refreshHints(){

  if(question)updateActivity($('answers'),question,pending);

  const remaining=state.hintsRemaining??3;

  $('useHint').disabled=pending||!question||question.claimed||remaining===0;

  $('useHint').textContent=`Use a hint (${remaining}/3)`;

  $('hintStatus').textContent=remaining===0&&state.hintsRefillAt?` Hints refill ${new Date(state.hintsRefillAt).toLocaleString()}`:' Three hints, replenished 12 hours after first use.';

}

$('useHint').onclick=()=>{

  if(pending||!question)return;

  pending=true;$('close').disabled=true;refreshHints();send({type:'hint',id:question.id});

};

setInterval(()=>{if(question&&!pending){if(state.hintsRefillAt&&Date.now()>=state.hintsRefillAt)state.hintsRemaining=3;refreshHints();}},30000);

function openQuestion(data){

  question=data;pending=false;controls.reset();$('modal').hidden=false;$('rewardLabel').textContent=data.label;$('question').textContent=data.question.prompt;$('intro').textContent=data.context;$('feedback').textContent=data.claimed?'Already collected. You answered this one correctly.':'';$('continue').hidden=!data.claimed;$('close').disabled=false;$('answers').replaceChildren();

  $('gabayWords').replaceChildren();

  const helpLabel=document.createElement('small');helpLabel.textContent='Gabay · Chinese / English word help';$('gabayWords').append(helpLabel);

  for(const entry of data.gabayWords||[]){

    const button=document.createElement('button');button.textContent=entry.word;button.type='button';

    button.onclick=()=>{if(!pending)send({type:'gabay',word:entry.word});};

    $('gabayWords').append(button);

  }

  renderActivity($('answers'),data.question,answer=>{

    if(pending||question.claimed)return;pending=true;$('close').disabled=true;refreshHints();send({type:'attempt',id:data.id,answer});

  },message=>$('feedback').textContent=message);

  refreshHints();$('answers').querySelector('button,select')?.focus();

}

function finishDay(){if(finishing||transition||!state.readyToComplete||state.completed.includes(state.currentDayId))return;finishing=true;controls.reset();send({type:'finishDay',position:position()});}

function closeQuestion(){

  if(pending)return;if(evidenceOpen){evidenceOpen=false;$('evidenceModal').hidden=true;$('world').focus();return;}question=null;$('modal').hidden=true;send({type:'close'});$('world').focus();

  if(ready&&state.readyToComplete&&!state.completed.includes(state.currentDayId)&&distance(position(),currentDay().destination)<=2.4)finishDay();

}

$('close').onclick=closeQuestion;$('continue').onclick=closeQuestion;

function interact(){if(!ready||question||evidenceOpen||pending||transition||finishing||paused)return;if(near?.destination){finishDay();return;}if(near?.evidence){controls.reset();pending=true;send({type:'collectEvidence',id:near.id});return;}if(near){controls.reset();send({type:'interact',id:near.id,position:position()});}}

$('interact').onclick=interact;

$('askGabay').onclick=()=>{if(!pending)send({type:'gabay'});};
$('gabay').onclick=()=>{if(ready&&!pending&&!transition&&!finishing)send({type:'gabay'});};
$('journal').onclick=()=>{if(!pending&&!question&&!evidenceOpen)send({type:'journal'});};

$('evidenceClose').onclick=closeQuestion;

function sendArrival(){arrivalFailed=false;$('next').hidden=true;send({type:'arrive',dayId:state.pending.to,position:position()});}

function startTransition(){

  $('next').hidden=true;controls.reset();const next=venue.days.find(d=>d.id===state.pending.to);

  try {const route=world.nav.route(position(),next.entry,state.frontier);transition=new JourneyTransition(route,sendArrival);$('transition').textContent=`Day ${currentDay().number} complete → Day ${next.number}`;$('transition').hidden=false;$('interact').hidden=true;}

  catch(e){transition={phase:'error'};arrivalFailed=false;$('next').hidden=false;$('next').textContent='Retry journey';toast('Unable to follow this route. Your completed day is saved.');console.error(e);}

}

function showLevelComplete(){
  const action=nextGameAction(state);if(!action)return;
  $('transition').textContent=`Level ${state.levelNumber} complete!`;
  $('transition').hidden=false;$('next').textContent=action.label;$('next').hidden=false;
}
$('next').onclick=()=>{
  if(arrivalFailed){sendArrival();return;}
  if(transition&&transition.phase!=='error')return;
  const action=nextGameAction(state);if(!action)return;
  if(action.type==='walk')startTransition();
  else {controls.reset();$('next').hidden=true;send({type:action.type});}
};

async function receive(data){

  try {

    if(data.type==='init')await initialize(data);

    else if(data.type==='pause'){appPaused=data.value===true;syncPause();}

    else if(data.type==='evidenceResult'){

      pending=false;sync(data.state);if(data.clue){evidenceOpen=true;controls.reset();$('evidenceTitle').textContent=data.clue.title;$('evidenceBody').textContent=data.clue.body;const all=currentDay().adventure.clues.every(c=>(state.explorationClues||[]).includes(c.id));$('evidenceStamp').textContent=all?'Explorer stamp earned! Your lesson clues are saved.':'Saved in your explorer journal.';$('evidenceModal').hidden=false;$('evidenceClose').focus();}

    }

    else if(data.type==='gabayDirection'){
      if(question||evidenceOpen)closeQuestion();
      const target=nextDestination(state,currentDay());
      if(target&&!transition){pointerTargetId=null;updateDestination();toast(`Follow the pointer to ${target.label}. You control your character.`);}
    }
    else if(data.type==='question')openQuestion(data);

    else if(data.type==='hintResult'){

      pending=false;$('close').disabled=false;sync(data.state);question.eliminated=data.eliminated;question.revealed=data.revealed;

      $('feedback').textContent=question.question.type==='match'||question.question.type==='order'?'Isang tamang ugnayan o puwesto ang ipinakita. Balikan ang tala.':'One incorrect choice has been removed. Read the remaining choices carefully.';refreshHints();

    }

    else if(data.type==='result'){

      pending=false;$('close').disabled=false;sync(data.state);

      if(data.correct){question.claimed=true;$('feedback').textContent=(data.alreadyClaimed?'Already collected. ':`Correct! +${data.grants.xp||0} XP · +${data.grants.coins||0} coin. `)+(data.explanation||'');$('continue').hidden=false;const o=world.objects.find(o=>o.id===data.id);if(o)o.burst=2;$('continue').focus();}

      else{$('feedback').textContent='Hindi pa tama. '+(data.gabayHint||'Balikan ang tala, suriin ang mga ugnayan, at subukang muli.');}

      refreshHints();

    } else if(data.type==='dayComplete'){

      finishing=false;sync(data.state);if(data.recap)toast(data.recap);

      showLevelComplete();


    } else if(data.type==='arrived'){

      sync(data.state);transition=null;arrivalFailed=false;controls.reset();$('transition').hidden=true;$('next').hidden=true;if(state.completed.includes(state.currentDayId))showLevelComplete();toast(currentDay().gabay?.activity||currentDay().objective);

    } else if(data.type==='error'){

      pending=false;finishing=false;$('close').disabled=false;

      if(data.operation==='arrive'){arrivalFailed=true;$('next').textContent='Retry saving arrival';$('next').hidden=false;}

      else if(data.operation==='nextLevel'){showLevelComplete();toast(data.message);}

      else if(question){$('feedback').textContent=data.message;refreshHints();}

      else toast(data.message);

    }

  }catch(e){console.error(e);fail('The world could not load. Your saved progress has not been cleared.');}

}

window.eduVillage={receive,snapshot:()=>({ready,position:world?.player?.position.toArray(),day:state?.currentDayId,frontier:state?.frontier,completed:state?.completed,claims:state?.claims,pending:state?.pending,transition:transition?.phase,near:near?.id,question:question?.id,paused,guidance:world?.guide?world.guideTarget:null,frames:world?.frames,characterClips:world?.characterClips,characterMotion:world?.characterMotion})};

window.addEventListener('message',e=>{if(e.source===parent&&e.origin===location.origin&&typeof e.data==='string'){try{receive(JSON.parse(e.data));}catch{}}});

document.addEventListener('visibilitychange',()=>{pageHidden=document.hidden;syncPause();});

$('world').addEventListener('webglcontextlost',e=>{e.preventDefault();contextLost=true;syncPause();fail('3D graphics paused. Retry to resume your saved journey.');});

const touchDevice=matchMedia('(pointer: coarse)').matches;
let last=performance.now(),lastSceneFrame=0,lastSceneActivity=last,previousYaw=0,previousPitch=0;

function frame(now){

  requestAnimationFrame(frame);const dt=Math.min((now-last)/1000,.05);last=now;if(!ready||paused)return;

  controls.locked=paused||evidenceOpen||!!question||!!transition||pending||finishing;

  let animation={moving:false,jump:0,cinematic:!!transition};

  if(!paused&&transition&&transition.phase!=='error'){

    const current=transition;Object.assign(animation,current.update(dt,world.player.position));if(current.heading!==undefined)world.player.rotation.y=current.heading;

  }else if(!controls.locked){

    const m=controls.movement();if(Math.hypot(m.x,m.z)>.08){const before=position();world.nav.move(world.player.position,m.x*m.speed*dt,m.z*m.speed*dt,state.frontier);animation.moving=distance(before,position())>.001;world.player.rotation.y=Math.atan2(m.x,m.z);}

  }

  world.yaw=controls.yaw;world.pitch=controls.pitch;
  updateDestination();

  near=null;

  if(!controls.locked){

    const day=currentDay();

    near=pickTarget({state,day,items:[...day.interactions,...(world.evidenceObjects||[]).filter(o=>o.group.visible)],at:position(),distance});

    if(state.venueComplete&&distance(position(),day.destination)<=2.4){$('next').textContent='Venue complete · Journey map';$('next').hidden=false;}

  }

  $('interact').hidden=!near;if(near)$('interact').textContent=near.destination?near.label:near.label;

  const cameraMoving=Math.abs(world.yaw-previousYaw)+Math.abs(world.pitch-previousPitch)>.0001;
  previousYaw=world.yaw;previousPitch=world.pitch;
  if(animation.moving||transition||cameraMoving)lastSceneActivity=now;
  // Keep the scene still behind lesson overlays and spend fewer GPU frames on
  // the idle animation. Phone GPUs cannot hold 60 fps on the quarter worlds and
  // queued frames then stall for ~100 ms, so touch devices also cap movement at
  // a steady 30 fps. The 4 ms slack keeps vsync jitter from dropping to 20 fps.
  if(question||evidenceOpen)return;
  const activeScene=now-lastSceneActivity<500;
  if((!activeScene||touchDevice)&&now-lastSceneFrame<1000/30-4)return;
  const sceneDt=Math.min((now-lastSceneFrame)/1000,.05);
  lastSceneFrame=now;
  world.render(sceneDt,animation,activeScene);

}

requestAnimationFrame(frame);send({type:'ready'});





