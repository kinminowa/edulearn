const fs=require('node:fs'),path=require('node:path'),vm=require('node:vm'),assert=require('node:assert/strict');
for(const app of ['teacher_web','admin_web','student_app']) {
 const html=fs.readFileSync(path.resolve(__dirname,`../apps/${app}/web/index.html`),'utf8');
 const script=[...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m=>m[1]).find(s=>s.includes('var originKey'));
 assert.ok(script,`${app} includes loopback bootstrap fix`);
 function run(host,origin,blocked=false) {
   const data=new Map([['[DEFAULT]-firebaseEmulatorOrigin',origin],['firebase.auth.session','keep-session']]);
   vm.runInNewContext(script,{window:{location:{hostname:host},sessionStorage:{getItem:k=>{if(blocked)throw Error('blocked');return data.get(k);},removeItem:k=>data.delete(k)}}});
   assert.equal(data.get('firebase.auth.session'),'keep-session');return data;
 }
 assert.equal(run('127.0.0.1','http://127.0.0.1:9099').has('[DEFAULT]-firebaseEmulatorOrigin'),false);
 assert.equal(run('localhost','http://127.0.0.1:9099').has('[DEFAULT]-firebaseEmulatorOrigin'),false);
 assert.equal(run('school.example','http://127.0.0.1:9099').has('[DEFAULT]-firebaseEmulatorOrigin'),false);
 assert.equal(run('127.0.0.1','http://another-host:9099').has('[DEFAULT]-firebaseEmulatorOrigin'),true);
 run('127.0.0.1','http://127.0.0.1:9099',true);
}
console.log('Bootstrap checks passed for all three apps: stale loopback marker removed, credentials and other origins preserved, blocked storage tolerated.');
