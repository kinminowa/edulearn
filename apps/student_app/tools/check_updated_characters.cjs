// Actual GLB/WebGL smoke check; no saved student data or app services.
const fs=require('node:fs'),path=require('node:path'),http=require('node:http'),{spawn}=require('node:child_process');
const root=path.resolve(__dirname,'..'),out=path.resolve(root,'../../..'),scratch=path.resolve(out,'../work/updated-character-browser');
fs.mkdirSync(scratch,{recursive:true});
const html=`<!doctype html><html><head><meta charset="utf-8"><style>body{margin:0;background:#f7f4e9;color:#20543b;font:18px Arial}h1,p{margin:15px 24px}canvas{display:block;width:1400px;height:540px}#result{font-size:13px}</style><script type="importmap">{"imports":{"three":"/assets/village/vendor/three.module.min.js"}}</script></head><body data-check="loading"><h1>EduLearn · Updated mobile characters</h1><p>Actual exported GLBs · Idle / Walk / Greeting / PlayfulRun</p><canvas></canvas><p id="result"></p><script type="module">
import * as THREE from 'three';import {GLTFLoader} from '/assets/village/vendor/GLTFLoader.js';
try{
 const scene=new THREE.Scene();scene.background=new THREE.Color('#f7f4e9');
 const camera=new THREE.PerspectiveCamera(30,1400/540,.01,100);camera.position.set(0,.55,4.8);camera.lookAt(0,.5,0);
 const renderer=new THREE.WebGLRenderer({canvas:document.querySelector('canvas'),antialias:true});renderer.setSize(1400,540);renderer.outputColorSpace=THREE.SRGBColorSpace;
 const rows=[],loader=new GLTFLoader();
 for(const [n,id] of ['rizal','gabriela','andres','melchora'].entries()){
   const gltf=await loader.loadAsync('/assets/models/'+id+'_updated_v1.glb');
   const clips=gltf.animations.map(c=>c.name);if(!['Idle','Walk','Greeting','PlayfulRun'].every(c=>clips.includes(c)))throw Error(id+': clips missing');
   const bones=[];let skinned=0,unlit=true;gltf.scene.traverse(o=>{if(o.isBone)bones.push(o);if(o.isSkinnedMesh){skinned++;if(!o.material.isMeshBasicMaterial)unlit=false;}});
   if(!skinned||!unlit)throw Error(id+': skin/unlit material missing');
   const mixer=new THREE.AnimationMixer(gltf.scene),walk=mixer.clipAction(gltf.animations.find(c=>c.name==='Walk'));walk.play();mixer.update(0);
   const before=bones.map(b=>b.quaternion.clone());mixer.update(.5);const delta=bones.reduce((sum,b,i)=>sum+b.quaternion.angleTo(before[i]),0);
   if(delta<.1)throw Error(id+': walk clip did not move bones');
   mixer.stopAllAction();mixer.clipAction(gltf.animations.find(c=>c.name==='Idle')).play();mixer.update(.25);
   const home=await loader.loadAsync('/assets/models/'+id+'_updated_home_v1.glb');home.scene.updateMatrixWorld(true);let feet,stoneTop=-Infinity;
   home.scene.traverse(o=>{if(o.isMesh&&o.name.includes('UpdatedCharacter'))feet=new THREE.Box3().setFromObject(o).min.y;if(o.isMesh&&o.name.startsWith('Stone_'))stoneTop=Math.max(stoneTop,new THREE.Box3().setFromObject(o).max.y)});
   if(!(feet>=stoneTop-.003&&feet<stoneTop+.015))throw Error(id+': feet do not meet the Home platform '+feet+' '+stoneTop);
   gltf.scene.position.x=(n-1.5)*.85;scene.add(gltf.scene);rows.push({id,clips,bones:bones.length,walkDelta:delta,homeFeet:feet,stoneTop});
 }
 const lineup=await loader.loadAsync('/assets/models/dashboard_updated_lineup_v1.glb');let rigs=0;lineup.scene.traverse(o=>{if(o.isSkinnedMesh)rigs++});if(rigs!==4)throw Error('Dashboard lineup must contain four skinned characters');
 renderer.render(scene,camera);document.getElementById('result').textContent=JSON.stringify(rows);document.body.dataset.check='passed';
}catch(e){document.body.dataset.check='failed';document.getElementById('result').textContent=e.stack||e.message;}
</script></body></html>`;
const types={'.mjs':'text/javascript','.js':'text/javascript','.glb':'model/gltf-binary','.png':'image/png'};
const server=http.createServer((req,res)=>{const url=new URL(req.url,'http://localhost');if(url.pathname==='/'){res.setHeader('Content-Type','text/html');return res.end(html)}const f=path.resolve(root,'.'+decodeURIComponent(url.pathname));if(!f.startsWith(root+path.sep)){res.statusCode=403;return res.end()}fs.readFile(f,(e,b)=>{res.statusCode=e?404:200;res.setHeader('Content-Type',types[path.extname(f)]||'application/octet-stream');res.end(e?'Missing':b)})});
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
  for(let i=0;i<600;i++){const result=await call('Runtime.evaluate',{expression:'JSON.stringify({check:document.body.dataset.check,result:document.getElementById("result")?.textContent})',returnByValue:true});const state=JSON.parse(result.result.value);if(state.check==='passed'){passed=true;break}if(state.check==='failed')throw Error(state.result);await sleep(100)}
  const dom=await call('Runtime.evaluate',{expression:'document.documentElement.outerHTML',returnByValue:true});fs.writeFileSync(path.join(scratch,'dom.html'),dom.result.value);
  const shot=await call('Page.captureScreenshot',{format:'png',captureBeyondViewport:false});fs.writeFileSync(path.join(out,'EduLearn-updated-characters-preview.png'),Buffer.from(shot.data,'base64'));
  if(!passed)throw Error('GLB checks did not complete');
  socket.send(JSON.stringify({id:++serial,method:'Browser.close'}));
 }catch(e){error=e.message}finally{socket?.close();server.close();if(child.exitCode===null)child.kill();fs.writeFileSync(path.join(scratch,'chrome.log'),logs);fs.writeFileSync(path.join(out,'EduLearn-updated-characters-webgl.json'),JSON.stringify({passed,error,diagnostic:path.join(scratch,'dom.html')},null,2));console.log(JSON.stringify({passed,error}));process.exitCode=passed?0:1;}
});
