import fs from 'node:fs';import assert from 'node:assert/strict';
import {blocked,move,nearest,onBridge} from '../assets/village/logic.mjs';
const c=JSON.parse(fs.readFileSync(new URL('../assets/village/collision.json',import.meta.url)));const rewards=JSON.parse(fs.readFileSync(new URL('../assets/village/rewards.json',import.meta.url))).rewards.filter(r=>r.level===1);
assert(blocked(20,0,c));assert(blocked(8,-37,c));assert(onBridge(-2.2077,-37.021,c));assert(!blocked(-2.2077,-37.021,c));
const p={x:0,z:-2.5};move(p,0,-3,c);assert(p.z<-5);assert.equal(nearest({x:4.8,z:-11},rewards,new Set()).id,rewards[0].id);assert.equal(nearest({x:4.8,z:-11},rewards,new Set([rewards[0].id])),undefined);
// Flood-fill reachable positions, including the diagonal bridge, from the real spawn.
const step=.25,key=(x,z)=>`${x},${z}`;const queue=[[0,-10]],seen=new Set([key(0,-10)]);let head=0;const found=new Set();
while(head<queue.length){const [x,z]=queue[head++];for(const r of rewards)if(Math.hypot(x*step-r.position.x,z*step-r.position.z)<r.radius-.3)found.add(r.id);for(const [dx,dz] of [[1,0],[-1,0],[0,1],[0,-1]]){const nx=x+dx,nz=z+dz,k=key(nx,nz);if(!seen.has(k)&&!blocked(nx*step,nz*step,c)){seen.add(k);queue.push([nx,nz]);}}}
assert.equal(found.size,6,`Only reachable: ${[...found]}`);console.log('PASS collisions, river, proximity, movement and all six reward locations reachable;',seen.size,'walkable samples');
