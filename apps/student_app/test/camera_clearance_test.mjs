import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {OccupancyGrid} from '../assets/village/camera_clearance.mjs';
import {Navigation} from '../assets/village/navigation.mjs';

// Two triangles per axis-aligned quad, as world-space xyz triples.
const quad=(a,b,c,d)=>[...a,...b,...c,...a,...c,...d];
const scene=(...quads)=>OccupancyGrid.fromTriangles(new Float32Array(quads.flat()));
const ground=quad([-20,0,-20],[20,0,-20],[20,0,20],[-20,0,20]);

test('open ground keeps the full camera distance',()=>{
  const grid=scene(ground);
  assert.equal(grid.clearFraction(0,1.2,0,0,9,10),1);
});

test('a roof between player and camera pulls the camera in front of it',()=>{
  const roof=quad([-5,6,4],[5,6,4],[5,6,10],[-5,6,10]);
  const grid=scene(ground,roof),clear=grid.clearFraction(0,1.2,0,0,9,10);
  assert.ok(clear>0&&clear<1);
  // The line reaches the roof (y=6) at z≈6.2; the camera must stop below and before it.
  const y=1.2+(9-1.2)*clear,z=10*clear;
  assert.ok(y<6&&z<6.2,`camera left at y=${y.toFixed(2)} z=${z.toFixed(2)}`);
});

test('a canopy above the sight line does not block it',()=>{
  const canopy=quad([-3,3,-3],[3,3,-3],[3,3,3],[-3,3,3]);
  // Camera off to the side and low enough to look in under the canopy.
  assert.equal(scene(ground,canopy).clearFraction(0,1.2,0,10,2,0),1);
});

test('a vertical wall with no footprint still blocks',()=>{
  const wall=quad([-5,0,5],[5,0,5],[5,10,5],[-5,10,5]);
  assert.ok(scene(ground,wall).clearFraction(0,1.2,0,0,9,10)<.5);
});

test('a grid posted back from the build worker still answers queries',()=>{
  const wall=quad([-5,0,5],[5,0,5],[5,10,5],[-5,10,5]),built=scene(ground,wall);
  const restored=OccupancyGrid.from(structuredClone(built));
  assert.equal(restored.clearFraction(0,1.2,0,0,9,10),built.clearFraction(0,1.2,0,0,9,10));
  assert.ok(restored.occupied(0,5,5));
});

test('surfaces right beside the player are ignored',()=>{
  const eave=quad([-2,2,-1],[2,2,-1],[2,2,1],[-2,2,1]);
  assert.equal(scene(ground,eave).clearFraction(0,1.2,0,0,1.6,1),1);
});

test('a rock pressed against the player never leaves the camera inside it',()=>{
  // Slab 1 m behind the player, inside the zone the first check skips.
  const rock=quad([-5,0,1],[5,0,1],[5,12,1],[-5,12,1]),grid=scene(ground,rock);
  const clear=grid.clearFraction(0,1.2,0,0,9,10),length=Math.hypot(7.8,10);
  assert.ok(clear*length<1.5);
  assert.ok(!grid.occupied(0,1.2+7.8*clear,10*clear),'camera left inside the rock');
});

for(let quarter=1;quarter<=4;quarter++) {
  test(`Q${quarter}: occupancy matches the walkable ground and leaves head room`,()=>{
    const root=new URL(`../assets/village/quarters/q${quarter}/q${quarter}_gameplay_setting`,import.meta.url);
    const glb=readFileSync(new URL(`${root}.glb`)),length=glb.readUInt32LE(12);
    const document=JSON.parse(glb.subarray(20,20+length).toString()),binary=glb.subarray(28+length);
    const node=document.nodes[0],scale=node.scale??[1,1,1],offset=node.translation??[0,0,0],primitive=document.meshes[0].primitives[0];
    const read=(id,Type)=>{const a=document.accessors[id],v=document.bufferViews[a.bufferView],at=binary.byteOffset+(v.byteOffset??0)+(a.byteOffset??0);return new Type(binary.buffer.slice(at,at+a.count*Type.BYTES_PER_ELEMENT*(Type===Float32Array?3:1)));};
    const positions=read(primitive.attributes.POSITION,Float32Array);
    const index=read(primitive.indices,document.accessors[primitive.indices].componentType===5125?Uint32Array:Uint16Array);
    for(let i=0;i<positions.length;i++)positions[i]=positions[i]*scale[i%3]+offset[i%3];
    const grid=OccupancyGrid.fromTriangles(positions,index);
    const nav=new Navigation(JSON.parse(readFileSync(new URL(`${root}.navigation.json`))));
    let walkable=0,grounded=0,headroom=0;
    for(let id=0;id<nav.heights.length;id+=5){
      const y=nav.heights[id];if(y===null)continue;const p=nav.point(id);walkable++;
      // Navigation was baked from separate walkable meshes, so a few cells sit
      // off the visible surface (Q2 ~14%); a misplaced or rescaled world scores near 0.
      if([-.6,-.3,0,.2].some(dy=>grid.occupied(p.x,y+dy,p.z)))grounded++;
      if(!grid.occupied(p.x,y+1.2,p.z))headroom++;
    }
    assert.ok(walkable>100);
    assert.ok(grounded/walkable>.8,`only ${(100*grounded/walkable).toFixed(1)}% of walkable cells sit on a surface`);
    assert.ok(headroom/walkable>.8,`only ${(100*headroom/walkable).toFixed(1)}% of walkable cells have head room`);
  });
}
