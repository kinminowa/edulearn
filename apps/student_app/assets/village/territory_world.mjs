import { evidencePositions } from './evidence.mjs';
import * as THREE from 'three';
import { GLTFLoader } from './vendor/GLTFLoader.js';
import { Navigation } from './navigation.mjs';
import { OccupancyGrid } from './camera_clearance.mjs';

function mesh(geometry,color) { return new THREE.Mesh(geometry,new THREE.MeshStandardMaterial({color,roughness:.8})); }
function box(w,h,d,color,x=0,y=0,z=0) { const m=mesh(new THREE.BoxGeometry(w,h,d),color);m.position.set(x,y,z);return m; }
function worldSurfaces(root) {
  // Building the grid takes ~1 s on a phone, so only gather world-space
  // triangles here and let a worker do the rest while the world is playable.
  // The worker path resolves against index.html, which shares this folder.
  const meshes=[];root.traverse(o=>{if(o.isMesh)meshes.push(o);});
  let vertexCount=0,indexCount=0;
  for(const m of meshes){const count=m.geometry.attributes.position.count;vertexCount+=count;indexCount+=m.geometry.index?.count??count;}
  const positions=new Float32Array(vertexCount*3),index=new Uint32Array(indexCount),v=new THREE.Vector3();
  let p=0,n=0;
  for(const m of meshes){
    const pos=m.geometry.attributes.position,offset=p/3;
    for(let i=0;i<pos.count;i++){v.fromBufferAttribute(pos,i).applyMatrix4(m.matrixWorld);positions[p++]=v.x;positions[p++]=v.y;positions[p++]=v.z;}
    const source=m.geometry.index;
    if(source)for(let i=0;i<source.count;i++)index[n++]=source.getX(i)+offset;
    else for(let i=0;i<pos.count;i++)index[n++]=offset+i;
  }
  return new Promise((resolve,reject)=>{
    const worker=new Worker('camera_clearance_worker.mjs',{type:'module'});
    worker.onmessage=e=>{worker.terminate();resolve(OccupancyGrid.from(e.data));};
    worker.onerror=e=>{worker.terminate();reject(e);};
    worker.postMessage({positions,index},[positions.buffer,index.buffer]);
  });
}
function label(text,color='#ffffff') {
  const canvas=document.createElement('canvas');canvas.width=256;canvas.height=96;
  const ctx=canvas.getContext('2d');ctx.fillStyle='#214c36dc';ctx.beginPath();ctx.roundRect(0,8,256,78,24);ctx.fill();ctx.font='bold 32px sans-serif';ctx.fillStyle=color;ctx.textAlign='center';ctx.fillText(text,128,59);
  const texture=new THREE.CanvasTexture(canvas);texture.colorSpace=THREE.SRGBColorSpace;
  const s=new THREE.Sprite(new THREE.SpriteMaterial({map:texture,depthTest:false}));s.scale.set(1.7,.64,1);return s;
}
export class TerritoryWorld {
  constructor(canvas) {
    this.scene=new THREE.Scene();this.scene.background=new THREE.Color(0xa6d5dd);this.scene.fog=new THREE.Fog(0xa6d5dd,44,110);
    this.camera=new THREE.PerspectiveCamera(48,1,.1,160);
    const mobile=this.mobile=matchMedia('(pointer: coarse)').matches;
    this.renderer=new THREE.WebGLRenderer({canvas,antialias:true,powerPreference:'high-performance'});
    // Full device resolution can multiply the fragment work on mobile screens.
    // Start conservatively and adjust only after sustained frame timing changes.
    this.maxPixelRatio=Math.min(devicePixelRatio||1,mobile ? .85 : 1.5);
    this.pixelRatio=Math.min(this.maxPixelRatio,1);
    this.renderer.setPixelRatio(this.pixelRatio);this.renderer.outputColorSpace=THREE.SRGBColorSpace;
    this.renderer.toneMapping=THREE.ACESFilmicToneMapping;this.renderer.toneMappingExposure=1.12;
    this.scene.add(new THREE.HemisphereLight(0xfff5df,0x547646,2.3));const sun=new THREE.DirectionalLight(0xfff4d9,2.4);sun.position.set(-10,22,12);this.scene.add(sun);
    this.ray=new THREE.Raycaster();this.occluders=[];this.faded=new Set();this.bones=[];this.objects=[];this.nodes=[];this.phase=0;this.yaw=0;this.frames=0;
    this.frameTime=0;this.frameSamples=0;this.qualityCooldown=0;
  }
  updateResolution(dt) {
    // Do not react to a single delayed frame (loading, app switching, GC).
    if(dt<=0)return;
    this.frameTime+=dt;this.frameSamples++;
    if(this.frameSamples<60)return;
    const average=this.frameTime/this.frameSamples;
    this.frameTime=0;this.frameSamples=0;
    if(this.qualityCooldown>0){this.qualityCooldown--;return;}
    // Touch devices render at a 30 fps cap, so judge them against 33 ms.
    const target=this.mobile?1/30:1/60;
    const next=average>target*1.3?Math.max(.75,this.pixelRatio-.15)
      :average<target*1.04?Math.min(this.maxPixelRatio,this.pixelRatio+.05)
      :this.pixelRatio;
    if(Math.abs(next-this.pixelRatio)>.001){
      this.pixelRatio=next;this.renderer.setPixelRatio(next);
      this.qualityCooldown=3;
    }
  }
  async load(venue,modelUrl) {
    if(venue.environment.background){const color=new THREE.Color(venue.environment.background);this.scene.background=color;this.scene.fog=new THREE.Fog(color,venue.environment.fogNear??44,venue.environment.fogFar??110);}
    const loader=new GLTFLoader();
    const [v,p,n]=await Promise.all([loader.loadAsync(venue.environment.model),loader.loadAsync(modelUrl),fetch(venue.environment.navigation).then(r=>{if(!r.ok)throw Error('Navigation unavailable');return r.json();})]);
    this.nav=new Navigation(n,venue.days.flatMap(d=>d.interactions));this.scene.add(v.scene);v.scene.updateMatrixWorld(true);
    const occluderPattern=new RegExp(venue.environment.occluderPattern||'(Tree|Palm|House|Pavilion_Roof|Warehouse|Watchtower)');
    v.scene.traverse(o=>{if(o.isMesh&&occluderPattern.test(o.name)){o.material=o.material.clone();this.occluders.push(o);}});
    // Merged worlds (the quarter GLBs) have no named parts to fade, so keep the
    // camera itself in front of anything between it and the player. Until the
    // grid arrives the camera behaves as before; a failed build is harmless.
    this.surfaces=null;
    if(!this.occluders.length){const scene=v.scene;worldSurfaces(scene).then(grid=>{if(scene.parent===this.scene)this.surfaces=grid;},()=>{});}
    // Larger-roster characters share their Home stage GLB. Keep the matching
    // skinned hero and its rig, excluding the stage before measuring/centering.
    const stageMeshes=[];p.scene.traverse(o=>{if(/^(ENV_|ContactShadow)/.test(o.name))stageMeshes.push(o);});
    for(const object of stageMeshes)object.removeFromParent();
    this.player=new THREE.Group();const model=p.scene,bounds=new THREE.Box3().setFromObject(model),scale=1.65/(bounds.max.y-bounds.min.y);
    model.scale.setScalar(scale);model.position.set(-(bounds.max.x+bounds.min.x)*scale/2,-bounds.min.y*scale,-(bounds.max.z+bounds.min.z)*scale/2);
    this.player.add(model);this.scene.add(this.player);this.player.rotation.y=Math.PI;
    model.traverse(o=>{
      if(o.isBone)this.bones.push({o,q:o.quaternion.clone(),name:o.name.toLowerCase()});
      if(o.isMesh)for(const m of (Array.isArray(o.material)?o.material:[o.material])){
        // Illustrated unlit colors retain their palette under the world's ACES lighting.
        if(m.isMeshBasicMaterial)m.toneMapped=false;
      }
    });
    this.characterClips=p.animations.map(clip=>clip.name);
    if(this.characterClips.includes('Idle')&&this.characterClips.includes('Walk')){
      this.characterMixer=new THREE.AnimationMixer(model);
      this.characterActions=Object.fromEntries(p.animations.map(clip=>[clip.name,this.characterMixer.clipAction(clip)]));
      this.characterMotion='Idle';this.characterActions.Idle.play();
      const walk=p.animations.find(clip=>clip.name==='Walk');
      this.characterActions.Walk.setLoop(THREE.LoopRepeat,Infinity);
      // Calibrate clip cadence from its authored leg swing and the displayed leg length.
      const legTrack=walk.tracks.find(track=>/leg_l.*quaternion/i.test(track.name));
      if(legTrack){
        const rest=new THREE.Quaternion().fromArray(legTrack.values,0);let swing=0;
        for(let i=0;i<legTrack.values.length;i+=4)swing=Math.max(swing,rest.angleTo(new THREE.Quaternion().fromArray(legTrack.values,i)));
        const leg=this.bones.find(b=>b.name==='leg_l');
        const legLength=leg?Math.abs(leg.o.position.y)*scale:(bounds.max.y-bounds.min.y)*scale*.25;
        this.characterWalkSpeed=Math.max(.01,2*Math.PI*legLength*Math.sin(swing)/walk.duration);
      }
      // Authored gameplay variants include their stride or wheel circumference.
      // Drive the clip by actual travel, including wheelchair rolling.
      model.traverse(o=>{
        const distance=o.userData?.locomotionDistancePerCycle;
        if(Number.isFinite(distance)&&distance>0)this.characterWalkSpeed=distance*scale/walk.duration;
      });
      this.characterAnimationPosition=new THREE.Vector2();
    }
    const shadow=new THREE.Mesh(new THREE.CircleGeometry(.43,32),new THREE.MeshBasicMaterial({color:0x243b29,transparent:true,opacity:.2,depthWrite:false}));shadow.rotation.x=-Math.PI/2;this.shadow=shadow;this.scene.add(shadow);
    for(const day of venue.days){for(const i of day.interactions)this.objects.push(this.createInteraction(i));this.nodes.push(this.createNode(day));}
    this.evidenceObjects=[];
      for(const day of venue.days)for(const clue of evidencePositions(this.nav,day)){
        const group=new THREE.Group();group.position.set(clue.position.x,clue.position.y+.65,clue.position.z);
        group.add(box(.65,.09,.48,0xf4c65a,0,0,0));group.add(box(.55,.12,.4,0xfff6dc,0,.09,0));
        const ring=mesh(new THREE.TorusGeometry(.5,.035,6,24),0xffdf85);ring.rotation.x=Math.PI/2;ring.position.y=-.5;group.add(ring);
        this.scene.add(group);this.evidenceObjects.push({...clue,group});
      }
      this.venue=venue;
  }
  clearGuide() {
    if(!this.guide)return;
    this.scene.remove(this.guide);
    this.guide.traverse(o=>{o.geometry?.dispose();if(o.material){o.material.map?.dispose();o.material.dispose();}});
    this.guide=null;
  }
  showGuide(target,frontier) {
    this.clearGuide();
    const route=this.nav.route(this.player.position,target.position,frontier);
    const group=new THREE.Group();
    const line=new THREE.Line(new THREE.BufferGeometry().setFromPoints(route.map(p=>new THREE.Vector3(p.x,p.y+.15,p.z))),new THREE.LineBasicMaterial({color:0xffca45,depthTest:false,transparent:true,opacity:.95}));
    line.renderOrder=10;group.add(line);
    const last=route.at(-1),ring=mesh(new THREE.TorusGeometry(.85,.065,8,32),0xffca45);ring.rotation.x=-Math.PI/2;ring.position.set(last.x,last.y+.15,last.z);group.add(ring);
    const text=label('GABAY','#ffdc75');text.position.set(last.x,last.y+2.4,last.z);group.add(text);
    this.scene.add(group);this.guide=group;this.guideTarget={x:last.x,z:last.z};
    return route;
  }
  setPosition(position) {
    const id=this.nav.nearest(position.x,position.z);if(id<0)throw Error('No valid spawn');
    const p=this.nav.point(id);this.player.position.set(p.x,p.y+.025,p.z);this.camera.position.set(p.x,p.y+9,p.z+11);
    this.characterAnimationPosition?.set(p.x,p.z);
  }
  createInteraction(data) {
    const group=new THREE.Group(),h=this.nav.height(data.position.x,data.position.z);group.position.set(data.position.x,(h??.3)+.05,data.position.z);
    let lid;
    if(data.kind==='chest'){
      group.add(box(.85,.5,.62,0x95613b,0,.3,0));for(const x of [-.31,.31])group.add(box(.075,.52,.66,0xe5ba54,x,.3,0));group.add(box(.17,.2,.05,0xf4d269,0,.42,.34));
      lid=new THREE.Group();lid.position.set(0,.56,-.3);lid.add(box(.88,.18,.65,0xb17a46,0,.06,.3));for(const x of [-.31,.31])lid.add(box(.075,.2,.67,0xe5ba54,x,.06,.3));group.add(lid);
    }else if(data.kind==='npc'){
      const colors={Mangingisda:0x3790a0,Gabay:0x567d43,Tagapagbantay:0xb8964f,Mangangalakal:0x986444,Guro:0x725ba0};
      const body=mesh(new THREE.CylinderGeometry(.21,.29,.6,8),colors[data.role]??0x527b51);body.position.y=.75;group.add(body);
      const head=mesh(new THREE.SphereGeometry(.25,12,10),0xdca977);head.position.y=1.25;group.add(head);
      for(const x of [-.12,.12])group.add(box(.17,.38,.22,0x4c3b32,x,.25,0));
      for(const x of [-.3,.3])group.add(box(.13,.44,.15,0xdca977,x,.79,0));
      const hat=mesh(new THREE.ConeGeometry(.43,.18,12),0xd7b771);hat.position.y=1.49;group.add(hat);
      for(const x of [-.085,.085]){const eye=mesh(new THREE.SphereGeometry(.025,6,6),0x242b24);eye.position.set(x,1.27,.233);group.add(eye);}
      const name=label(data.role);name.position.y=1.95;group.add(name);
    }else{
      const marker=mesh(new THREE.OctahedronGeometry(.16),0xf4d168);marker.position.y=1;group.add(marker);
    }
    const ring=mesh(new THREE.TorusGeometry(.64,.025,6,36),0xf0c75f);ring.rotation.x=Math.PI/2;ring.position.y=.04;group.add(ring);
    const sparkles=new THREE.Group();for(let i=0;i<6;i++){const s=mesh(new THREE.OctahedronGeometry(.035),0xffdf85);s.position.set(Math.cos(i)*.5,.7,Math.sin(i)*.5);sparkles.add(s);}group.add(sparkles);
    this.scene.add(group);return {...data,group,lid,ring,sparkles,claimed:false,burst:0};
  }
  createNode(day) {
    const group=new THREE.Group();group.position.set(day.destination.x,(this.nav.height(day.destination.x,day.destination.z)??.5)+.03,day.destination.z);
    const ring=mesh(new THREE.TorusGeometry(1.05,.045,8,48),0x608567);ring.rotation.x=Math.PI/2;group.add(ring);
    const text=label(`DAY ${day.number}`);text.position.set(0,2.6,0);group.add(text);this.scene.add(group);return {id:day.id,group,ring,text};
  }
  sync(state) {
    this.clearGuide();this.state=state;
      for(const o of this.evidenceObjects||[])o.group.visible=o.dayId===state.currentDayId&&!(state.explorationClues||[]).includes(o.id);
      const claimed=new Set(state.claims);
    for(const o of this.objects){o.claimed=claimed.has(o.id);const active=o.dayId===state.currentDayId;o.ring.visible=active&&!o.claimed;o.sparkles.visible=active&&!o.claimed;}
    for(const n of this.nodes){const status=state.statuses[n.id];n.ring.material.color.set(status==='locked'?0x647766:status==='completed'?0x298253:0xf4c65a);n.text.material.opacity=status==='locked'?.45:1;}
    if(this.gate)this.scene.remove(this.gate);
    if(Object.values(state.statuses).includes('locked')){
      const id=this.nav.nearest(0,state.frontier+.3);if(id>=0){const p=this.nav.point(id),g=new THREE.Group();g.position.set(p.x,p.y,p.z);const m=new THREE.MeshBasicMaterial({color:0xf2d780,transparent:true,opacity:.28,side:THREE.DoubleSide});const pane=new THREE.Mesh(new THREE.PlaneGeometry(5,1.8),m);pane.position.y=.9;g.add(pane);const text=label('🔒 NEXT DAY');text.position.y=2.3;g.add(text);this.gate=g;this.scene.add(g);}
    }
  }
  viewPitch(x,base,z,pitch,distance) {
    // Before pulling the camera in, raise or lower it so the player stays in
    // view from the usual distance. Keep the previous adjustment while it is
    // still clear so the camera does not flip between angles.
    const head=base+1.2,clearAt=angle=>{const r=Math.cos(angle)*distance;return this.surfaces.clearFraction(x,head,z,x+Math.sin(this.yaw)*r,base+.8+Math.sin(angle)*distance,z+Math.cos(this.yaw)*r);};
    const usable=.7,low=.15,high=1.35;
    if(clearAt(pitch)>=usable){this.pitchShift=0;return pitch;}
    const kept=pitch+(this.pitchShift??0);
    if(this.pitchShift&&kept>=low&&kept<=high&&clearAt(kept)>=usable)return kept;
    let best=pitch,bestClear=-1;
    for(let step=1;step<=12;step++)for(const angle of [pitch+step*.1,pitch-step*.1]){
      if(angle<low||angle>high)continue;
      const clear=clearAt(angle);
      if(clear>=usable){this.pitchShift=angle-pitch;return angle;}
      if(clear>bestClear){bestClear=clear;best=angle;}
    }
    this.pitchShift=best-pitch;return best;
  }
  render(dt,{moving=false,jump=0,cinematic=false}={},sampleQuality=true) {
    if(sampleQuality)this.updateResolution(dt);
    for(const o of this.evidenceObjects||[])if(o.group.visible){o.group.rotation.y+=dt*.4;o.group.position.y=o.position.y+.65+Math.sin(performance.now()*.002)*.12;}
      this.frames++;const w=innerWidth,h=innerHeight;
    if(this.width!==w||this.height!==h){this.width=w;this.height=h;this.renderer.setSize(w,h,false);this.camera.aspect=w/h;this.camera.updateProjectionMatrix();}
    if(this.player){
      const p=this.player.position,base=this.nav.height(p.x,p.z)??p.y;
      this.baseY=this.baseY===undefined?base:this.baseY+(base-this.baseY)*Math.min(1,dt*20);p.y=this.baseY+.025+jump;
      this.shadow.position.set(p.x,base+.035,p.z);this.shadow.scale.setScalar(1-jump*.2);
      if(moving)this.phase+=dt*10;
      if(this.characterMixer){
        const next=moving?'Walk':'Idle';
        if(next!==this.characterMotion){const previous=this.characterActions[this.characterMotion],action=this.characterActions[next];action.reset().play();previous.crossFadeTo(action,.18,false);this.characterMotion=next;}
        if(moving&&dt>0&&this.characterWalkSpeed&&this.characterAnimationPosition){
          const distance=Math.hypot(p.x-this.characterAnimationPosition.x,p.z-this.characterAnimationPosition.y);
          this.characterActions.Walk.setEffectiveTimeScale(distance/(dt*this.characterWalkSpeed));
        }
        this.characterAnimationPosition?.set(p.x,p.z);
        this.characterMixer.update(dt);
      }else for(const b of this.bones){b.o.quaternion.copy(b.q);if(moving){const sign=b.name.endsWith('_l')?1:-1;const amount=b.name.includes('leg')?.38:b.name.includes('arm')?-.15:0;b.o.rotateX(Math.sin(this.phase)*amount*sign);}}
      const distance=cinematic?15:13,pitch=this.surfaces?this.viewPitch(p.x,base,p.z,this.pitch??.65,distance):this.pitch??.65,radius=Math.cos(pitch)*distance,desired=new THREE.Vector3(p.x+Math.sin(this.yaw)*radius,base+.8+Math.sin(pitch)*distance,p.z+Math.cos(this.yaw)*radius);
      if(this.venue.environment.cameraGroundClearance){desired.y=Math.max(desired.y,(this.nav.height(desired.x,desired.z)??-Infinity)+this.venue.environment.cameraGroundClearance);}
      this.camera.position.lerp(desired,1-Math.exp(-dt*6));if(this.venue.environment.cameraGroundClearance)this.camera.position.y=Math.max(this.camera.position.y,(this.nav.height(this.camera.position.x,this.camera.position.z)??-Infinity)+this.venue.environment.cameraGroundClearance);const target=new THREE.Vector3(p.x-Math.sin(this.yaw)*1.2,base+.8,p.z-Math.cos(this.yaw)*1.2);
      if(this.surfaces){
        // Last resort when no camera angle sees the player: snap in front of the
        // blocking surface at once; the lerp above eases back out.
        const c=this.camera.position,head=base+1.2,clear=this.surfaces.clearFraction(p.x,head,p.z,c.x,c.y,c.z);
        if(clear<1)c.set(p.x+(c.x-p.x)*clear,head+(c.y-head)*clear,p.z+(c.z-p.z)*clear);
      }
      this.camera.lookAt(target);
      const direction=target.clone().sub(this.camera.position);this.ray.set(target,direction.clone().normalize().negate());this.ray.far=direction.length()-.4;const covered=new Set(this.ray.intersectObjects(this.occluders,false).map(h=>h.object));
      for(const o of this.faded)if(!covered.has(o)){o.material.opacity=1;o.material.transparent=false;o.material.depthWrite=true;}
      for(const o of covered){o.material.transparent=true;o.material.opacity=.22;o.material.depthWrite=false;}this.faded=covered;this.ray.far=Infinity;
      for(const n of this.nodes)n.text.visible=Math.hypot(p.x-n.group.position.x,p.z-n.group.position.z)<24;
      for(const o of this.objects){if(o.lid)o.lid.rotation.x+=((o.claimed?-1.5:0)-o.lid.rotation.x)*Math.min(1,dt*8);o.sparkles.rotation.y+=dt*.5;for(let i=0;i<6;i++)o.sparkles.children[i].position.y=.75+Math.sin(performance.now()*.0015+i)*.2+(o.burst>0?(2-o.burst):0);o.burst=Math.max(0,o.burst-dt);o.sparkles.visible=o.burst>0||(!o.claimed&&o.dayId===this.state?.currentDayId);}
    }
    this.renderer.render(this.scene,this.camera);
  }
}
