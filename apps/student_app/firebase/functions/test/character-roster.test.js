const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {initial,applyAction,summarize}=require('../src/progress');
test('every selectable Home character is accepted and retained by the server engine',()=>{
  const home=fs.readFileSync(path.resolve(__dirname,'../../../lib/features/home/characters.dart'),'utf8');
  const ids=[...home.matchAll(/HomeCharacter\(\s*'([^']+)'/g)].map(m=>m[1]);
  assert.equal(ids.length,18);
  for(const id of ids){
    let state=applyAction(initial('QA'),'chooseCharacter',{id}).state;
    state=applyAction(JSON.parse(JSON.stringify(state)),'setName',{name:'QA restored'}).state;
    assert.equal(state.characterId,id);
  }
  assert.throws(()=>applyAction(initial('QA'),'chooseCharacter',{id:'missing'}),/Unknown character/);
});
test('characters a student has used stay owned after switching and after a grade change',()=>{
  const {migrateState}=require('../src/grade-quests');
  let state=initial('QA');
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
