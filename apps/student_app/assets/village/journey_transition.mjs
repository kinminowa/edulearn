/** Short, observable travel through the world; no position teleport on day completion. */
export class JourneyTransition {
  constructor(route,onArrive){this.route=route;this.onArrive=onArrive;this.phase='celebrate';this.time=0;this.index=0;this.distance=route.slice(1).reduce((n,p,i)=>n+Math.hypot(p.x-route[i].x,p.z-route[i].z),0);this.speed=Math.max(3,Math.min(12,this.distance/4));}
  update(dt,position){
    if(this.phase==='awaiting')return {jump:0,moving:false};
    this.time+=dt;
    if(this.phase==='celebrate'){if(this.time<.85)return {jump:Math.sin(this.time/.85*Math.PI)*.7,moving:false};this.phase='travel';this.time=0;}
    let budget=dt*this.speed;
    while(this.index<this.route.length&&budget>0){const p=this.route[this.index],dx=p.x-position.x,dz=p.z-position.z,d=Math.hypot(dx,dz);if(d<.001){this.index++;continue;}const step=Math.min(d,budget);position.x+=dx/d*step;position.z+=dz/d*step;budget-=step;if(d<=step+.001)this.index++;this.heading=Math.atan2(dx,dz);}
    if(this.index>=this.route.length){this.phase='land';if(this.time>0){this.time=0;}}
    if(this.phase==='land'){this.phase='awaiting';this.onArrive();return {jump:0,moving:false};}
    return {jump:Math.abs(Math.sin(this.time*5))*.12,moving:true};
  }
}
