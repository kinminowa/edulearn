const dot=(a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2];

/** Fit actual convex-hull geometry and screen-size chapter pins to every view.
 * Orthographic framing changes with rotation; pan and crop are never required. */
export function fitWholeMap(hull,positions,active,{right,up,width,height,margin=8}) {
  const project=p=>[dot(p,right),dot(p,up)];
  const geometry=hull.map(project), stops=positions.map(project);
  const initial={minX:Math.min(...geometry.map(p=>p[0])),maxX:Math.max(...geometry.map(p=>p[0])),minY:Math.min(...geometry.map(p=>p[1])),maxY:Math.max(...geometry.map(p=>p[1]))};
  const aspect=width/height;
  let span=Math.max(initial.maxY-initial.minY,(initial.maxX-initial.minX)/aspect),bounds;
  for(let i=0;i<10;i++) {
    const unit=span/height;
    bounds={minX:initial.minX-margin*unit,maxX:initial.maxX+margin*unit,minY:initial.minY-margin*unit,maxY:initial.maxY+margin*unit};
    stops.forEach(([x,y])=>{bounds.minX=Math.min(bounds.minX,x-21*unit);bounds.maxX=Math.max(bounds.maxX,x+21*unit);bounds.minY=Math.min(bounds.minY,y-21*unit);bounds.maxY=Math.max(bounds.maxY,y+21*unit);});
    if(active>=0 && stops[active]) {
      const [x,y]=stops[active];bounds.minX=Math.min(bounds.minX,x-33*unit);bounds.maxX=Math.max(bounds.maxX,x+33*unit);bounds.maxY=Math.max(bounds.maxY,y+104*unit);
    }
    span=Math.max(bounds.maxY-bounds.minY,(bounds.maxX-bounds.minX)/aspect);
  }
  const x=(bounds.minX+bounds.maxX)/2,y=(bounds.minY+bounds.maxY)/2;
  return {left:x-span*aspect/2,right:x+span*aspect/2,bottom:y-span/2,top:y+span/2};
}
