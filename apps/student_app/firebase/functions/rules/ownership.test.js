const {test}=require('node:test'),assert=require('node:assert/strict'),owned=require('./owned-runtime.cjs');
test('cleanup recognizes only this demo Firestore Java runtime',()=>{
  assert.equal(owned({Name:'java.exe',CommandLine:'java -jar cloud-firestore-emulator-v1.jar --port 8080 --project_id demo-edulearn --rules file'}),true);
});
test('cleanup leaves unrelated, other-project and unavailable processes alone',()=>{
  for(const process of [null,{}, {Name:'node.exe',CommandLine:'node server.js'},
    {Name:'java.exe',CommandLine:'java -jar cloud-firestore-emulator-v1.jar --project_id demo-other'},
    {Name:'java.exe',CommandLine:'java -jar cloud-firestore-emulator-v1.jar --project_id demo-edulearn-other'},
    {Name:'java.exe',CommandLine:'java unrelated.jar'}])assert.equal(owned(process),false);
});
