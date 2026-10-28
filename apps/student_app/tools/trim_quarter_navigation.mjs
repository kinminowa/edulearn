// Removes walkable cells where the player would stand inside scenery or on
// nothing, using the same surface grid the follow camera builds at runtime.
// Cells near lesson entries, interactions and destinations are always kept,
// and every Grade 4-6 lesson route is re-checked before anything is written.
//
//   node tools/trim_quarter_navigation.mjs          report only
//   node tools/trim_quarter_navigation.mjs --write  rewrite the navigation files
import {readFileSync,writeFileSync} from 'node:fs';
import {createRequire} from 'node:module';
import {OccupancyGrid} from '../assets/village/camera_clearance.mjs';
import {Navigation} from '../assets/village/navigation.mjs';
import {evidencePositions} from '../assets/village/evidence.mjs';

const require=createRequire(import.meta.url);
const {catalogForGrade}=require('../firebase/functions/src/grade-quests.js');
const write=process.argv.includes('--write'),keepRadius=1;
const asset=path=>new URL(`../assets/village/${path}`,import.meta.url);

function worldGrid(quarter) {
  const glb=readFileSync(asset(`quarters/q${quarter}/q${quarter}_gameplay_setting.glb`)),length=glb.readUInt32LE(12);
  const document=JSON.parse(glb.subarray(20,20+length).toString()),binary=glb.subarray(28+length);
  if(document.nodes.length!==1||document.meshes[0].primitives.length!==1)throw Error(`Q${quarter}: expected one merged mesh`);
  const node=document.nodes[0],scale=node.scale??[1,1,1],offset=node.translation??[0,0,0],primitive=document.meshes[0].primitives[0];
  if(node.rotation)throw Error(`Q${quarter}: rotated world node is not supported`);
  const read=(id,Type)=>{const a=document.accessors[id],v=document.bufferViews[a.bufferView],at=binary.byteOffset+(v.byteOffset??0)+(a.byteOffset??0);return new Type(binary.buffer.slice(at,at+a.count*Type.BYTES_PER_ELEMENT*(Type===Float32Array?3:1)));};
  const positions=read(primitive.attributes.POSITION,Float32Array);
  for(let i=0;i<positions.length;i++)positions[i]=positions[i]*scale[i%3]+offset[i%3];
  return OccupancyGrid.fromTriangles(positions,read(primitive.indices,document.accessors[primitive.indices].componentType===5125?Uint32Array:Uint16Array));
}

const venuesFor=quarter=>[4,5,6].flatMap(grade=>catalogForGrade(grade).markahan.venues
  .filter(v=>v.environment.model===`quarters/q${quarter}/q${quarter}_gameplay_setting.glb`).map(venue=>({grade,venue})));

/** Cells on every route a lesson walks today (routes are axis-aligned runs between turns). */
function lessonPathCells(data,venues) {
  const cells=new Set();
  for(const {venue} of venues){
    const nav=new Navigation(data,venue.days.flatMap(d=>d.interactions));
    for(const day of venue.days){
      const next=venue.days[day.number];
      const legs=[...day.interactions.map(i=>[day.entry,i.position]),[day.entry,day.destination],...(next?[[day.destination,next.entry]]:[])];
      for(const [a,b] of legs){
        const path=nav.route(a,b,day.frontierZ);
        for(let i=1;i<path.length;i++){
          const from=path[i-1],to=path[i],steps=Math.ceil(Math.hypot(to.x-from.x,to.z-from.z)/(data.step/2));
          for(let s=0;s<=steps;s++)cells.add(nav.cell(from.x+(to.x-from.x)*s/steps,from.z+(to.z-from.z)*s/steps));
        }
      }
    }
  }
  return cells;
}

/** Connected walkable areas: component id per cell (-1 if not walkable) and their sizes. */
function areas(data,heights) {
  const nav=new Navigation({...data,heights}),seen=new Int32Array(heights.length).fill(-1),sizes=[];
  for(let id=0;id<heights.length;id++){
    if(heights[id]===null||seen[id]>=0)continue;
    const area=sizes.length,stack=[id];let size=0;seen[id]=area;
    while(stack.length){const cell=stack.pop();size++;for(const n of nav.neighbors(cell,-Infinity))if(seen[n]<0){seen[n]=area;stack.push(n);}}
    sizes.push(size);
  }
  return {nav,seen,sizes};
}

/**
 * Trimming must not cut students off from places they can walk today. Any
 * pocket of at least `minimum` cells that lost its link to the lesson area gets
 * back the removed cells on its shortest original path; smaller pockets that
 * only hung off removed cells are dropped.
 */
function reconnect(data,heights,anchors,minimum=20) {
  const original=new Navigation(data);let bridges=0,stranded=0;
  for(;;){
    const {nav,seen,sizes}=areas(data,heights),main=new Set(anchors.map(a=>seen[nav.cell(a.x,a.z)]).filter(a=>a>=0));
    const pocket=sizes.findIndex((size,area)=>!main.has(area)&&size>=minimum);
    if(pocket<0){
      for(let id=0;id<heights.length;id++)if(heights[id]!==null&&!main.has(seen[id])){heights[id]=null;stranded++;}
      return {bridges,stranded};
    }
    // Breadth-first search over the original cells, from the pocket to the main area.
    const parent=new Map(),queue=[];
    for(let id=0;id<heights.length;id++)if(seen[id]===pocket){parent.set(id,-1);queue.push(id);}
    let reached=-1;
    for(let head=0;head<queue.length&&reached<0;head++)for(const n of original.neighbors(queue[head],-Infinity)){
      if(parent.has(n))continue;parent.set(n,queue[head]);
      if(heights[n]!==null&&main.has(seen[n])){reached=n;break;}
      queue.push(n);
    }
    if(reached<0)throw Error('pocket was never connected to the lesson area');
    for(let id=reached;id>=0;id=parent.get(id))if(heights[id]===null){heights[id]=data.heights[id];bridges++;}
  }
}

/** Every way a lesson needs the navigation; returns a list of failures. */
function check(data,venues) {
  const failures=[];
  for(const {grade,venue} of venues){
    const nav=new Navigation(data,venue.days.flatMap(d=>d.interactions)),fail=m=>failures.push(`G${grade} ${venue.id}: ${m}`);
    for(const day of venue.days){
      const route=(a,b,label)=>{try{if(!nav.route(a,b,day.frontierZ).length)fail(label);}catch(e){fail(`${label} (${e.message})`);}};
      if(nav.height(day.entry.x,day.entry.z)===null)fail(`${day.id} entry off terrain`);
      for(const i of day.interactions)route(day.entry,i.position,`${i.id} unreachable`);
      route(day.entry,day.destination,`${day.id} completion unreachable`);
      const next=venue.days[day.number];if(next)route(day.destination,next.entry,`${day.id} next lesson unreachable`);
      try{evidencePositions(nav,day);}catch(e){fail(`${day.id} clues: ${e.message}`);}
    }
  }
  return failures;
}

for(const quarter of [1,2,3,4]){
  const file=asset(`quarters/q${quarter}/q${quarter}_gameplay_setting.navigation.json`);
  const data=JSON.parse(readFileSync(file,'utf8')),venues=venuesFor(quarter);
  const before=check(data,venues);
  if(before.length)throw Error(`Q${quarter} fails before trimming:\n${before.join('\n')}`);
  const grid=worldGrid(quarter),nav=new Navigation(data);
  const keep=venues.flatMap(({venue})=>venue.days.flatMap(d=>[d.entry,d.destination,...d.interactions.map(i=>i.position)]));
  const protectedCells=lessonPathCells(data,venues);
  const heights=[...data.heights];let inside=0,floating=0,kept=0;
  for(let id=0;id<heights.length;id++){
    const y=heights[id];if(y===null)continue;const p=nav.point(id);
    const ground=[.25,0,-.3,-.6,-.9].some(d=>grid.occupied(p.x,y+d,p.z));
    const body=grid.occupied(p.x,y+.8,p.z)&&grid.occupied(p.x,y+1.3,p.z);
    if(ground&&!body)continue;
    // Some lessons only connect through imperfect cells; never cut those paths.
    if(protectedCells.has(id)||keep.some(k=>Math.hypot(k.x-p.x,k.z-p.z)<keepRadius)){kept++;continue;}
    heights[id]=null;if(ground)inside++;else floating++;
  }
  const restored=reconnect(data,heights,keep);
  const trimmed={...data,heights},after=check(trimmed,venues);
  const walkable=data.heights.filter(h=>h!==null).length;
  const left=trimmed.heights.filter(h=>h!==null).length;
  console.log(`Q${quarter}: ${walkable} -> ${left} walkable cells (-${(100*(walkable-left)/walkable).toFixed(1)}%): flagged ${inside} inside scenery and ${floating} without ground, kept ${kept} on lesson paths, restored ${restored.bridges} to keep areas connected, dropped ${restored.stranded} stranded; ${venues.length} lessons ${after.length?'FAIL':'ok'}`);
  if(after.length){console.log(after.slice(0,10).join('\n'));process.exitCode=1;continue;}
  if(write)writeFileSync(file,JSON.stringify(trimmed));
}
