const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {initial,applyAction,summarize,days,unlockRules}=require('../src/progress');
// A student who has finished every day: all heroes are unlocked (ST-08 server-side unlock rules).
// Uses a 120-day grade curriculum (the default legacy curriculum has only 25 days, below Level 35-85).
const grade5=require('../src/progress').createEngine(require('../src/grade-quests').catalogForGrade(5));
const finished=name=>{const s=grade5.initial(name);s.journey.completed=grade5.days.map(d=>d.id);return s;};
const afterDays=(n,name='QA')=>{const s=initial(name);s.journey.completed=days.slice(0,n).map(d=>d.id);return s;};
test('every selectable Home character is accepted and retained by the server engine',()=>{
  const home=fs.readFileSync(path.resolve(__dirname,'../../../lib/features/home/characters.dart'),'utf8');
  const ids=[...home.matchAll(/HomeCharacter\(\s*'([^']+)'/g)].map(m=>m[1]);
  assert.equal(ids.length,18);
  for(const id of ids){
    let state=grade5.applyAction(finished('QA'),'chooseCharacter',{id}).state;
    state=grade5.applyAction(JSON.parse(JSON.stringify(state)),'setName',{name:'QA restored'}).state;
    assert.equal(state.characterId,id);
  }
  assert.throws(()=>applyAction(initial('QA'),'chooseCharacter',{id:'missing'}),/Unknown character/);
});
test('characters a student has used stay owned after switching and after a grade change',()=>{
  const {migrateState}=require('../src/grade-quests');
  let state=afterDays(4); // Level 5: Rizal (Level 3) and Emilio Jacinto (Level 5) are unlocked
  assert.deepEqual(summarize(state).ownedCharacters,['andres'],'the default is always owned');
  for(const id of ['rizal','emilio_jacinto','andres'])state=applyAction(state,'chooseCharacter',{id}).state;
  assert.equal(state.characterId,'andres');
  assert.deepEqual(state.ownedCharacters,['andres','rizal','emilio_jacinto']);
  state=applyAction(state,'chooseCharacter',{id:'rizal'}).state;
  assert.equal(state.characterId,'rizal');
  const moved=migrateState({...state,trackId:'other-track'},{...require('../src/grade-quests').catalogForGrade(5)});
  assert.equal(moved.characterId,'rizal');
  assert.deepEqual(moved.ownedCharacters,['andres','rizal','emilio_jacinto']);
  const legacy=summarize({...initial('Legacy'),characterId:'gabriela'});
  assert.deepEqual(legacy.ownedCharacters,['andres','gabriela'],'existing choices are kept for students saved before this build');
});

test('ST-08: locked heroes are refused by the server until their unlock rule is met',()=>{
  assert.throws(()=>applyAction(initial('QA'),'chooseCharacter',{id:'melchora'}),/still locked/);
  assert.throws(()=>applyAction(afterDays(1),'chooseCharacter',{id:'rizal'}),/still locked/,'Level 2 is below Level 3');
  assert.equal(applyAction(afterDays(2),'chooseCharacter',{id:'rizal'}).state.characterId,'rizal','Level 3 unlocks Rizal');
  assert.equal(applyAction(initial('QA'),'chooseCharacter',{id:'andres'}).state.characterId,'andres','default is always open');
  const q1=days.filter(d=>(d.venue.quarter||1)===1).map(d=>d.id);
  const partQ1=initial('QA');partQ1.journey.completed=q1.slice(0,-1);
  assert.throws(()=>applyAction(partQ1,'chooseCharacter',{id:'emilio_aguinaldo'}),/still locked/,'Q1 not finished');
  const fullQ1=initial('QA');fullQ1.journey.completed=q1;
  assert.equal(applyAction(fullQ1,'chooseCharacter',{id:'emilio_aguinaldo'}).state.characterId,'emilio_aguinaldo','Finish Q1');
  assert.equal(applyAction({...initial('Legacy'),characterId:'gabriela'},'chooseCharacter',{id:'gabriela'}).state.characterId,'gabriela',
    'a hero already owned stays selectable');
});
test('ST-08: server unlock rules match the app (characters.dart)',()=>{
  const home=fs.readFileSync(path.resolve(__dirname,'../../../lib/features/home/characters.dart'),'utf8');
  const kinds={defaultCharacter:'default',level:'level',quarterComplete:'quarter',reward:'reward'};
  const app=Object.fromEntries([...home.matchAll(/HomeCharacter\(\s*'([^']+)',\s*'[^']*',\s*CharacterUnlockType\.(\w+),\s*([\w']+)/g)]
    .map(([,id,kind,value])=>[id,kind==='defaultCharacter'?['default']:[kinds[kind],kind==='reward'?value.replace(/'/g,''):Number(value)]]));
  assert.equal(Object.keys(app).length,18);
  assert.deepEqual(unlockRules,app);
});
