import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {fitWholeMap} from '../assets/village/previews/fit-camera.mjs';
const dot=(a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2];
for(let quarter=1;quarter<=4;quarter++) {
  test(`Q${quarter}: real map, chapter pins and avatar fit through a full rotation at phone sizes`,()=>{
    const metadata=JSON.parse(readFileSync(new URL(`../assets/village/previews/q${quarter}-preview.json`,import.meta.url)));
    const glb=readFileSync(new URL(`../assets/village/previews/q${quarter}-preview.glb`,import.meta.url));
    assert.equal(metadata.positions.length,[5,5,7,7][quarter-1]);assert.ok(metadata.hull.length>4);assert.ok(metadata.triangles<=80001);assert.ok(glb.length<5*1024*1024);
    const document=JSON.parse(glb.subarray(20,20+glb.readUInt32LE(12)).toString());
    assert.equal(document.meshes.length,1);assert.ok(document.materials.every(m=>m.extensions.KHR_materials_unlit));
    for(const [width,height] of [[390,652],[320,376],[844,198]]) {
      for(const tilt of [25,35,50,70]) {
        const phi=tilt*Math.PI/180;
        for(let degree=0;degree<360;degree+=10) {
          const theta=degree*Math.PI/180,right=[Math.cos(theta),0,-Math.sin(theta)],up=[-Math.cos(phi)*Math.sin(theta),Math.sin(phi),-Math.cos(phi)*Math.cos(theta)];
          for(let active=0;active<metadata.positions.length;active++) {
            const frame=fitWholeMap(metadata.hull,metadata.positions,active,{right,up,width,height});
            const project=p=>[(dot(p,right)-frame.left)/(frame.right-frame.left)*width,(frame.top-dot(p,up))/(frame.top-frame.bottom)*height];
            for(const p of metadata.hull){const [x,y]=project(p);assert.ok(x>=-.1&&x<=width+.1&&y>=-.1&&y<=height+.1,`Q${quarter} map clipped at ${degree}°`);}
            for(const p of metadata.positions){const [x,y]=project(p);assert.ok(x>=17&&x<=width-17&&y>=17&&y<=height-17,`Q${quarter} chapter pin clipped`);}
            const [x,y]=project(metadata.positions[active]);assert.ok(x>=29&&x<=width-29&&y>=100&&y<=height-17,`Q${quarter} avatar clipped at ${degree}°`);
          }
        }
      }
    }
  });
}
