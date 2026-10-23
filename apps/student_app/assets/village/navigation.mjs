/** Navigation baked from the supplied Blender walkable meshes, with sea and scenery excluded. */
export class Navigation {
  constructor(data,interactions=[]) {
    Object.assign(this,data);this.obstacles=new Set();
    for(const o of interactions.filter(o=>o.kind==='npc'||o.kind==='chest')){
      for(let z=-2;z<=2;z++)for(let x=-2;x<=2;x++){
        const id=this.cell(o.position.x+x*this.step,o.position.z+z*this.step);
        if(id>=0){const p=this.point(id);if(Math.hypot(p.x-o.position.x,p.z-o.position.z)<.55)this.obstacles.add(id);}
      }
    }
  }
  cell(x,z) { const ix=Math.round((x-this.minX)/this.step),iz=Math.round((z-this.minZ)/this.step); return ix<0||iz<0||ix>=this.nx||iz>=this.nz ? -1 : iz*this.nx+ix; }
  point(id) { return {x:this.minX+(id%this.nx)*this.step,z:this.minZ+Math.floor(id/this.nx)*this.step,y:this.heights[id]}; }
  height(x,z) { const id=this.cell(x,z); return id<0 ? null : this.heights[id]; }
  valid(id,frontier=-Infinity) { return id>=0&&id<this.heights.length&&this.heights[id]!==null&&!this.obstacles.has(id)&&this.point(id).z>=frontier; }
  nearest(x,z,frontier=-Infinity) {
    const id=this.cell(x,z);if(this.valid(id,frontier))return id;
    let best=-1,distance=Infinity;
    for(let dz=-8;dz<=8;dz++)for(let dx=-8;dx<=8;dx++){
      const n=this.cell(x+dx*this.step,z+dz*this.step);
      if(this.valid(n,frontier)){const p=this.point(n),d=Math.hypot(p.x-x,p.z-z);if(d<distance){distance=d;best=n;}}
    }
    return best;
  }
  neighbors(id,frontier) {
    const p=this.point(id),result=[];
    for(const [dx,dz] of [[1,0],[-1,0],[0,1],[0,-1]]){
      const n=this.cell(p.x+dx*this.step,p.z+dz*this.step);
      if(this.valid(n,frontier)&&Math.abs(this.heights[n]-this.heights[id])<.7)result.push(n);
    }
    return result;
  }
  route(start,end,frontier=-Infinity) {
    const a=this.nearest(start.x,start.z,frontier),b=this.nearest(end.x,end.z,frontier);
    if(a<0||b<0)throw Error('Destination is not on walkable ground');
    const queue=[a],parents=new Map([[a,-1]]);let head=0;
    while(head<queue.length){const n=queue[head++];if(n===b)break;for(const next of this.neighbors(n,frontier))if(!parents.has(next)){parents.set(next,n);queue.push(next);}}
    if(!parents.has(b))throw Error('No safe route to this destination');
    const full=[];let n=b;while(n!==-1){full.unshift(this.point(n));n=parents.get(n);}
    // Remove collinear cells; movement still visits every turn in the walkable route.
    const path=full.filter((p,i)=>i===0||i===full.length-1||Math.abs((p.x-full[i-1].x)*(full[i+1].z-p.z)-(p.z-full[i-1].z)*(full[i+1].x-p.x))>.001);
    return path;
  }
  move(position,dx,dz,frontier) {
    const steps=Math.max(1,Math.ceil(Math.hypot(dx,dz)/.1));
    for(let n=0;n<steps;n++){
      for(const axis of ['x','z']){
        const next={x:position.x,z:position.z};next[axis]+=(axis==='x'?dx:dz)/steps;
        const h=this.height(next.x,next.z),current=this.height(position.x,position.z);
        if(this.valid(this.cell(next.x,next.z),frontier)&&h!==null&&current!==null&&Math.abs(h-current)<.7)position[axis]=next[axis];
      }
    }
    return position;
  }
}
