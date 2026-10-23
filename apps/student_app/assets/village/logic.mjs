export function onBridge(x,z,data,r=0){const b=data.bridge;if(!b)return false;const dx=x-b.x,dy=-(z-b.z);return Math.abs(dx*Math.cos(b.angle)+dy*Math.sin(b.angle))<b.halfWidth-r&&Math.abs(-dx*Math.sin(b.angle)+dy*Math.cos(b.angle))<b.halfLength;}
export function blocked(x,z,data,r=.28){
 const b=data.bounds;
 if(x<b.minX+r||x>b.maxX-r||z<b.minZ+r||z>b.maxZ-r)return true;
 if(data.river&&z>data.river.minZ-r&&z<data.river.maxZ+r&&!onBridge(x,z,data,r))return true;
 return data.colliders.some(c=>c.kind==='circle'?Math.hypot(x-c.x,z-c.z)<c.radius+r:x>c.minX-r&&x<c.maxX+r&&z>c.minZ-r&&z<c.maxZ+r);
}
export function move(position,dx,dz,data){
 const steps=Math.max(1,Math.ceil(Math.hypot(dx,dz)/.12));
 for(let i=0;i<steps;i++){if(!blocked(position.x+dx/steps,position.z,data))position.x+=dx/steps;if(!blocked(position.x,position.z+dz/steps,data))position.z+=dz/steps;}
 return position;
}
export function nearest(position,rewards,claims){return rewards.filter(r=>!claims.has(r.id)&&Math.hypot(position.x-r.position.x,position.z-r.position.z)<=r.radius).sort((a,b)=>Math.hypot(position.x-a.position.x,position.z-a.position.z)-Math.hypot(position.x-b.position.x,position.z-b.position.z))[0];}
