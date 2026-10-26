import * as THREE from 'three';
import {GLTFLoader} from '../vendor/GLTFLoader.js';
import {OrbitControls} from './OrbitControls.js';
import {fitWholeMap} from './fit-camera.mjs';

const canvas=document.querySelector('#scene'),pins=document.querySelector('#pins'),avatar=document.querySelector('#avatar'),status=document.querySelector('#status');
const post=data=>window.EduBridge?.postMessage?window.EduBridge.postMessage(JSON.stringify(data)):window.parent.postMessage(JSON.stringify(data),location.origin);
let renderer,scene,camera,controls,model,metadata,configuration,generation=0,dirty=true,buttons=[],width=1,height=1;
const loader=new GLTFLoader();
const lock='<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="5" y="10" width="14" height="11" rx="2" fill="white"/><path d="M8 10V7a4 4 0 0 1 8 0v3" fill="none" stroke="white" stroke-width="2"/><circle cx="12" cy="15" r="1.5" fill="#536b4d"/></svg>';
const check='<svg viewBox="0 0 24 24" aria-hidden="true"><path d="m5 12 4 4 10-10" fill="none" stroke="white" stroke-width="3" stroke-linecap="round" stroke-linejoin="round"/></svg>';
function disposeModel(object) {
  if(!object)return;
  object.traverse(o=>{o.geometry?.dispose();for(const m of (Array.isArray(o.material)?o.material:[o.material]))if(m){for(const v of Object.values(m))if(v?.isTexture)v.dispose();m.dispose();}});
  scene.remove(object);
}
function buildPins() {
  pins.replaceChildren();buttons=[];
  configuration.chapters.forEach((chapter,i)=>{
    const button=document.createElement('button');button.className=`pin ${chapter.status}`;button.type='button';button.title=chapter.title;
    button.setAttribute('aria-label',`Level ${chapter.number}, ${chapter.title}, ${chapter.status}`);
    button.dataset.chapter=chapter.id;button.innerHTML=chapter.status==='locked'?lock:chapter.status==='complete'?check:String(chapter.number);
    button.disabled=chapter.status==='locked';
    button.addEventListener('click',()=>post({type:'chapter',id:chapter.id}));pins.append(button);buttons.push(button);
  });
  const active=configuration.chapters.findIndex(c=>c.active);avatar.hidden=active<0;
  if(active>=0)avatar.querySelector('img').src=configuration.avatar;
  dirty=true;
}
async function configure(next) {
  if(!Number.isInteger(next.quarter)||next.quarter<1||next.quarter>4||!Array.isArray(next.chapters))return;
  if(configuration?.quarter===next.quarter && metadata){configuration=next;buildPins();return;}
  const own=++generation;configuration=next;metadata=null;disposeModel(model);model=null;pins.replaceChildren();avatar.hidden=true;status.hidden=false;
  try {
    const [gltf,data]=await Promise.all([loader.loadAsync(`q${next.quarter}-preview.glb`),fetch(`q${next.quarter}-preview.json`).then(r=>{if(!r.ok)throw Error('Map metadata unavailable');return r.json();})]);
    if(own!==generation){disposeModel(gltf.scene);return;}
    if(data.positions.length!==next.chapters.length||!data.hull.length)throw Error('Map chapter positions do not match');
    metadata=data;model=gltf.scene;scene.add(model);controls.reset();buildPins();status.hidden=true;dirty=true;
  } catch(error) {
    if(own===generation){status.textContent='Opening the map preview…';post({type:'error'});}
  }
}
function pointOnScreen(point) {
  const p=new THREE.Vector3(...point).project(camera);
  return [(p.x+1)*width/2,(1-p.y)*height/2];
}
function fitAndRender() {
  if(!metadata){renderer.clear();return;}
  camera.updateMatrixWorld();
  const e=camera.matrixWorld.elements,right=[e[0],e[1],e[2]],up=[e[4],e[5],e[6]];
  const active=configuration.chapters.findIndex(c=>c.active);
  Object.assign(camera,fitWholeMap(metadata.hull,metadata.positions,active,{right,up,width,height}));camera.updateProjectionMatrix();
  buttons.forEach((button,i)=>{const [x,y]=pointOnScreen(metadata.positions[i]);button.style.left=`${x}px`;button.style.top=`${y}px`;});
  if(active>=0){const [x,y]=pointOnScreen(metadata.positions[active]);avatar.style.left=`${x}px`;avatar.style.top=`${y}px`;}
  renderer.render(scene,camera);
}
function resize() {
  width=Math.max(1,document.documentElement.clientWidth);height=Math.max(1,document.documentElement.clientHeight);renderer.setSize(width,height,false);dirty=true;
}
function reset() {controls.reset();controls.update();dirty=true;}
try {
  renderer=new THREE.WebGLRenderer({canvas,alpha:true,antialias:true,powerPreference:'low-power'});renderer.setPixelRatio(Math.min(devicePixelRatio||1,2));renderer.setClearColor(0x000000,0);renderer.outputColorSpace=THREE.SRGBColorSpace;renderer.toneMapping=THREE.NoToneMapping;
  scene=new THREE.Scene();camera=new THREE.OrthographicCamera(-10,10,10,-10,.1,1000);
  const initial=new THREE.Spherical(40,THREE.MathUtils.degToRad(35),THREE.MathUtils.degToRad(37.5));camera.position.setFromSpherical(initial);camera.lookAt(0,0,0);
  controls=new OrbitControls(camera,canvas);controls.enablePan=false;controls.enableZoom=false;controls.enableDamping=true;controls.dampingFactor=.12;controls.rotateSpeed=.65;controls.minPolarAngle=THREE.MathUtils.degToRad(25);controls.maxPolarAngle=THREE.MathUtils.degToRad(70);controls.saveState();controls.addEventListener('change',()=>dirty=true);
  canvas.addEventListener('keydown',event=>{
    if(!['ArrowLeft','ArrowRight','ArrowUp','ArrowDown','Home'].includes(event.key))return;
    event.preventDefault();if(event.key==='Home'){reset();return;}
    const orbit=new THREE.Spherical().setFromVector3(camera.position);
    if(event.key==='ArrowLeft')orbit.theta-=.12;if(event.key==='ArrowRight')orbit.theta+=.12;
    if(event.key==='ArrowUp')orbit.phi=Math.max(controls.minPolarAngle,orbit.phi-.08);if(event.key==='ArrowDown')orbit.phi=Math.min(controls.maxPolarAngle,orbit.phi+.08);
    camera.position.setFromSpherical(orbit);controls.update();dirty=true;
  });
  window.eduPreview={receive(data){if(data.type==='configure')configure(data);if(data.type==='reset')reset();}};
  window.addEventListener('message',event=>{
    if(event.source!==window.parent||event.origin!==location.origin||typeof event.data!=='string')return;
    try{window.eduPreview.receive(JSON.parse(event.data));}catch(_){}
  });
  new ResizeObserver(resize).observe(document.documentElement);resize();
  function tick(){requestAnimationFrame(tick);if(document.hidden)return;controls.update();if(dirty){fitAndRender();dirty=false;}}
  requestAnimationFrame(tick);post({type:'ready'});
  canvas.addEventListener('webglcontextlost',event=>{event.preventDefault();post({type:'error'});});
  window.addEventListener('pagehide',()=>{generation++;controls.dispose();disposeModel(model);renderer.dispose();renderer.forceContextLoss();},{once:true});
} catch(error){post({type:'error'});}
