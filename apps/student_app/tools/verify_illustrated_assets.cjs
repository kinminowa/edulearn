const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'..'),records=[];
for(const hero of ['rizal','gabriela','andres','melchora']){
 const file=path.join(root,`assets/models/${hero}_illustrated_v1.glb`),b=fs.readFileSync(file);
 assert.equal(b.readUInt32LE(0),0x46546c67);assert.equal(b.length,b.readUInt32LE(8));
 const d=JSON.parse(b.subarray(20,20+b.readUInt32LE(12)));
 assert(d.materials.every(m=>m.extensions?.KHR_materials_unlit));
 assert(d.animations.some(a=>a.name==='Greeting'));assert(d.skins.length>0);
 const outline=d.materials.findIndex(m=>m.name==='Illustrated_Ink');assert(outline>=0);
 assert.notEqual(d.materials[outline].doubleSided,true);
 for(const n of d.nodes.filter(n=>n.name?.endsWith('_InkHull'))){assert(n.skin!==undefined);}
 for(const a of d.animations){
  const targets=new Set();for(const c of a.channels){const k=c.target.node+':'+c.target.path;assert(!targets.has(k));targets.add(k);}
 }
 records.push({hero,bytes:b.length,triangles:d.meshes.reduce((sum,m)=>sum+m.primitives.reduce((n,p)=>n+d.accessors[p.indices].count/3,0),0),skins:d.skins.length,animation:d.animations.map(a=>a.name),unlit:true});
 assert(fs.existsSync(path.join(root,`assets/images/${hero}_illustrated_marker.png`)));
}
const tracks=JSON.parse(fs.readFileSync(path.join(root,'assets/village/grade_quests.json'))).tracks;
const result={date:'2026-10-22',characters:records,grades:tracks.map(c=>({grade:c.gradeLevel,quarters:c.markahan.venues.length,missions:c.markahan.venues.reduce((n,v)=>n+v.days.length,0)})),contentStatus:'Starter practice bank requiring teacher review',devicePerformance:'Not measured on physical Android'};
fs.writeFileSync(path.resolve(root,'../../../EduLearn-grade-character-verification.json'),JSON.stringify(result,null,2)+'\n');
console.log(JSON.stringify(result,null,2));
