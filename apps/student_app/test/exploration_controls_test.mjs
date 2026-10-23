import assert from 'node:assert/strict';
import {TouchController} from '../assets/village/touch_controller.mjs';
globalThis.window=new EventTarget();
class Surface extends EventTarget {
 style={};getBoundingClientRect(){return {x:0,y:0,width:112,height:112};}
 setPointerCapture(){}
}
const canvas=new Surface(),stick=new Surface(),knob=new Surface();
const controls=new TouchController(canvas,stick,knob,()=>{},()=>{});
stick.onpointerdown({pointerId:1,clientX:56,clientY:37});
const walk=controls.movement();
assert(walk.speed>2.5&&walk.speed<4.5);
stick.onpointermove({pointerId:1,clientX:56,clientY:18});
assert.equal(controls.movement().speed,4.5);
canvas.onpointerdown({pointerId:2,clientX:100,clientY:100});
canvas.onpointermove({pointerId:2,clientX:1100,clientY:100});
assert(Math.abs(controls.yaw)>Math.PI*2); // unrestricted horizontal orbit
assert(controls.movement().x!==0); // movement follows the camera direction
canvas.onpointermove({pointerId:2,clientX:1100,clientY:1000});
assert.equal(controls.pitch,1.15);
canvas.onpointermove({pointerId:2,clientX:1100,clientY:-1000});
assert.equal(controls.pitch,.28);
controls.locked=true;const yaw=controls.yaw;
canvas.onpointermove({pointerId:2,clientX:2000,clientY:100});
assert.equal(controls.yaw,yaw);assert.equal(controls.movement().speed,0);
controls.locked=false;stick.dispatchEvent(new Event('pointerup'));
assert.equal(controls.movement().x,0);assert.equal(controls.movement().z,0);
controls.keys.add('KeyW');assert.equal(controls.movement().speed,4.5);
controls.reset();assert.equal(controls.movement().z,0);
console.log('PASS: automatic walk/jog, release-to-stop, independent 360° orbit, bounded tilt and modal pause.');
