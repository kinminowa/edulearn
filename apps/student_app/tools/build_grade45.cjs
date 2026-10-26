// Original source-linked practice; school/teacher approval is not implied.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'..');
const sourceDir=path.join(__dirname,'grade45');
const file=path.join(root,'assets/village/grade_quests.json');
const data=JSON.parse(fs.readFileSync(file));
const starters=require('../firebase/functions/content/grade_quests_starters.json').tracks;
const {withAdventures}=require('../firebase/functions/src/adventure');
const {withLessonGuides}=require('../firebase/functions/src/lesson-guides');
const ap6=data.tracks.find(t=>t.gradeLevel===6);
const urls={
 curriculum:'https://www.deped.gov.ph/wp-content/uploads/1-FINAL-MATATAG-Araling-Panlipunan-CG-2023-Grades-4-10.pdf',
 constitution:'https://officialgazette.gov.ph/constitutions/1987-constitution/',
 climate:'https://www.pagasa.dost.gov.ph/information/climate-philippines',
 baybayin:'https://www.nationalmuseum.gov.ph/exhibitions/anthropology/baybayin/',
 boats:'https://www.nationalmuseum.gov.ph/our-museums/regional-area-and-site-museums/butuan/',
 fossils:'https://www.nationalmuseum.gov.ph/our-collections/archaeology/fossils/',
 tabon:'https://weblinks.nationalmuseum.gov.ph/wp-content/uploads/2023/07/03110829/Briefer-on-Tabon-Cave.pdf',
 sourcebook:'https://ncca.gov.ph/wp-content/uploads/2021/09/PHILIPPINE-HISTORY-SOURCE-BOOK-FINAL-SEP022021.pdf',
 gomburza:'https://philhistoricsites.nhcp.gov.ph/registry_database/gomburza-execution-site/',
 solidaridad:'https://memory.nhcp.gov.ph/contributed-collections/?posts_per_page=10&ptermid=642',
 suez:'https://www.suezcanal.gov.eg/English/Pages/default.aspx',
};
const traditional=require('./grade45/traditional.json');
const translationsFile=path.join(root,'assets/village/gabay_translations.json');
const translations=JSON.parse(fs.readFileSync(translationsFile));
const revision='grade45-120-v1';
for(const grade of [4,5]){
 const original=starters.find(t=>t.gradeLevel===grade),track=structuredClone(original),venues=[];
 track.contentRevision=revision;track.contentStatus='120-authored-practice-days-teacher-review-pending';
 track.source={title:'DepEd MATATAG Araling Panlipunan, August 2023',url:urls.curriculum,pages:grade===4?'16–20':'22–30',accessed:'2026-10-26'};
 track.coverageNote='120 original daily practice lessons organized around the official grade-specific themes. The 25/25/35/35 day allocation is an EduLearn design choice, not a DepEd-mandated timetable. Not a school-approved module or a claim of exhaustive competency coverage; teacher review is pending.';
 track.courseExpansion={revision,previousDayIds:original.markahan.venues.flatMap(v=>v.days.map(d=>d.id))};
 for(let q=1;q<=4;q++){
  const first=structuredClone(original.markahan.venues.find(v=>v.quarter===q));
  first.chapter=1;first.quarterTitle=first.title;first.code=`Q${q} · C1`;
  first.days.forEach(d=>{
   d.chapter=1;
   const i=d.interactions[0],refs=[{id:'curriculum',url:urls.curriculum,section:`Grade ${grade}, Q${q}`}];
   i.references=refs;
   d.lesson={version:revision,title:d.title,reading:i.context,objective:d.objective,
    english:`Study the evidence for this Grade ${grade} lesson and explain how it supports your answer.`,
    hint:'Balikan ang tala. Hanapin ang detalyeng tumutugon sa tanong bago pumili.',
    activity:'Basahin ang ebidensiya, tuklasin ang pook at ipaliwanag ang iyong sagot.',reflection:'Anong detalye sa tala ang batayan ng sagot mo?',
    sources:refs,vocabulary:[],reviewStatus:'teacher-review-pending'};
  });
  venues.push(first);
  const lines=fs.readFileSync(path.join(sourceDir,`g${grade}-q${q}.txt`),'utf8').trim().split(/\r?\n/);
  let chapter=1,venue,rows=0;
  for(const line of lines){
   if(line.startsWith('#')){
    const [title,keys]=line.slice(1).trim().split('|');chapter++;
    const template=ap6.markahan.venues.find(v=>v.quarter===q&&v.chapter===chapter);
    assert(template,`Missing shared world layout Q${q} C${chapter}`);
    const refs=keys.split(',').map(id=>{assert(urls[id],id);return {id,url:urls[id],section:`Grade ${grade}, Q${q}`};});
    venue={id:`g${grade}.q${q}.c${chapter}`,code:`Q${q} · C${chapter}`,quarter:q,chapter,title,quarterTitle:first.title,
     playable:true,environment:structuredClone(template.environment),lessonSource:track.source,references:refs,days:[]};
    venues.push(venue);continue;
   }
   const parts=line.split('|');assert.equal(parts.length,8,`Malformed ${grade}/${q}: ${parts[0]}`);
   const [title,reading,prompt,correct,wrong1,wrong2,english,zh]=parts;
   assert(reading.length>100&&prompt.length>10&&english.length>20&&zh.length>10,title);
   assert.equal(new Set([correct,wrong1,wrong2]).size,3,title);
   const n=venue.days.length;assert(n<5,'More than five lessons in chapter');
   const template=ap6.markahan.venues.find(v=>v.quarter===q&&v.chapter===chapter).days[n];
   const id=`${venue.id}.d${n+1}`,interaction=structuredClone(template.interactions[0]);
   const options=[correct,wrong1,wrong2],offset=(grade+q+chapter+n)%3,answers=options.slice(offset).concat(options.slice(0,offset));
   Object.assign(interaction,{id:id+'.mission',kind:'npc',role:'Guro',label:title,context:reading,
    question:{type:'choice',prompt,answers,correctIndex:answers.indexOf(correct),explanation:`${correct}. ${reading}`},
    grants:{xp:20,coins:1,collectibles:n===4?1:0},references:venue.references,activityTag:'choice'});
   const hint='Ihambing ang bawat pagpipilian sa binasang tala. Piliin ang may sapat na batayan.',reflection=`Sa “${title}”, anong detalye ang sumusuporta sa paliwanag mo?`;
   const day={id,number:n+1,title,objective:prompt,location:title,entry:structuredClone(template.entry),destination:structuredClone(template.destination),
    frontierZ:template.frontierZ,gradeLevel:grade,quarter:q,chapter,interactions:[interaction],
    lesson:{version:revision,title,reading,objective:prompt,english,hint,activity:`Basahin ang “${title}”, tipunin ang tala at sagutin gamit ang ebidensiya.`,
     reflection,vocabulary:[],sources:venue.references,reviewStatus:'teacher-review-pending'}};
   venue.days.push(day);rows++;
   assert(traditional[zh],'Missing reviewed script conversion for '+id);
   translations.lessons[id]={sourceReading:reading,reviewStatus:'teacher-review-pending',
    'zh-Hans':{title,explanation:zh,hint:'对照本课资料，比较选项并说明依据。',reflection:'哪项资料支持你的解释？'},
    'zh-Hant':{title,explanation:traditional[zh],hint:'對照本課資料，比較選項並說明依據。',reflection:'哪項資料支持你的解釋？'}};
  }
  assert.equal(rows,q<=2?20:30,`Grade ${grade} Q${q}`);
  assert(venues.filter(v=>v.quarter===q).every(v=>v.days.length===5));
 }
 track.markahan.venues=venues;
 assert.equal(venues.flatMap(v=>v.days).length,120);
 const enriched=withLessonGuides(withAdventures(track));
 data.tracks=data.tracks.map(t=>t.gradeLevel===grade?enriched:t);
}
for(const dest of ['assets/village/grade_quests.json','firebase/functions/content/grade_quests.json'])fs.writeFileSync(path.join(root,dest),JSON.stringify(data,null,2)+'\n');
fs.writeFileSync(translationsFile,JSON.stringify(translations,null,2)+'\n');
console.log('Built 120 Grade 4 + 120 Grade 5 days; Grade 6 unchanged. Existing IDs, keys and earned reward values retained.');
