// Runs the rules tests. Reuses a Firestore emulator that is already listening
// (e.g. tools/start-local.ps1; the tests use their own project ID, so local demo
// data is untouched); otherwise starts one with emulators:exec. On Windows the
// CLI leaves the Java emulator running after exec, so it is stopped here.
const net=require('node:net'),path=require('node:path'),{spawnSync,execSync}=require('node:child_process');
const ownedRuntime=require('./owned-runtime.cjs');
const host='127.0.0.1',port=8080,here=path.resolve(__dirname,'..');
const tests='node --test rules/*.test.js';
const listening=()=>new Promise(done=>{const s=net.connect(port,host,()=>{s.destroy();done(true);});s.on('error',()=>done(false));});
const listenerPids=()=>{
 try{return [...new Set(execSync('netstat -ano -p tcp',{encoding:'utf8'}).split(/\r?\n/)
  .filter(l=>/LISTENING/.test(l)&&l.trim().split(/\s+/)[1]?.endsWith(`:${port}`)).map(l=>l.trim().split(/\s+/).at(-1)))];}
 catch{return [];}
};
(async()=>{
 if(await listening()){
  console.log(`Using the Firestore emulator already running on ${host}:${port}.`);
  process.exit(spawnSync(tests,{cwd:here,shell:true,stdio:'inherit',env:{...process.env,FIRESTORE_EMULATOR_HOST:`${host}:${port}`}}).status??1);
 }
 const run=spawnSync(`firebase emulators:exec --config ../../../../firebase.json --project demo-edulearn --only firestore "${tests}"`,{cwd:here,shell:true,stdio:'inherit'});
 if(process.platform==='win32')for(const pid of listenerPids()){
   if(!/^\d+$/.test(pid))continue;
   const inspection=spawnSync('powershell.exe',['-NoProfile','-NonInteractive','-Command',
     `Get-CimInstance Win32_Process -Filter 'ProcessId=${pid}' | Select-Object Name,CommandLine | ConvertTo-Json -Compress`],
     {encoding:'utf8',windowsHide:true});
   let candidate;try{candidate=JSON.parse(inspection.stdout?.replace(/^\uFEFF/,''));}catch{continue;}
   if(inspection.status===0&&ownedRuntime(candidate))spawnSync('taskkill',['/PID',pid,'/T','/F'],{stdio:'ignore',windowsHide:true});
 }
 process.exit(run.status??1);
})();
