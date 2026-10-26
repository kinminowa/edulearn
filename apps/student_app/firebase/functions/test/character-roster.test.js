const {test}=require('node:test'),assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {initial,applyAction}=require('../src/progress');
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
