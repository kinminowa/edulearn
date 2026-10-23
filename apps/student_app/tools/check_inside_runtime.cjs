/* Isolated diagnostic: actual game renderer and controls, synthetic progress. */
const fs=require('node:fs'),path=require('node:path'),http=require('node:http'),{spawn}=require('node:child_process');
const root=path.resolve(__dirname,'..'),out=path.resolve(root,'../../..'),q=Number(process.argv[2]||2);
if(![1,2,3,4].includes(q))throw Error('Quarter 1–4 required');
const scratch=path.resolve(out,`../work/inside-browser-${q}`);fs.mkdirSync(scratch,{recursive:true});
const catalog=JSON.parse(fs.readFileSync(path.join(root,'assets/village/grade_quests.json'))).tracks.find(t=>t.gradeLevel===6);
const venue=catalog.markahan.venues.find(v=>v.quarter===q),day=venue.days[0],interaction=day.interactions[0];
const answer=interaction.question.correctOrder||interaction.question.correctIndex;
const publicQuestion={...interaction.question};delete publicQuestion.correctOrder;delete publicQuestion.correctIndex;delete publicQuestion.explanation;
const state={currentDayId:day.id,claims:[],completed:[],pending:null,statuses:Object.fromEntries(venue.days.map(d=>[d.id,d===day?'current':'completed'])),frontier:day.frontierZ,levelNumber:catalog.markahan.venues.flatMap(v=>v.days).findIndex(d=>d.id===day.id)+1,xp:0,coins:0,collectibles:0};
const html=`<!doctype html><html><head><meta charset="utf-8"><style>body{margin:0;background:#f8f5e9;color:#1c5137;font:18px Arial}h1,p{margin:14px 24px}iframe{border:0;width:100%;height:800px}</style></head><body data-check="loading"><h1>AP6 • Q${q} • Actual game renderer</h1><p>Q${q} gameplay view · Automatic movement and orbit camera check.</p><iframe src="/assets/village/index.html"></iframe><script>
const frame=document.querySelector('iframe');let initialized=false,opened=false;
window.addEventListener('message',e=>{if(e.source!==frame.contentWindow)return;let d;try{d=JSON.parse(e.data)}catch{return}
if(d.type==='ready'&&!initialized){initialized=true;frame.contentWindow.postMessage(JSON.stringify({type:'init',venue:${JSON.stringify(venue)},modelUrl:'../models/rizal_updated_v1.glb',state:${JSON.stringify(state)}}),location.origin)}
if(d.type==='attempt'){if(JSON.stringify(d.answer)!==JSON.stringify(${JSON.stringify(answer)})){document.body.dataset.check='wrong-payload';return}document.body.dataset.check='passed';}
});
setInterval(()=>{const api=frame.contentWindow.eduVillage;if(!api?.snapshot().ready||opened)return;opened=true;
const doc=frame.contentDocument,canvas=doc.getElementById('world');
if(!api.snapshot().characterClips?.includes('Walk')||api.snapshot().characterMotion!=='Idle'){document.body.dataset.check='updated-character-animation-missing';return;}
if(doc.getElementById('run')){document.body.dataset.check='run-button-present';return;}
const originalCapture=canvas.setPointerCapture;
canvas.setPointerCapture=()=>{};
canvas.onpointerdown({pointerId:99,clientX:200,clientY:200});
canvas.onpointermove({pointerId:99,clientX:1100,clientY:240});
canvas.onpointerup();canvas.setPointerCapture=originalCapture;
if(!doc.getElementById('gabay')||!doc.getElementById('askGabay')){document.body.dataset.check='gabay-button-missing';return;}
api.receive({type:'gabayDirection'});
if(!api.snapshot().guidance){document.body.dataset.check='gabay-route-missing';return;}
const clue=${JSON.stringify(day.adventure?.clues[0]||null)};
if(clue){
 api.receive({type:'evidenceResult',clue,state:{...${JSON.stringify(state)},explorationClues:[clue.id]}});
 if(doc.getElementById('evidenceModal').hidden||doc.getElementById('evidenceBody').textContent!==clue.body){document.body.dataset.check='evidence-failed';return;}
 if(${JSON.stringify(process.argv.includes('--evidence'))}){document.body.dataset.check='passed';return;}
 doc.getElementById('evidenceClose').click();
 if(!doc.getElementById('evidenceModal').hidden){document.body.dataset.check='evidence-close-failed';return;}
}
document.body.dataset.check='passed';
},100);</script></body></html>`;
const types={'.html':'text/html','.mjs':'text/javascript','.js':'text/javascript','.json':'application/json','.glb':'model/gltf-binary','.css':'text/css','.png':'image/png'};
const server=http.createServer((req,res)=>{const u=new URL(req.url,'http://localhost');if(u.pathname==='/'){res.setHeader('Content-Type','text/html');return res.end(html)}const file=path.resolve(root,'.'+decodeURIComponent(u.pathname));if(!file.startsWith(root+path.sep)){res.statusCode=403;return res.end()}fs.readFile(file,(e,b)=>{res.statusCode=e?404:200;res.setHeader('Content-Type',types[path.extname(file)]||'application/octet-stream');res.end(e?'Missing':b)})});
server.listen(0,'127.0.0.1',async()=>{
 const origin=`http://127.0.0.1:${server.address().port}`;
 const child=spawn('C:/Program Files/Google/Chrome/Application/chrome.exe',['--headless=new','--no-first-run','--disable-background-networking','--disable-extensions','--enable-unsafe-swiftshader','--use-angle=swiftshader',`--user-data-dir=${scratch}`,'--window-size=1400,720','--remote-debugging-port=0',origin+'/'],{windowsHide:true,stdio:['ignore','ignore','pipe']});
 let logs='';child.stderr.on('data',b=>logs+=b);let socket,passed=false,error;
 const sleep=ms=>new Promise(r=>setTimeout(r,ms));
 try{
  let debugPort;
  for(let i=0;i<100;i++){try{const text=fs.readFileSync(path.join(scratch,'DevToolsActivePort'),'utf8');debugPort=Number(text.split('\n')[0]);const targets=await(await fetch(`http://127.0.0.1:${debugPort}/json/list`)).json();const target=targets.find(t=>t.type==='page'&&t.url.startsWith(origin));if(target){socket=new WebSocket(target.webSocketDebuggerUrl);break}}catch{}await sleep(100)}
  if(!socket)throw Error('Diagnostic browser did not start');
  await new Promise((resolve,reject)=>{socket.addEventListener('open',resolve,{once:true});socket.addEventListener('error',reject,{once:true})});
  let serial=0;const pending=new Map();socket.addEventListener('message',e=>{const msg=JSON.parse(e.data);if(msg.id&&pending.has(msg.id)){const {resolve,reject}=pending.get(msg.id);pending.delete(msg.id);msg.error?reject(Error(JSON.stringify(msg.error))):resolve(msg.result)}});
  const call=(method,params={})=>new Promise((resolve,reject)=>{const id=++serial;pending.set(id,{resolve,reject});socket.send(JSON.stringify({id,method,params}))});
  for(let i=0;i<600;i++){const result=await call('Runtime.evaluate',{expression:'JSON.stringify({check:document.body.dataset.check,result:document.getElementById("result")?.textContent})',returnByValue:true});const state=JSON.parse(result.result.value);if(state.check==='passed'){passed=true;break}if(state.check!=='loading')throw Error(state.result||state.check);await sleep(100)}
  const dom=await call('Runtime.evaluate',{expression:'document.documentElement.outerHTML',returnByValue:true});fs.writeFileSync(path.join(scratch,'dom.html'),dom.result.value);
  const shot=await call('Page.captureScreenshot',{format:'png',captureBeyondViewport:false});fs.writeFileSync(path.join(out,`EduLearn-Q${q}-${process.argv.includes('--evidence')?'evidence-card':'inside-gameplay'}.png`),Buffer.from(shot.data,'base64'));
  if(!passed)throw Error('GLB checks did not complete');
  socket.send(JSON.stringify({id:++serial,method:'Browser.close'}));
 }catch(e){error=e.message}finally{socket?.close();server.close();if(child.exitCode===null)child.kill();fs.writeFileSync(path.join(scratch,'chrome.log'),logs);fs.writeFileSync(path.join(out,`EduLearn-Q${q}-updated-character-gameplay-check.json`),JSON.stringify({passed,error,diagnostic:path.join(scratch,'dom.html')},null,2));console.log(JSON.stringify({quarter:q,passed,error}));process.exitCode=passed?0:1;}
});
