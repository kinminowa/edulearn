export class TouchController {
  constructor(canvas,stick,knob,onInteract,onEscape){
    Object.assign(this,{canvas,stick,knob});this.keys=new Set();this.axis={x:0,z:0};this.yaw=0;this.pitch=.65;let pointer,look,lastX,lastY;
    const update=e=>{if(e.pointerId!==pointer)return;const r=stick.getBoundingClientRect();let x=(e.clientX-r.x-r.width/2)/38,z=(e.clientY-r.y-r.height/2)/38;const length=Math.max(1,Math.hypot(x,z));x/=length;z/=length;this.axis={x,z};knob.style.transform=`translate(${x*30}px,${z*30}px)`;};
    stick.onpointerdown=e=>{pointer=e.pointerId;stick.setPointerCapture(pointer);update(e);};stick.onpointermove=update;
    for(const event of ['pointerup','pointercancel','lostpointercapture'])stick.addEventListener(event,()=>{pointer=null;this.axis={x:0,z:0};knob.style.transform='';});
    canvas.onpointerdown=e=>{look=e.pointerId;lastX=e.clientX;lastY=e.clientY;canvas.setPointerCapture(look);};canvas.onpointermove=e=>{if(e.pointerId===look&&!this.locked){this.yaw-=(e.clientX-lastX)*.007;this.pitch=Math.max(.28,Math.min(1.15,this.pitch+(e.clientY-lastY)*.005));lastX=e.clientX;lastY=e.clientY;}};canvas.onpointerup=canvas.onpointercancel=()=>look=null;canvas.addEventListener('lostpointercapture',()=>look=null);
    window.addEventListener('keydown',e=>{if(['KeyW','KeyA','KeyS','KeyD','ArrowUp','ArrowDown','ArrowLeft','ArrowRight','KeyE'].includes(e.code)){e.preventDefault();this.keys.add(e.code);if(e.code==='KeyE'&&!this.locked)onInteract();}if(e.code==='Escape')onEscape();});
    window.addEventListener('keyup',e=>this.keys.delete(e.code));window.addEventListener('blur',()=>this.reset());
  }
  reset(){this.axis={x:0,z:0};this.keys.clear();this.knob.style.transform='';}
  movement(){if(this.locked)return {x:0,z:0,speed:0};const k=this.keys;let x=this.axis.x+(k.has('KeyD')||k.has('ArrowRight')?1:0)-(k.has('KeyA')||k.has('ArrowLeft')?1:0),z=this.axis.z+(k.has('KeyS')||k.has('ArrowDown')?1:0)-(k.has('KeyW')||k.has('ArrowUp')?1:0);const len=Math.max(1,Math.hypot(x,z));x/=len;z/=len;return {x:x*Math.cos(this.yaw)+z*Math.sin(this.yaw),z:-x*Math.sin(this.yaw)+z*Math.cos(this.yaw),speed:2.5+2*Math.min(1,Math.hypot(x,z))};}
}
