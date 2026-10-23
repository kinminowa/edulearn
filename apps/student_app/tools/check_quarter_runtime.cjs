/* Isolated diagnostic: actual game renderer and controls, synthetic progress. */
const fs=require('node:fs'),path=require('node:path'),http=require('node:http'),{execFile}=require('node:child_process');
const root=path.resolve(__dirname,'..'),out=path.resolve(root,'../../..'),q=Number(process.argv[2]||2);
if(![2,3,4].includes(q))throw Error('Quarter 2–4 required');
const scratch=path.resolve(out,`../work/quarter-browser-${q}`);fs.mkdirSync(scratch,{recursive:true});
const catalog=JSON.parse(fs.readFileSync(path.join(root,'assets/village/grade_quests.json'))).tracks.find(t=>t.gradeLevel===6);
const venue=catalog.markahan.venues.find(v=>v.quarter===q),day=venue.days[q===2?1:q===3?3:4],interaction=day.interactions[0];
const answer=interaction.question.correctOrder||interaction.question.correctIndex;
const publicQuestion={...interaction.question};delete publicQuestion.correctOrder;delete publicQuestion.correctIndex;delete publicQuestion.explanation;
const state={currentDayId:day.id,claims:[],completed:[],pending:null,statuses:Object.fromEntries(venue.days.map(d=>[d.id,d===day?'current':'completed'])),frontier:day.frontierZ,xp:0,coins:0,collectibles:0};
const html=`<!doctype html><html><head><meta charset="utf-8"><style>body{margin:0;background:#f8f5e9;color:#1c5137;font:18px Arial}h1,p{margin:14px 24px}iframe{border:0;width:100%;height:800px}</style></head><body data-check="loading"><h1>AP6 • Q${q} • Actual game renderer</h1><p>Diagnostic activity preview with synthetic progress.</p><iframe src="/assets/village/index.html"></iframe><script>
const frame=document.querySelector('iframe');let initialized=false,opened=false;
window.addEventListener('message',e=>{if(e.source!==frame.contentWindow)return;let d;try{d=JSON.parse(e.data)}catch{return}
if(d.type==='ready'&&!initialized){initialized=true;frame.contentWindow.postMessage(JSON.stringify({type:'init',venue:${JSON.stringify(venue)},modelUrl:'../models/rizal_lineup2.glb',state:${JSON.stringify(state)}}),location.origin)}
if(d.type==='attempt'){if(JSON.stringify(d.answer)!==JSON.stringify(${JSON.stringify(answer)})){document.body.dataset.check='wrong-payload';return}document.body.dataset.check='passed';}
});
setInterval(()=>{const api=frame.contentWindow.eduVillage;if(!api?.snapshot().ready||opened)return;opened=true;
api.receive({type:'question',...${JSON.stringify({...interaction,question:publicQuestion})},claimed:false,eliminated:[],revealed:[]});
const doc=frame.contentDocument,answer=${JSON.stringify(answer)};
if(Array.isArray(answer)){doc.querySelectorAll('#answers select').forEach((s,i)=>s.value=answer[i]);doc.querySelector('.submit-activity').click()}else doc.querySelectorAll('#answers button')[answer].click();
},100);</script></body></html>`;
const types={'.html':'text/html','.mjs':'text/javascript','.js':'text/javascript','.json':'application/json','.glb':'model/gltf-binary','.css':'text/css','.png':'image/png'};
const server=http.createServer((req,res)=>{const u=new URL(req.url,'http://localhost');if(u.pathname==='/'){res.setHeader('Content-Type','text/html');return res.end(html)}const file=path.resolve(root,'.'+decodeURIComponent(u.pathname));if(!file.startsWith(root+path.sep)){res.statusCode=403;return res.end()}fs.readFile(file,(e,b)=>{res.statusCode=e?404:200;res.setHeader('Content-Type',types[path.extname(file)]||'application/octet-stream');res.end(e?'Missing':b)})});
server.listen(0,'127.0.0.1',()=>execFile('C:/Program Files/Google/Chrome/Application/chrome.exe',['--headless=new','--no-first-run','--disable-background-networking','--disable-extensions','--enable-unsafe-swiftshader','--use-angle=swiftshader',`--user-data-dir=${scratch}`,'--window-size=1400,940','--virtual-time-budget=30000',`--screenshot=${path.join(out,`AP6-Q${q}-runtime.png`)}`,'--dump-dom',`http://127.0.0.1:${server.address().port}/`],{timeout:90000,maxBuffer:4e6},(e,stdout,stderr)=>{server.close();fs.writeFileSync(path.join(scratch,'dom.html'),stdout||'');fs.writeFileSync(path.join(scratch,'chrome.log'),stderr||'');const passed=!e&&/data-check="passed"/.test(stdout);console.log(JSON.stringify({quarter:q,passed,error:e?.message}));process.exitCode=passed?0:1}));
