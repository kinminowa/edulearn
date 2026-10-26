import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';
const source=(await readFile(new URL('../assets/village/territory_world.mjs',import.meta.url),'utf8'))
  .replace(/^import .*;\r?\n/gm,'').replace('export class TerritoryWorld','class TerritoryWorld');
const scope={};
vm.runInNewContext(source+'\nglobalThis.worldClass=TerritoryWorld;',scope);
function fixture(valid=true) {
  const point={x:20.6,y:3,z:17};
  const position={set(x,y,z){Object.assign(this,{x,y,z});}};
  const basis={x:0,y:0,set(x,y){Object.assign(this,{x,y});}};
  return {point,basis,world:{nav:{nearest:()=>valid?0:-1,point:()=>point},
    player:{position},camera:{position:{set(){}}},characterAnimationPosition:basis}};
}
test('spawn and teleport reset the animation distance origin to actual ground position',()=>{
  const {world,point,basis}=fixture();
  scope.worldClass.prototype.setPosition.call(world,{x:20,z:17});
  assert.equal(world.player.position.x,point.x);
  assert.equal(basis.x,point.x);
  assert.equal(basis.y,point.z);
  assert.ok(Math.hypot(point.x+.04-basis.x,point.z-basis.y)<.041);
});
test('invalid spawns do not change player or animation position',()=>{
  const {world,basis}=fixture(false);
  assert.throws(()=>scope.worldClass.prototype.setPosition.call(world,{x:0,z:0}),/No valid spawn/);
  assert.deepEqual({x:basis.x,y:basis.y},{x:0,y:0});
  assert.equal(world.player.position.x,undefined);
});
