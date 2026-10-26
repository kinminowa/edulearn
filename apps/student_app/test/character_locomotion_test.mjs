import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const assets = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../assets/models');
const original = ['rizal', 'gabriela', 'andres', 'melchora'];
const expanded = ['emilio_jacinto','emilio_aguinaldo','apolinario_mabini','antonio_luna',
  'gregorio_del_pilar','manuel_quezon','sergio_osmena','josefa_llanes_escoda',
  'jose_abad_santos','manuel_roxas','elpidio_quirino','ramon_magsaysay',
  'carlos_garcia','diosdado_macapagal'];

for (const id of [...original, ...expanded]) test(id+' has weighted, animated gameplay locomotion',()=>{
  const bytes=fs.readFileSync(path.join(assets,id+(original.includes(id)?'_updated_v1.glb':'_gameplay_v1.glb')));
  assert.equal(bytes.readUInt32LE(0),0x46546c67);
  const length=bytes.readUInt32LE(12),g=JSON.parse(bytes.subarray(20,20+length)),binary=28+length;
  const walk=g.animations.find(a=>a.name==='Walk');
  assert.ok(walk);assert.ok(g.animations.some(a=>a.name==='Idle'));
  assert.ok(g.animations.some(a=>a.name==='Greeting'));
  const prefix=id==='apolinario_mabini'?'wheel_':'leg_';
  const nodes=g.nodes.map((n,index)=>({name:n.name,index})).filter(n=>n.name?.startsWith(prefix));
  assert.equal(nodes.length,2);
  function accessor(index){
    const a=g.accessors[index],v=g.bufferViews[a.bufferView],size={5121:1,5123:2,5126:4}[a.componentType],width={SCALAR:1,VEC2:2,VEC3:3,VEC4:4}[a.type];
    assert.ok(size&&width);
    return Array.from({length:a.count},(_,i)=>Array.from({length:width},(_,k)=>{
      const offset=binary+(v.byteOffset||0)+(a.byteOffset||0)+i*(v.byteStride||width*size)+k*size;
      return a.componentType===5126?bytes.readFloatLE(offset):size===1?bytes.readUInt8(offset):bytes.readUInt16LE(offset);
    }));
  }
  const greeting=g.animations.find(a=>a.name==='Greeting');
  assert.ok(greeting.channels.some(c=>{
    if(c.target.path!=='rotation')return false;
    const values=accessor(greeting.samplers[c.sampler].output);
    return values.some(v=>v.some((n,k)=>Math.abs(n-values[0][k])>.01));
  }),'Greeting must retain real motion');
  for(const bone of nodes){
    const channel=walk.channels.find(c=>c.target.node===bone.index&&c.target.path==='rotation');
    assert.ok(channel,'Missing rotation channel for '+bone.name);
    const values=accessor(walk.samplers[channel.sampler].output);
    assert.ok(values.some(v=>v.some((n,k)=>Math.abs(n-values[0][k])>.05)),'Constant rotation '+bone.name);
    let weighted=0;
    for(const node of g.nodes.filter(n=>n.mesh!==undefined&&n.skin!==undefined)){
      const joint=g.skins[node.skin].joints.indexOf(bone.index);if(joint<0)continue;
      for(const p of g.meshes[node.mesh].primitives){
        const joints=accessor(p.attributes.JOINTS_0),weights=accessor(p.attributes.WEIGHTS_0);
        for(let i=0;i<joints.length;i++){
          assert.ok(Math.abs(weights[i].reduce((a,b)=>a+b,0)-1)<.002,'Unnormalized skin weights');
          if(joints[i].some((j,k)=>j===joint&&weights[i][k]>.01))weighted++;
        }
      }
    }
    assert.ok(weighted>30,'Unweighted motion bone '+bone.name);
  }
  if(expanded.includes(id)){
    assert.ok(!g.nodes.some(n=>/^(ENV_|ContactShadow)/.test(n.name||'')));
    assert.ok(g.nodes.some(n=>Number.isFinite(n.extras?.locomotionDistancePerCycle)&&n.extras.locomotionDistancePerCycle>0));
  }
});
