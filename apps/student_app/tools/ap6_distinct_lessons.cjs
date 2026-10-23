const source=require('./ap6_school_bank.cjs');
const definitions=[
 ['bahagi ng lupa na napaliligiran ng tubig','malawak na katubigang maalat','lugar ng pagdaong ng sasakyang pandagat'],
 ['pamayanang pinag-uugnay ng pagkakakilanlan at pananagutan','pagbabago sa umiiral na patakaran','makatarungang pagtrato nang walang di-makatuwirang pagtatangi'],
 ['pahayagang nagsimulang lumabas noong 1889','pagbabagong hinihiling sa umiiral na kaayusan','taong nagpapahayag ng kahilingang pagbabago sa mga sulatin'],
 ['nagdadala ng mensahe','nangangalaga sa nasugatan','naglalaan ng pagkain at kagamitan'],
 ['tala tungkol sa kilos at kalagayan ng puwersang militar','salaysay sa ugnayan at pangangailangan ng pamilya','babasahing may balita at pananaw para sa mambabasa'],
 ['dokumentong nagtatakda ng kaayusan ng pamahalaan','institusyong lumilikha ng batas','batayan ng lehitimong kapangyarihan sa demokratikong pananaw'],
 ['sinasabing ideya na kailangang suriin','impormasyong ginagamit na batayan','paghahambing upang subukin ang pahayag'],
 ['paraan ng pagpapahayag at pakikipag-unawaan','nilalamang itinatalaga sa pag-aaral','aktuwal na pagdanas ng batang nag-aaral'],
 ['gumagawa ng batas','nagpapatupad ng batas','nagpapasya sa mga kasong inihaharap'],
 ['karapatang bumoto','tuwirang pagboto sa isang usapin','mamamayang kalahok sa pagboto'],
 ['tangway na mahalagang pook ng labanan noong 1942','pulong tanggulan sa bukana ng Look ng Maynila','taong hindi kabilang sa puwersang nakikipaglaban'],
 ['pamahalaang itinatag noong 1943 sa konteksto ng okupasyon','saligang batas na ginamit sa kaayusang 1943','pangulo ng Ikalawang Republika'],
 ['lugar na matutuluyan ng pamilya','paraan ng pagtustos sa pangangailangan','paglilingkod para sa pangangailangan ng mamamayan'],
 ['kapangyarihan sa loob ng estado','pagsasarili sa ugnayan sa ibang estado','napagkasunduang tuntunin sa pagitan ng mga estado'],
 ['pangulo noong 1946–1948','pangulo noong 1948–1953','pangulo noong 1953–1957'],
 ['pangulo noong 1957–1961','pangulo noong 1961–1965','nagsimulang manungkulan bilang pangulo noong 1965'],
 ['lumilikha ng produkto o serbisyo sa pamamagitan ng paggawa','sama-samang organisasyong pangkabuhayan','pook at institusyon ng pagkatuto'],
 ['mga proteksiyong dapat igalang para sa dignidad ng tao','kakayahang magpasya at magpatupad','obligasyong magpaliwanag at managot sa kilos'],
 ['nakasulat na kahilingang inihaharap sa may tungkulin','malikhaing pagpapahayag tungkol sa lipunan','sama-samang pagpapahayag na walang karahasan'],
 ['mga tuntuning nakasulat sa dokumento','aktuwal na pagsasagawa ng nakasaad','epekto ng kaayusan sa tunay na buhay ng tao'],
 ['paraan ng pagpili ng pinuno sa pamamagitan ng boto','malayang pagkuha at paglalathala ng impormasyon','pagpapaliwanag at pag-ako sa kinalabasan ng gawain'],
 ['pangangailangang dapat maihatid sa mamamayan','pondong inilaan sa gawain','dokumentong nagpapakita ng kinalabasan'],
 ['pahayag na masusubok sa ebidensiya','pananaw o pagtataya ng isang tao','impormasyong sumusuporta o sumasalungat sa pahayag'],
 ['pagbibigay-pansin sa ulat at tinig ng iba','paglalahad ng angkop na ideya o tugon','pagtatanong tungkol sa batayan at resulta ng pasiya']
];
const refs={
 constitution:'https://officialgazette.gov.ph/constitutions/1987-constitution/',
 charters:'https://officialgazette.gov.ph/constitutions/',
 gomburza:'https://philhistoricsites.nhcp.gov.ph/registry_database/gomburza-execution-site/',
 war:'https://ncca.gov.ph/about-ncca-3/subcommissions/subcommission-on-cultural-heritagesch/historical-research/the-philippine-american-war-1899-1902/',
 republic:'https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/7/51789',
 sourcebook:'https://ncca.gov.ph/wp-content/uploads/2021/09/PHILIPPINE-HISTORY-SOURCE-BOOK-FINAL-SEP022021.pdf',
 language:'https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/5/77655',
 suffrage:'https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/29/23944',
 occupation:'https://www.history.navy.mil/browse-by-topic/wars-conflicts-and-operations/world-war-ii/1942/bataan-corregidor.html',
 corregidor:'https://philhistoricsites.nhcp.gov.ph/registry_database/corregidor/',
 macapagal:'https://philhistoricsites.nhcp.gov.ph/registry_database/diosdado-p-macapagal/',
 magsaysay:'https://philhistoricsites.nhcp.gov.ph/registry_database/ramon-magsaysay-1907-1957-2/',
 rights:'https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/2/52724',
 martialDates:'https://history.state.gov/historicaldocuments/frus1969-76v20/d260',
 lifting:'https://lawphil.net/executive/proc/proc1981/proc_2045_1981.html',
 edsa:'https://philhistoricsites.nhcp.gov.ph/registry_database/edsa-people-power/',
 local:'https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/2/53542',
 disaster:'https://elibrary.judiciary.gov.ph/thebookshelf/showdocs/2/21121',
 waste:'https://issuances-library.senate.gov.ph/legislative%2Bissuances/Republic%20Act%20No.%209003',
 statistics:'https://psa.gov.ph/statistics/poverty-sae/glossary-of-terms'
};
const chapterRefs=[['constitution'],['sourcebook'],['gomburza','sourcebook'],['republic','war'],['war'],['republic','war'],['war'],['sourcebook'],['charters','sourcebook'],['charters','language','suffrage'],['occupation','corregidor'],['occupation','charters'],['sourcebook'],['constitution','charters'],['magsaysay','sourcebook'],['macapagal','sourcebook'],['sourcebook'],['rights','martialDates'],['rights','sourcebook'],['lifting','sourcebook'],['edsa','constitution'],['local','statistics'],['disaster','waste','statistics'],['constitution','local']];
const rotate=(a,n)=>a.slice(n).concat(a.slice(0,n));
function distinctLessons(catalog){
 let chapterIndex=0;
 for(const [qi,topics] of source.entries()){
  const rows=require(`./ap6_lessons_q${qi+1}.cjs`).split('\n').map((line,n)=>{const p=line.split('|');if(p.length!==8)throw Error(`Q${qi+1} line ${n+1}: ${p.length} fields`);return p;});
  if(rows.length!==topics.length*5)throw Error('Missing daily lessons');
  for(let ci=0;ci<topics.length;ci++,chapterIndex++){
   const venue=catalog.markahan.venues.find(v=>v.quarter===qi+1&&v.chapter===ci+1);
   const defs=definitions[chapterIndex];
   for(const [n,day] of venue.days.entries()){
    const [title,reading,prompt,correct,wrong1,wrong2,hint,english]=rows[ci*5+n];
    const terms=rows[ci*5+1].slice(3,6);
    const matching=terms.map((term,k)=>({term,meaning:defs[k]}));
    const sequence=rows[ci*5+3].slice(3,6);
    const evidence=reading+(n===1?'\n\nTalasalitaan: '+matching.map(x=>`${x.term}: ${x.meaning}.`).join(' '):n===3?'\n\nBatayang pagkakasunod: '+sequence.join(' → ')+'.':'');
    let question;
    if(n===1){const answers=rotate(defs,1);question={type:'match',prompt,prompts:terms,answers,correctIndex:0,correctOrder:defs.map(a=>answers.indexOf(a)),explanation:matching.map(x=>`${x.term}: ${x.meaning}`).join('. ')};}
    else if(n===3){const answers=rotate(sequence,1);question={type:'order',prompt,answers,correctIndex:0,correctOrder:sequence.map(a=>answers.indexOf(a)),explanation:sequence.join(' → ')};}
    else{const answers=rotate([correct,wrong1,wrong2],(qi+ci+n)%3);question={type:'choice',prompt,answers,correctIndex:answers.indexOf(correct),explanation:`${correct}. ${hint}`};}
    // Keep the original territory encounter types so existing teacher choice edits remain valid.
    if(qi===0&&ci===0&&(n===1||n===3)){
      const options=n===1?['Ruta ng paglalakbay at kalakalan ang katubigan','Walang ugnayan ang mga pulo','Daungan ang pangalan ng lahat ng bundok']:['Suriin ang lugar at pangangailangan','Magmungkahi nang walang datos','Kalimutan ang hanapbuhay'];
      const answers=rotate(options,1);
      question={type:'choice',prompt:n===1?'Aling paliwanag ang nagpapakita ng ugnayan ng mga pamayanan sa dagat?':'Anong hakbang ang dapat mauna sa mungkahing pangangalaga sa baybayin?',answers,correctIndex:answers.indexOf(options[0]),explanation:options[0]+'. '+hint};
    }
    const sources=chapterRefs[chapterIndex].map(id=>({id,url:refs[id]}));
    day.title=title;day.objective=question.prompt;day.location=title;
    day.lesson={version:'ap6-distinct-v001',title,reading:evidence,objective:question.prompt,english,hint,
      activity:`Basahin ang tala tungkol sa “${title}”. Tipunin ang ebidensiya sa pook at sagutin ang gawain gamit ang patunay.`,
      reflection:`Sa “${title}”, aling detalye sa binasa ang batayan ng iyong paliwanag?`,
      vocabulary:matching, sources,reviewStatus:'teacher-review-pending',
      period:qi===2&&ci<2?'1941–1945; sinunod ang pagkakalagay sa ibinigay na outline':null};
    for(const [k,i] of day.interactions.entries()){
     // Retain the seven additional territory encounters, their IDs and rewards.
     const old=i.context;i.context=evidence+(k>0?'\n\nKaragdagang tala sa pook: '+old:'');
     if(k===0)i.question=question;
     i.label=`${title}${k>0?' · dagdag na pagtuklas':''}`;i.references=sources;i.activityTag=i.question.type||'choice';
    }
   }
  }
 }
 catalog.contentRevision='ap6-distinct-v001';
 catalog.contentStatus='120-distinct-authored-lessons-awaiting-teacher-review';
 catalog.coverageNote='120 distinct daily readings, objectives and assessments in the exact supplied 24-topic sequence. Source-linked authored learning material; human teacher review is pending.';
 return catalog;
}
module.exports={distinctLessons,refs};
