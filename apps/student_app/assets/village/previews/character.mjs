import * as THREE from 'three';
import {GLTFLoader} from '../vendor/GLTFLoader.js';
const canvas=document.querySelector('#scene'),status=document.querySelector('#status');
const post=data=>window.EduBridge?.postMessage?window.EduBridge.postMessage(JSON.stringify(data)):window.parent.postMessage(JSON.stringify(data),location.origin);
window.addEventListener('error',event=>{if(event.filename?.includes('/village/'))post({type:'error'});});
window.addEventListener('unhandledrejection',event=>{if(String(event.reason?.stack||event.reason).includes('character.mjs'))post({type:'error'});});
const scene=new THREE.Scene();scene.background=new THREE.Color('#bfe3b4');scene.fog=new THREE.Fog('#bfe3b4',16,60);
const camera=new THREE.PerspectiveCamera(38,1,.05,120);
const renderer=new THREE.WebGLRenderer({canvas,antialias:true,powerPreference:'low-power'});
renderer.setPixelRatio(Math.min(devicePixelRatio||1,1.5));renderer.outputColorSpace=THREE.SRGBColorSpace;
renderer.toneMapping=THREE.ACESFilmicToneMapping;renderer.toneMappingExposure=1.2;
scene.add(new THREE.HemisphereLight(0xffffff,0x658255,2.3));
const sunlight=new THREE.DirectionalLight(0xfff3db,2.5);sunlight.position.set(-4,8,6);scene.add(sunlight);
const fill=new THREE.DirectionalLight(0xe6f2ff,1.1);fill.position.set(5,4,-5);scene.add(fill);
const ground=new THREE.Mesh(new THREE.CircleGeometry(90,64),new THREE.MeshLambertMaterial({color:0xbfe3b4}));ground.rotation.x=-Math.PI/2;scene.add(ground);
const loader=new GLTFLoader();let root,hero,heroBox,angle=0,generation=0,dirty=true,drag,mixer,idleAction,greetingAction,configuration,paused=false,lastFrame=performance.now(),helloTimer;
function dispose(object){if(!object)return;object.traverse(o=>{if(o.isSkinnedMesh)o.skeleton?.dispose();o.geometry?.dispose();for(const m of (Array.isArray(o.material)?o.material:[o.material]))if(m){for(const v of Object.values(m))if(v?.isTexture)v.dispose();m.dispose();}});scene.remove(object);}
function fit(){
 const w=Math.max(1,document.documentElement.clientWidth),h=Math.max(1,document.documentElement.clientHeight);
 renderer.setSize(w,h,false);camera.aspect=w/h;
 if(heroBox){
  const center=heroBox.getCenter(new THREE.Vector3()),size=heroBox.getSize(new THREE.Vector3());
  // Fit the complete hero plus stepping room, independent of the drawer aspect.
  const radius=Math.max(size.x,size.z)*.6;
  const halfY=Math.max(size.y*.64,radius/camera.aspect);
  const distance=halfY/Math.tan(THREE.MathUtils.degToRad(camera.fov/2))+radius;
  camera.position.set(center.x,center.y+distance*.15,center.z+distance);
  camera.lookAt(center.x,center.y-.08,center.z);
 }
 camera.updateProjectionMatrix();dirty=true;
}
async function configure(id, options={}){
 if(typeof id!=='string'||!/^\w+$/.test(id))return;
 const own=++generation;configuration={id,name:options.name||id,reduceMotion:options.reduceMotion===true};
 if(mixer&&root){mixer.stopAllAction();mixer.uncacheRoot(root);}mixer=idleAction=greetingAction=null;clearTimeout(helloTimer);document.querySelector("#hello").hidden=true;status.hidden=false;dispose(root);root=hero=heroBox=null;dirty=true;
 try{
  const gltf=await loader.loadAsync(`../../backgrounds/3d/${id}.glb`);
  if(own!==generation){dispose(gltf.scene);return;}
  root=gltf.scene;root.updateMatrixWorld(true);const meshes=[];
  root.traverse(o=>{if(o.isMesh&&(o.name.startsWith('HERO_')||(Array.isArray(o.material)?o.material:[o.material]).some(m=>m?.name?.startsWith('HERO_'))))meshes.push(o);});
  if(!meshes.length)throw Error('Character mesh unavailable');
  const characterRoot=root.getObjectByName('HERO_Character');
  if(!characterRoot)throw Error('Animated character root unavailable');
  heroBox=new THREE.Box3().setFromObject(characterRoot);
  const pivot=heroBox.getCenter(new THREE.Vector3());pivot.y=heroBox.min.y;
  hero=new THREE.Group();hero.position.copy(pivot);root.add(hero);root.updateMatrixWorld(true);hero.attach(characterRoot);
  mixer=new THREE.AnimationMixer(root);
  const greeting=gltf.animations.find(a=>/^Greeting(?:\.\d+)?$/.test(a.name));
  const idle=gltf.animations.find(a=>/^Idle(?:\.\d+)?$/.test(a.name));
  if(!greeting)throw Error('Greeting clip unavailable');
  greetingAction=mixer.clipAction(greeting);greetingAction.setLoop(THREE.LoopOnce,1);greetingAction.clampWhenFinished=true;
  if(idle&&!configuration.reduceMotion){idleAction=mixer.clipAction(idle);idleAction.play();}
  mixer.addEventListener('finished',event=>{
    if(event.action===greetingAction){canvas.dataset.greeting='idle';greetingAction.fadeOut(.15);if(idleAction)idleAction.reset().fadeIn(.15).play();dirty=true;}
  });
  // The Blender export baked an unlit texture. Restore physical material response
  // at render time, keeping its existing UVs and atlas without changing the asset.
  root.traverse(o=>{if(!o.isMesh)return;const convert=m=>{
   if(!m?.isMeshBasicMaterial)return m;
   const lit=new THREE.MeshLambertMaterial({map:m.map,color:m.color,side:THREE.DoubleSide,transparent:m.transparent,opacity:m.opacity,alphaTest:m.alphaTest});lit.name=m.name;m.dispose();return lit;
  };o.material=Array.isArray(o.material)?o.material.map(convert):convert(o.material);});
  scene.add(root);const bounds=new THREE.Box3().setFromObject(root);ground.position.y=bounds.min.y-.02;
  angle=0;fit();status.hidden=true;post({type:'loaded',id});post({type:'angle',degrees:0});
 }catch(error){if(own!==generation)return;status.textContent='The 3D environment could not load. Please reopen this view.';post({type:'error'});}
}
function greet(){
 if(!hero||!greetingAction)return;
 const hello=document.querySelector('#hello');hello.textContent=`Kumusta! Ako si ${configuration.name}.`;hello.hidden=false;clearTimeout(helloTimer);helloTimer=setTimeout(()=>hello.hidden=true,3500);
 if(!configuration.reduceMotion){if(idleAction)idleAction.fadeOut(.15);greetingAction.reset().setEffectiveWeight(1).fadeIn(.12).play();canvas.dataset.greeting=greetingAction.isRunning()?'playing':'idle';post({type:'animation',id:configuration.id,clip:greetingAction.getClip().name,running:greetingAction.isRunning()});dirty=true;}
 post({type:'hello',id:configuration.id});
}
function rotate(degrees){angle=((degrees%360)+360)%360;if(hero)hero.rotation.y=THREE.MathUtils.degToRad(angle);dirty=true;post({type:'angle',degrees:angle});}
canvas.addEventListener('pointerdown',e=>{drag={x:e.clientX,y:e.clientY,angle,moved:false};canvas.setPointerCapture(e.pointerId);});
canvas.addEventListener('pointermove',e=>{if(!drag)return;const dx=e.clientX-drag.x;if(Math.abs(dx)>5)drag.moved=true;if(drag.moved)rotate(drag.angle+dx*.5);});
canvas.addEventListener('pointerup',e=>{if(drag&&!drag.moved&&Math.hypot(e.clientX-drag.x,e.clientY-drag.y)<8){
 const rect=canvas.getBoundingClientRect(),p=new THREE.Vector2((e.clientX-rect.left)/rect.width*2-1,-(e.clientY-rect.top)/rect.height*2+1);
 const ray=new THREE.Raycaster();ray.setFromCamera(p,camera);if(hero&&ray.intersectObject(hero,true).length)greet();
}drag=null;});canvas.addEventListener('pointercancel',()=>drag=null);
canvas.addEventListener('keydown',e=>{if(['ArrowLeft','ArrowRight','Home'].includes(e.key)){e.preventDefault();rotate(e.key==='Home'?0:angle+(e.key==='ArrowLeft'?-30:30));}});
window.eduPreview={receive(data){if(data.type==='character')configure(data.id,data);if(data.type==='greet')greet();if(data.type==='pause')paused=data.value===true;if(data.type==='rotate'&&Number.isFinite(data.degrees))rotate(data.degrees);}};
window.addEventListener('message',e=>{if(e.source!==window.parent||e.origin!==location.origin||typeof e.data!=='string')return;try{window.eduPreview.receive(JSON.parse(e.data));}catch(_){}});
new ResizeObserver(fit).observe(document.documentElement);fit();
function tick(){requestAnimationFrame(tick);const now=performance.now(),dt=Math.min(.05,(now-lastFrame)/1000);lastFrame=now;if(document.hidden||paused)return;if(mixer){mixer.update(dt);if(idleAction?.isRunning()||greetingAction?.isRunning())dirty=true;}if(dirty){renderer.render(scene,camera);dirty=false;}}requestAnimationFrame(tick);
canvas.addEventListener('webglcontextlost',e=>{e.preventDefault();post({type:'error'});});
window.addEventListener('pagehide',()=>{generation++;clearTimeout(helloTimer);mixer?.stopAllAction();if(mixer&&root)mixer.uncacheRoot(root);dispose(root);ground.geometry.dispose();ground.material.dispose();renderer.dispose();renderer.forceContextLoss();},{once:true});
post({type:'ready'});
