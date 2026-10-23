const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'..'),bank=require('./ap6_school_bank.cjs');
const legacy=JSON.parse(fs.readFileSync(path.join(root,'assets/village/curriculum.json'))).markahan.venues[0];
const worlds=JSON.parse(fs.readFileSync(path.join(root,'assets/village/quarter_worlds.json')));
const q2PlaceFile=path.join(root,'design_sources/q2_integration/v001/integration.json');
const q4PlaceFile=path.join(root,'design_sources/q4_integration/v001/integration.json');
const q4Place=fs.existsSync(q4PlaceFile)?JSON.parse(fs.readFileSync(q4PlaceFile)):null;
const q3PlaceFile=path.join(root,'design_sources/q3_integration/v001/integration.json');
const q3Place=fs.existsSync(q3PlaceFile)?JSON.parse(fs.readFileSync(q3PlaceFile)):null;
const q2Place=fs.existsSync(q2PlaceFile)?JSON.parse(fs.readFileSync(q2PlaceFile)):null;
// Keep the restored winding-map UI artwork when regenerating gameplay exports.
const restoredMaps=path.join(root,'design_sources/quarter_maps/restored_v2/map-registry.json');
if(fs.existsSync(restoredMaps))for(const map of JSON.parse(fs.readFileSync(restoredMaps))){
 const world=worlds.worlds.find(w=>w.quarter===map.quarter);
 if(world){world.mapImage=map.mapImage;world.mapPoints=map.mapPoints;}
}
const sourceUrl='https://docs.google.com/document/d/1XlWfTO76evq9JXJloxLffb_wMjkFKpqr/edit';
const refs={school:sourceUrl,
 nationalism:'https://ncca.gov.ph/about-ncca-3/subcommissions/subcommission-on-the-arts-sca/literary-arts/philippine-literature-in-spanish/',
 gomburza:'https://philhistoricsites.nhcp.gov.ph/registry_database/gomburza-execution-site/',
 revolution:'https://ncca.gov.ph/about-culture-and-arts/in-focus/andres-bonifacio-and-the-1896-revolution/',
 declaration:'https://msc.edu.ph/centennial/documents.html',
 constitutions:'https://officialgazette.gov.ph/constitutions/',
 constitution:'https://officialgazette.gov.ph/constitutions/1987-constitution/',
 war:'https://history.state.gov/milestones/1899-1913/war',
 education:'https://deped-ne.net.ph/history/',
 occupation:'https://www.archives.gov/research/military/ww2/philippine/series-list.html',
 recovery:'https://depeddipolog.com/wp-content/uploads/2021/06/AP6_Q3_M8.pdf',
 rights:'https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/2/52724',
 martial:'https://pidswebs.pids.gov.ph/CDN/PUBLICATIONS/pidsdps1840.pdf',
 environment:'https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/2/4800'};
const quarterTitles=[
 'Kinalalagyan ng Pilipinas at ang Malayang Kaisipan sa Mundo',
 'Pagpupunyagi sa Panahon ng Kolonyalismong Amerikano at Ikalawang Digmaang Pandaigdig (1899–1945)',
 'Pagtugon sa mga Suliranin, Isyu, at Hamon sa Kasarinlan ng Bansa (1946–1972)',
 'Tungo sa Pagkamit ng Tunay na Demokrasya at Kaunlaran (1972–Kasalukuyan)'];
const rotate=(a,n)=>a.slice(n).concat(a.slice(0,n));
const venues=[];
bank.forEach((chapters,qi)=>chapters.forEach((row,ci)=>{
 const q=qi+1,c=ci+1,id=`pcc6.q${q}.c${c}`;
 const world=q===1?null:worlds.worlds.find(w=>w.quarter===q);
 const environment=q===1?{...legacy.environment,settingNote:'Simbolikong learning hub; hindi eksaktong muling paglikha ng makasaysayang lugar.'}:
  {model:world.model,navigation:world.navigation,mapImage:world.mapImage,mapPoints:world.mapPoints,source:world.blend,
   settingNote:'Simbolikong pook ng pag-aaral; ang ebidensiya sa aralin ang batayan ng paliwanag.',
   background:q===2?'#a9d8dc':q===3?'#c0cad9':'#d6e5c1',fogNear:60,fogFar:125};
 if(row===null){
  const v=structuredClone(legacy);v.id=id;v.code=`Q${q} · C${c}`;v.quarter=q;v.chapter=c;v.quarterTitle=quarterTitles[qi];v.title='Ang Kahalagahan ng Teritoryo ng Pilipinas';v.environment=environment;
  v.lessonSource={url:sourceUrl,section:`Q${q} · paksa ${c}`,topic:v.title};
  for(const [n,d] of v.days.entries()){
   const old=d.id;d.id=`${id}.d${n+1}`;d.gradeLevel=6;d.quarter=q;d.chapter=c;
   for(const i of d.interactions){i.id=i.id.replace(old,d.id);i.lessonSource=v.lessonSource;}
  }
  venues.push(v);return;
 }
 const [short,title,links,sequence,application,referenceIds]=row;
 const sources=[...new Set(referenceIds.concat(q===1?['gomburza','revolution']:[]))].map(r=>({id:r,url:refs[r]}));
 const lessonSource={url:sourceUrl,section:`Q${q} · paksa ${c}`,topic:title};
 const context=`Tala ng aralin: ${links.map(([term,meaning])=>`${term}: ${meaning}.`).join(' ')}\n${sequence[0].match(/^\d{4}/)?'Mga pangyayari':'Mga hakbang sa pagsusuri'}: ${sequence.join(' → ')}.`;
 const choice=(prompt,answers,correct,explanation)=>({type:'choice',prompt,answers,correctIndex:correct,explanation});
 const questions=[];
 let a=rotate(links.map(p=>p[1]),(q+c)%3);
 questions.push(choice(`Sa tala, ano ang ibig sabihin ng “${links[0][0]}”?`,a,a.indexOf(links[0][1]),`${links[0][0]}: ${links[0][1]}.`));
 a=rotate(links.map(p=>p[1]),1);
 questions.push({type:'match',prompt:'Iugnay ang bawat konsepto sa tamang paliwanag.',prompts:links.map(p=>p[0]),answers:a,correctIndex:0,correctOrder:links.map(p=>a.indexOf(p[1])),explanation:links.map(p=>p.join(': ')).join('. ')});
 const supported=`${links[1][0]}: ${links[1][1]}.`;
 a=rotate([supported,`${links[1][0]} at ${links[2][0]} ay laging iisang konsepto.`,`Walang kaugnayan ang “${links[1][0]}” sa paksang ito.`],(q+c+1)%3);
 questions.push(choice('Aling pahayag ang sinusuportahan ng talang binasa?',a,a.indexOf(supported),`Ang pahayag ay tuwirang tumutugma sa paliwanag ng ${links[1][0]}.`));
 a=rotate(sequence,1);
 questions.push({type:'order',prompt:sequence[0].match(/^\d{4}/)||sequence[0].includes('1986')||sequence[0].startsWith('Pamumuno')?'Ayusin ang mga pangyayari mula una hanggang huli.':'Ayusin ang mga hakbang ayon sa talang gabay.',answers:a,correctIndex:0,correctOrder:sequence.map(s=>a.indexOf(s)),explanation:sequence.join(' → ')});
 a=rotate(application.slice(1), (c+q+2)%3);
 questions.push(choice(application[0],a,a.indexOf(application[1]),`${application[1]}. Iugnay ang pasiya sa aralin at sa ebidensiya.`));
 const phases=['Kilalanin','Iugnay','Siyasatin','Ayusin','Friday challenge'];
 const stages=q===1?legacy.days:world.stages;
 const days=questions.map((question,n)=>{
  const stage=stages[n],dayId=`${id}.d${n+1}`;
  const position=q===1?legacy.days[n].interactions[0].position:stage.position;
  return {id:dayId,number:n+1,title:`${phases[n]}: ${short}`,objective:question.prompt,location:short,gradeLevel:6,quarter:q,chapter:c,
   entry:stage.entry,destination:stage.destination,frontierZ:stage.frontierZ,
   interactions:[{id:`${dayId}.inquiry`,kind:n===4?'chest':n===1||n===3?'object':'npc',role:'Guro',label:`${phases[n]} • ${short}`,
    position,radius:2.1,context,question,lessonSource,references:sources,
    grants:{xp:n===4?35:20,coins:n===4?3:1,collectibles:n===4?1:0},
    activityTag:n===4?'friday-application':question.type}]};
 });
 const place=q===2?q2Place:q===3?q3Place:q===4?q4Place:null;
 if(place){
  const layout=place.chapters[c];
  Object.assign(environment,{model:place.model,navigation:place.navigation,mapImage:layout.mapImage,mapPoints:layout.mapPoints,layoutRevision:place.revision,mapScope:'chapter',source:place.sourceGameplay,occluderPattern:'(Tree|Palm|Bahay|Simbahan|Paaralan|School|Kampo|Bantay|Munisipyo|Hall|Warehouse|Pavilion|Tower|Roof|Canopy)'});
  if(q===3||q===4){environment.cameraGroundClearance=2;environment.occluderPattern='(Q[0-9]+_|P_Bamboo|P_Banana|P_Coconut|P_Mango|Tree|Palm|Roof|Canopy)';}
  days.forEach((day,n)=>{
   const stage=layout.stages[n];
   Object.assign(day,{entry:stage.entry,destination:stage.destination,frontierZ:stage.frontierZ});
   day.interactions.forEach(i=>{i.position=stage.position;});
  });
 }
 venues.push({id,code:`Q${q} · C${c}`,quarter:q,chapter:c,quarterTitle:quarterTitles[qi],title,playable:true,environment,lessonSource,days});
}));
const catalog={schemaVersion:4,trackId:'ap6-pcc-2025-v1',gradeLevel:6,schoolYear:'2025-2026',contentStatus:'school-sequence-teacher-review',
 source:{title:'SAS AP6 A.Y. 2025–2026',url:sourceUrl,snapshot:'docs/quarter-worlds/sources/AP6-SAS-2025-2026.txt'},
 coverageNote:'All 24 supplied topic headings are represented. Activities are original guided practice; full school lesson texts and teacher validation are still required.',
 editorialNotes:['The source repeats revolution and Philippine–American War in Q1/Q2.','Q3 heading says 1946–1972 but includes Japanese occupation topics; source order retained.'],
 quarters:quarterTitles.map((title,n)=>({number:n+1,title,world:n===0?legacy.environment.model:worlds.worlds.find(w=>w.quarter===n+1).model})),
 markahan:{id:'pcc6',title:'Araling Panlipunan 6 • A.Y. 2025–2026',topic:'Apat na Markahan',venues}};
assert.equal(venues.length,24);assert.equal(venues.flatMap(v=>v.days).length,120);
for(const v of venues)for(const d of v.days)for(const i of d.interactions){
 assert(i.lessonSource.topic);assert(i.question.answers.length>=2);
 if(i.question.correctOrder)assert.equal(new Set(i.question.correctOrder).size,i.question.answers.length);
}
require('./ap6_distinct_lessons.cjs').distinctLessons(catalog);
const file=path.join(root,'assets/village/grade_quests.json'),data=JSON.parse(fs.readFileSync(file));
data.tracks=data.tracks.filter(t=>t.gradeLevel!==6).concat(catalog);
data.tracks=data.tracks.map(require('../firebase/functions/src/adventure').withAdventures).map(require('../firebase/functions/src/lesson-guides').withLessonGuides);
fs.writeFileSync(file,JSON.stringify(data,null,2)+'\n');
fs.copyFileSync(file,path.join(root,'firebase/functions/content/grade_quests.json'));
fs.writeFileSync(path.join(root,'../../../AP6-school-course-inventory.json'),JSON.stringify({trackId:catalog.trackId,quarters:catalog.quarters,chapters:venues.map(v=>({id:v.id,quarter:v.quarter,title:v.title,days:5,source:v.lessonSource})),days:120,interactions:venues.flatMap(v=>v.days.flatMap(d=>d.interactions)).length},null,2));
console.log('Built school AP6: 4 quarters, 24 chapters, 120 days; original territory encounters, IDs, rewards and geometry retained; 120 distinct lesson records authored.');
