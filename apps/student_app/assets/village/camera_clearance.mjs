/**
 * Coarse surface occupancy of a merged world mesh. The quarter worlds are one
 * mesh each, so named occluders cannot fade; instead the follow camera moves
 * in front of whatever roof, wall or hillside would hide the player. Cells mark
 * surfaces only, so lines passing under canopies and eaves stay clear.
 */
export class OccupancyGrid {
  constructor(minX,minY,minZ,maxX,maxY,maxZ,step=.5) {
    Object.assign(this,{minX,minY,minZ,step});
    this.nx=Math.ceil((maxX-minX)/step)+1;this.ny=Math.ceil((maxY-minY)/step)+1;this.nz=Math.ceil((maxZ-minZ)/step)+1;
    this.bits=new Uint32Array(Math.ceil(this.nx*this.ny*this.nz/32));
  }
  /** Builds from world-space triangles: positions as xyz triples, optional index. */
  static fromTriangles(positions,index,step=.5) {
    const min=[Infinity,Infinity,Infinity],max=[-Infinity,-Infinity,-Infinity];
    for(let i=0;i<positions.length;i++){const k=i%3;if(positions[i]<min[k])min[k]=positions[i];if(positions[i]>max[k])max[k]=positions[i];}
    const grid=new OccupancyGrid(min[0],min[1],min[2],max[0],max[1],max[2],step),count=index?index.length:positions.length/3,p=positions;
    for(let i=0;i<count;i+=3){
      const a=(index?index[i]:i)*3,b=(index?index[i+1]:i+1)*3,c=(index?index[i+2]:i+2)*3;
      grid.addTriangle(p[a],p[a+1],p[a+2],p[b],p[b+1],p[b+2],p[c],p[c+1],p[c+2]);
    }
    return grid;
  }
  /** Restores a grid posted from the build worker (structured clone drops the class). */
  static from(data) { return Object.assign(Object.create(OccupancyGrid.prototype),data); }
  cell(x,y,z) {
    const ix=Math.floor((x-this.minX)/this.step),iy=Math.floor((y-this.minY)/this.step),iz=Math.floor((z-this.minZ)/this.step);
    return ix<0||iy<0||iz<0||ix>=this.nx||iy>=this.ny||iz>=this.nz?-1:(iz*this.ny+iy)*this.nx+ix;
  }
  mark(x,y,z) { const id=this.cell(x,y,z);if(id>=0)this.bits[id>>>5]|=1<<(id&31); }
  occupied(x,y,z) { const id=this.cell(x,y,z);return id>=0&&(this.bits[id>>>5]&(1<<(id&31)))!==0; }
  addTriangle(ax,ay,az,bx,by,bz,cx,cy,cz) {
    // Sample at half a cell so neighbouring samples never skip a cell.
    const edge=Math.max(Math.hypot(bx-ax,by-ay,bz-az),Math.hypot(cx-bx,cy-by,cz-bz),Math.hypot(ax-cx,ay-cy,az-cz));
    const n=Math.max(1,Math.ceil(edge/(this.step/2)));
    for(let i=0;i<=n;i++)for(let j=0;j<=n-i;j++){
      const u=i/n,v=j/n;
      this.mark(ax+(bx-ax)*u+(cx-ax)*v,ay+(by-ay)*u+(cy-ay)*v,az+(bz-az)*u+(cz-az)*v);
    }
  }
  /**
   * Fraction of the way from the player's head (h) to the camera (c) that is
   * free of surfaces. The first `start` metres are ignored so the ground and
   * walls right beside the player do not collapse the camera onto them. If
   * that leaves the camera inside a surface, it moves nearer until it is not.
   */
  clearFraction(hx,hy,hz,cx,cy,cz,{start=1.5,spacing=.2,nearest=.5}={}) {
    const length=Math.hypot(cx-hx,cy-hy,cz-hz);if(length<=start)return 1;
    const free=d=>{const t=d/length;return !this.occupied(hx+(cx-hx)*t,hy+(cy-hy)*t,hz+(cz-hz)*t);};
    let clear=-1;
    for(let d=start;d<length+spacing;d+=spacing){
      if(!free(Math.min(d,length)))break;
      clear=Math.min(d,length)/length;
    }
    if(clear>=0)return clear;
    for(let d=start-spacing;d>nearest;d-=spacing)if(free(d))return d/length;
    return nearest/length;
  }
}
