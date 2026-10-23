/* Isolated headless integration check; server and browser close on completion. */
const http=require('node:http'),fs=require('node:fs'),path=require('node:path'),{execFile}=require('node:child_process');
const root=path.resolve(__dirname,'..'),output=path.resolve(root,'../../..'),scratch=path.resolve(output,'../work/illustrated-browser');
const hero=process.argv[2]||'rizal';
if(!['rizal','gabriela','andres','melchora'].includes(hero))throw Error('Unknown character');
fs.mkdirSync(scratch,{recursive:true});
const viewer='C:/Users/Quinjoa/AppData/Local/Pub/Cache/hosted/pub.dev/model_viewer_plus-1.10.0/assets/model-viewer.min.js';
const mime={'.html':'text/html','.js':'text/javascript','.mjs':'text/javascript','.glb':'model/gltf-binary','.json':'application/json','.css':'text/css','.png':'image/png','.mp3':'audio/mpeg'};
const html=`<!doctype html><html><head><meta charset="utf-8"><title>EduLearn illustrated pilot runtime</title>
<script type="module" src="/viewer.js"></script><style>body{margin:0;background:#faf6eb;color:#194f37;font:18px Arial}h1{margin:20px}main{display:flex;gap:20px;margin:20px}section{width:48%;background:#e3eddb;border-radius:20px;overflow:hidden}h2{padding:0 20px}model-viewer,iframe{width:100%;height:650px;border:0}p{margin:0 20px 20px}</style></head><body data-check="loading"><h1>EDULEARN • Actual 3D pilot</h1><p>Same GLB in model-viewer and the existing Three.js game. Automated desktop check.</p><main><section><h2>Rotatable character preview</h2><model-viewer src="/assets/models/rizal_illustrated_v1.glb" camera-controls camera-orbit="0deg 80deg 105%" field-of-view="32deg" tone-mapping="neutral" exposure="1" shadow-intensity="1" animation-name="Greeting"></model-viewer></section><section><h2>Existing gameplay renderer</h2><iframe src="/assets/village/index.html"></iframe></section></main>
<script>
const mv=document.querySelector('model-viewer'),frame=document.querySelector('iframe');let preview=false,game=false,started=false;
function check(){if(preview&&game)document.body.dataset.check='passed';}
mv.addEventListener('load',async()=>{preview=true;mv.play();await new Promise(r=>setTimeout(r,1000));mv.pause();check();});
mv.addEventListener('error',()=>document.body.dataset.check='preview-error');
window.addEventListener('message',async e=>{if(e.source!==frame.contentWindow||e.origin!==location.origin)return;let data;try{data=JSON.parse(e.data);}catch{return;}
if(data.type==='ready'&&!started){started=true;const c=await (await fetch('/assets/village/grade_quests.json')).json(),v=c.tracks[0].markahan.venues[0],day=v.days[0];
frame.contentWindow.postMessage(JSON.stringify({type:'init',venue:v,modelUrl:'../models/rizal_illustrated_v1.glb',state:{currentDayId:day.id,claims:[],completed:[],pending:null,statuses:Object.fromEntries(v.days.map((d,i)=>[d.id,i?'locked':'current'])),frontier:day.frontierZ,xp:0,coins:0,collectibles:0}}),location.origin);
}});
setInterval(()=>{if(frame.contentWindow.eduVillage?.snapshot().ready){game=true;check();}},100);
setTimeout(()=>{if(!game||!preview)document.body.dataset.check='timeout';},25000);
</script></body></html>`;
const server=http.createServer((req,res)=>{
 const url=new URL(req.url,'http://localhost');
 if(url.pathname==='/'){res.setHeader('Content-Type','text/html');return res.end(html.replaceAll('rizal_illustrated_v1',`${hero}_illustrated_v1`));}
 const file=url.pathname==='/viewer.js'?viewer:path.resolve(root,'.'+decodeURIComponent(url.pathname));
 if(file!==viewer&&!file.startsWith(root+path.sep)){res.statusCode=403;return res.end();}
 fs.readFile(file,(err,data)=>{if(err){res.statusCode=404;return res.end();}res.setHeader('Content-Type',mime[path.extname(file)]||'application/octet-stream');res.end(data);});
});
server.listen(0,'127.0.0.1',()=>{
 const port=server.address().port,screenshot=path.join(output,hero==='rizal'?'EduLearn-illustrated-runtime.png':`EduLearn-illustrated-runtime-${hero}.png`);
 const args=['--headless=new','--no-first-run','--no-default-browser-check','--disable-background-networking','--disable-extensions','--enable-unsafe-swiftshader','--use-angle=swiftshader',`--user-data-dir=${scratch}`,'--window-size=1400,940','--virtual-time-budget=30000',`--screenshot=${screenshot}`,'--dump-dom',`http://127.0.0.1:${port}/`];
 execFile('C:/Program Files/Google/Chrome/Application/chrome.exe',args,{timeout:90000,maxBuffer:4e6},(error,stdout,stderr)=>{
  server.close();fs.writeFileSync(path.join(scratch,'dom.html'),stdout||'');fs.writeFileSync(path.join(scratch,'chrome.log'),stderr||'');
  const passed=!error&&/data-check="passed"/.test(stdout);
  console.log(JSON.stringify({passed,screenshot,error:error?.message||null}));process.exitCode=passed?0:1;
 });
});
