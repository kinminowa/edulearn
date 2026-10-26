/* Original practice missions mapped to broad MATATAG quarter themes.
 * These are a starter bank, not complete coverage or DepEd-approved assessments.
 * Each row: title, evidence/context, question, correct answer, two distractors.
 */
const fs=require('node:fs'),path=require('node:path');
const root=path.resolve(__dirname,'..');
const base=JSON.parse(fs.readFileSync(path.join(root,'assets/village/curriculum.json'))).markahan.venues[0];
const source='https://eduksama.com/wp-content/uploads/2024/10/FINAL-MATATAG-Araling-Panlipunan-CG-2023-Grades-4-10.pdf';
const bank={
4:[
 ['Heograpiya ng Pilipinas',[
  ['Bantay-baybay','Ang pamayanan ay nasa pagitan ng lupa at dagat. Maraming bangka at lambat sa pampang.','Aling kabuhayan ang angkop sa lugar?','Pangingisda','Pagmimina sa bundok','Pagtatanim ng gulay sa disyerto'],
  ['Mambabasa ng mapa','Sa legend ng ating halimbawang mapa, ang asul ay tubig at ang berde ay lupa.','Ano ang ipinakikita ng asul na bahagi?','Katubigan','Bundok','Kalsada'],
  ['Mga pulong magkakaugnay','Ang Pilipinas ay binubuo ng maraming pulo. Dinaraanan ng mga bangka ang katubigan upang maghatid ng produkto.','Ano ang tawag sa pangkat ng mga pulo?','Kapuluan','Kontinente','Tangway'],
  ['Direksiyon ng paglalakbay','Nasa hilaga ng paaralan ang palengke sa ating halimbawang mapa.','Saan tutungo mula sa paaralan upang makarating sa palengke?','Hilaga','Timog','Kanluran'],
  ['Plano para sa pamayanan','May mga bahay sa mababang baybayin. Nagbabala ang barangay na maaaring tumaas ang tubig dahil sa bagyo.','Aling plano ang mas ligtas?','Sundin ang abiso at pumunta sa itinalagang ligtas na lugar','Manatili sa dalampasigan upang manood','Itago ang babala sa mga kapitbahay']
 ]],
 ['Pambansang ekonomiya',[
  ['Yamang tubig','Nanggagaling sa dagat ang isdang ibinebenta sa palengke. Kailangang mapangalagaan ang tirahan ng isda.','Alin ang likas na yamang kaugnay nito?','Yamang tubig','Yamang mineral','Yamang lupa lamang'],
  ['Mula bukid sa hapag','Nagtanim ang magsasaka ng palay, giniling ito at naging bigas na iniluto sa tahanan.','Aling sektor ang direktang nagtanim ng palay?','Agrikultura','Transportasyon','Komunikasyon'],
  ['Ugnayan ng hanapbuhay','Inihatid ng drayber ang ani ng magsasaka sa pamilihan.','Ano ang ambag ng transportasyon sa ekonomiya?','Naiuugnay nito ang produkto at mamimili','Pinatitigil nito ang lahat ng bentahan','Pinapalitan nito ang lahat ng magsasaka'],
  ['Pangangalaga sa yaman','Iminumungkahi ng samahan na iwasan ang mapanirang pangingisda.','Bakit mahalaga ito?','Napapanatili ang yamang-dagat para sa susunod na salinlahi','Nauubos agad ang lahat ng isda','Hindi na kailangan ang malinis na tubig'],
  ['Matalinong proyekto','May pondong pambili ng kagamitan para sa kabuhayan. Kailangan ding iwasan ang polusyon sa ilog.','Aling proyekto ang makatutulong sa pangmatagalang pag-unlad?','Kabuhayang may wastong pamamahala ng basura','Pagtatapon ng dumi sa ilog para makatipid','Pagputol ng lahat ng bakawan']
 ]],
 ['Pambansang pamahalaan',[
  ['Serbisyo sa mamamayan','May pampublikong paaralan at health center sa pamayanan.','Ano ang layunin ng mga serbisyong ito?','Tugunan ang pangangailangan ng mamamayan','Paglingkuran lamang ang mayayaman','Ipagbawal ang pag-aaral'],
  ['Tatlong sangay','May magkakaibang tungkulin ang lehislatura, ehekutibo at hudikatura.','Aling sangay ang pangunahing gumagawa ng batas?','Lehislatura','Hudikatura','Ehekutibo'],
  ['Paggamit ng pondo','Ang buwis ay nakatutulong sa pagpopondo ng mga pampublikong serbisyo.','Alin ang halimbawa ng serbisyong pampubliko?','Pag-aayos ng pampublikong kalsada','Pagbili ng personal na laruan ng opisyal','Pagpili ng paboritong kulay'],
  ['Pakikinig sa pamayanan','May pagpupulong tungkol sa sirang tulay. Inaanyayahan ang mamamayan na magbigay ng maayos na mungkahi.','Paano makikilahok nang responsable?','Iulat ang problema at magmungkahi nang may paggalang','Manira ng gamit sa pulong','Pigilan ang lahat na magsalita'],
  ['Pananagutan','May nakalaang pondong panglinis ng ilog. Humihingi ang mamamayan ng malinaw na ulat ng paggasta.','Anong pagpapahalaga ang ipinakikita?','Pananagutan at pagiging bukas sa mamamayan','Paglilihim sa lahat ng paggasta','Pagbibigay ng pondo sa kaibigan lamang']
 ]],
 ['Pagkakakilanlan at pagkamamamayan',[
  ['Mga sagisag','Ang watawat ay isa sa mga pambansang sagisag ng Pilipinas.','Paano ito pahahalagahan?','Igalang ito at alamin ang kahulugan nito','Gamitin ito bilang basahan','Sirain ito para sa laro'],
  ['Karapatan ng bata','Lahat ng bata ay dapat magkaroon ng pagkakataong matuto sa ligtas na kapaligiran.','Aling karapatan ang tinutukoy?','Karapatan sa edukasyon','Karapatang manakit','Karapatang kumuha ng gamit ng iba'],
  ['Tungkulin sa kapuwa','May bagong kaklaseng nagsasalita ng ibang wika sa bahay.','Ano ang magalang na pakikitungo?','Isama siya at igalang ang kaniyang wika','Pagtawanan ang kaniyang pananalita','Ipagbawal siyang makipaglaro'],
  ['Pagkakaisa sa pagkakaiba','Iba-iba ang pagkain, wika at kaugalian ng mga rehiyon sa bansa.','Ano ang mabuting pananaw sa pagkakaibang ito?','Bahagi ito ng mayamang kulturang Pilipino','May iisang kulturang dapat sundin ng lahat','Walang halaga ang ibang rehiyon'],
  ['Munting mamamayan','Naglulunsad ang klase ng kampanya upang pangalagaan ang pampublikong parke.','Aling gawain ang nagpapakita ng responsableng pagkamamamayan?','Makilahok at hikayatin ang wastong pagtatapon ng basura','Sirain ang mga halaman','Iwan ang paglilinis sa iba palagi']
 ]]
],
5:[
 ['Pinagmulan at mga sinaunang bayan',[
  ['Siyasatin ang bakas','May natagpuang lumang palayok at kasangkapan sa isang pook. Itinatala ng arkeologo ang lugar at lalim na pinagmulan.','Bakit mahalaga ang maayos na pagtatala?','Nakatutulong ito sa pag-unawa sa gamit at panahon ng ebidensiya','Ginagawa nitong tiyak ang lahat ng hula','Pinapalitan nito ang pagsusuri sa bagay'],
  ['Salaysay at ebidensiya','May alamat tungkol sa pinagmulan ng pulo at may pag-aaral tungkol sa paggalaw ng lupa.','Paano wastong pag-aaralan ang dalawang paliwanag?','Kilalanin ang uri at ebidensiya ng bawat paliwanag','Ituring na siyentipikong pagsukat ang lahat ng alamat','Huwag suriin ang anumang sanggunian'],
  ['Pamayanang baybayin','Ang isang sinaunang pamayanan ay malapit sa dagat at may mga bangkang pangkalakalan.','Anong ugnayan ang maaaring siyasatin?','Heograpiya at kabuhayan ng pamayanan','Kulay ng bangka at dami ng bituin lamang','Pangalan ng kasalukuyang mall'],
  ['Pamumuno noon','Sa maraming sinaunang barangay, ang datu ay may tungkuling mamuno sa pamayanan.','Ano ang dapat tandaan sa paghahambing sa kasalukuyan?','Suriin ang magkaibang panahon at tungkulin','Ipagpalagay na magkapareho ang lahat ng batas noon at ngayon','Gamitin lamang ang kasalukuyang larawan'],
  ['Kababaihan sa kasaysayan','Inilalarawan ng mga sanggunian ang kababaihang namumuno sa ritwal, nakikipagkalakalan at may iba pang tungkulin.','Anong kongklusyon ang makatuwiran?','Mahalagang pag-aralan ang iba-ibang ambag ng kababaihan','Walang gampanin ang kababaihan noon','Iisa ang tungkulin ng lahat ng babae sa bawat pamayanan']
 ]],
 ['Sinaunang kalinangang bayan',[
  ['Pamana ng pagsulat','Makikita sa ilang makasaysayang tala ang paggamit ng baybayin.','Ano ang ipinahihiwatig nito?','May mga sinaunang pamayanang may sistema ng pagsulat','Walang anumang komunikasyon noon','Lahat ng mamamayan ay gumamit ng iisang paraan sa lahat ng panahon'],
  ['Paglalayag at palitan','May mga kagamitang mula sa ibang lugar na natagpuan sa pook pangkalakalan.','Ano ang maaaring ipahiwatig, matapos suriin ang pinagmulan?','May ugnayan at palitan ng produkto sa ibang pamayanan','Walang naglalakbay noon','Lahat ng bagay ay gawa sa iisang bahay'],
  ['Paggalang sa paniniwala','Iba-iba ang paniniwala at ritwal ng mga sinaunang pamayanan.','Paano ito pag-aaralan?','Unawain ang konteksto at igalang ang pagkakaiba','Tawaging walang halaga ang lahat ng paniniwala','Ipagpalagay na iisa ang lahat ng pamayanan'],
  ['Kalinangang buhay','May pamayanang nagpapatuloy sa paghahabi at itinuturo ito sa kabataan.','Ano ang ipinakikita ng gawaing ito?','Pagpapatuloy at pagpapasa ng kaalamang pangkultura','Pagkawala ng lahat ng kultura','Pagbabawal sa bagong henerasyon na matuto'],
  ['Palitan ng kultura','Sa pakikipagkalakalan, naipapasa rin ang ideya at mga kasanayan.','Aling pahayag ang mas maingat?','Maaaring magbago ang kultura sa pakikipag-ugnayan','Hindi kailanman nagbabago ang kultura','Laging nawawala agad ang sariling kultura']
 ]],
 ['Pagtugon sa kolonyalismong Espanyol',[
  ['Pagbabago ng pamayanan','Sa ilang lugar, pinagsama ang mga pamayanan sa ilalim ng patakarang reduccion.','Anong pagbabago ang dapat siyasatin?','Paninirahan at pamamahala sa mga pamayanan','Pag-iral ng internet noon','Pagdami ng eroplano noon'],
  ['Buhay sa ilalim ng patakaran','May tala tungkol sa sapilitang paggawa sa panahon ng kolonyalismong Espanyol.','Ano ang mahalagang tanong sa pagsusuri?','Paano naapektuhan ang kabuhayan at pamilya ng mga tao?','Anong tatak ng telepono ang gamit nila?','Paano sila bumoto online?'],
  ['Mga tinig ng pagtutol','May mga pamayanang tumutol sa pang-aabuso sa buwis at paggawa.','Ano ang ipinakikita ng mga pagtutol?','May pagkilos laban sa mga suliraning nararanasan','Lahat ay laging sumang-ayon sa lahat ng patakaran','Walang epekto ang mga patakaran sa tao'],
  ['Iba-ibang karanasan','Magkaiba ang karanasan ng mga pamayanan sa Luzon, Visayas at Mindanao sa pananakop.','Aling pag-aaral ang mas makatarungan?','Paghambingin ang maraming sanggunian at lokal na karanasan','Ipagpalagay na iisa ang nangyari sa lahat ng lugar','Balewalain ang mga lokal na salaysay'],
  ['Sanhi at bunga','Ipinakikita ng isang tala na ang mabigat na singil ay nagbawas sa kita ng pamilya at nagdulot ng pagtutol.','Alin ang sanhi sa salaysay?','Mabigat na singil','Pagbabawas ng kita bilang bunga','Pagtutol bilang bunga']
 ]],
 ['Pag-usbong ng nasyonalismo',[
  ['Pagbubukas ng isipan','Lumawak ang kalakalan at paglalakbay noong ika-19 na siglo. Naipapasa ang mga bagong ideya.','Paano ito maaaring maiugnay sa nasyonalismo?','Nakatulong ang palitan ng ideya sa kamalayang pambansa','Pinatunayan nitong walang kaugnayan ang daigdig sa Pilipinas','Pinatigil nito ang lahat ng talakayan'],
  ['Mga sulatin at reporma','Gumamit ng pahayagan at sanaysay ang mga propagandista upang ilahad ang mga suliranin at mungkahing reporma.','Anong pamamaraan ang kanilang ginamit?','Mapanuring pagsulat at pagpapahayag','Pagbabawal sa pagbasa','Paglikha ng makabagong telebisyon noon'],
  ['Pagbasa kay Rizal','Inilantad ng mga nobela ni Jose Rizal ang mga suliranin at pang-aabuso sa lipunan.','Bakit mahalagang basahin ang mga ito sa konteksto ng panahon?','Upang maunawaan ang mga puna at kaisipang panlipunan','Upang ituring na dokumentaryong tala ang bawat tagpo','Upang hindi na gumamit ng iba pang sanggunian'],
  ['Pag-uugnay ng ebidensiya','May liham at artikulong parehong humihiling ng pagbabago ngunit magkaiba ang may-akda at mambabasa.','Ano ang unang dapat suriin?','May-akda, layunin, panahon at mambabasa','Haba lamang ng papel','Kulay lamang ng tinta'],
  ['Pamana ng kamalayan','Gagawa ang klase ng poster tungkol sa pagmamahal sa bayan.','Aling mensahe ang nakabatay sa makabuluhang nasyonalismo?','Paglingkuran ang kapuwa at suriin ang kasaysayan nang may ebidensiya','Kamuhian ang lahat ng ibang bansa','Ipagkalat ang anumang kuwento kahit walang batayan']
 ]]
],
6:[
 ['Tungo sa kalayaan ng Pilipinas',[
  ['Rebolusyonaryong adhikain','Itinatag ang Katipunan noong 1892 upang ipaglaban ang kalayaan mula sa Espanya.','Alin ang pagkakaiba ng adhikaing ito sa repormang kolonyal lamang?','Layunin nito ang kalayaan sa halip na pagbabago lamang sa kolonyal na pamamahala','Layunin nitong ipagbawal ang lahat ng pag-aaral','Wala itong layuning pampolitika'],
  ['Pagtimbang ng patotoo','May dalawang salaysay ng isang pangyayari sa himagsikan na magkaiba ang detalye.','Paano bubuo ng makatuwirang paliwanag?','Suriin ang pinagmulan at ihambing sa iba pang ebidensiya','Piliin ang mas sikat kahit walang batayan','Itapon ang parehong salaysay nang walang pagsusuri'],
  ['Ambag sa pakikibaka','Nagbigay ng pagkain, pag-aaruga at kanlungan si Melchora Aquino sa mga rebolusyonaryo.','Ano ang ipinakikita ng kaniyang ambag?','May mahalagang ambag sa pakikibaka bukod sa pakikipaglaban sa labanan','Mga may sandata lamang ang may ambag','Walang papel ang sibilyan sa kasaysayan'],
  ['Deklarasyon at pagkilala','Idineklara ang kalayaan noong Hunyo 12, 1898. Nagpatuloy pa ang mga hamon sa pagsasarili.','Aling pahayag ang mas tumpak?','Ang deklarasyon ay hindi nangangahulugang natapos agad ang lahat ng tunggalian','Natapos agad ang lahat ng hamon sa araw na iyon','Hindi nagkaroon ng deklarasyon'],
  ['Mga aral ng pagkilos','Sinusuri ng klase ang mga tagumpay at suliranin ng himagsikan.','Aling paliwanag ang nagpapakita ng mas malalim na pagsusuri?','Iugnay ang pamumuno, pagkakaisa, tunggalian at kalagayang panlipunan','Iisang tao lamang ang sanhi ng lahat ng pangyayari','Walang kinalaman ang kalagayan ng lipunan']
 ]],
 ['Imperyalismong Amerikano at Hapones',[
  ['Edukasyon at pamamahala','Lumawak ang pampublikong edukasyon sa panahon ng pamamahalang Amerikano, kasabay ng kolonyal na kapangyarihan.','Paano ito dapat suriin?','Kilalanin ang pagbabago sa edukasyon at ang konteksto ng kolonyal na pamamahala','Ituring na walang ugnayan ang edukasyon at kapangyarihan','Ipagpalagay na iisa ang karanasan ng lahat'],
  ['Pakikibaka at diplomasya','Gumamit ang mga Pilipino ng iba-ibang paraan upang isulong ang pagsasarili, kabilang ang pakikibaka at misyong pangkalayaan.','Ano ang makatuwirang kongklusyon?','Maraming anyo ang pagpupunyagi para sa kalayaan','Walang Pilipinong kumilos','Iisang paraan lamang ang ginamit sa lahat ng panahon'],
  ['Buhay sa digmaan','Nagkukuwento ang isang sibilyan tungkol sa kakulangan ng pagkain noong pananakop ng Hapon.','Ano ang maitutulong ng salaysay sa pag-aaral?','Pag-unawa sa karanasan ng sibilyan, kasama ng iba pang ebidensiya','Patunay na pareho ang lahat ng karanasan','Kapalit ng lahat ng uri ng dokumento'],
  ['Paglaban at pag-aaruga','May mga gerilya at sibilyang tumulong sa paglaban at pagligtas ng kapuwa noong digmaan.','Aling pagtalakay ang responsable?','Kilalanin ang ambag at bigat ng karanasan nang hindi ginagawang laro ang pagdurusa','Ipagdiwang ang pagdurusa ng sibilyan','Itago ang lahat ng salaysay ng nakaligtas'],
  ['Paglalagay sa panahon','Nauna ang deklarasyon noong 1898 kaysa pagkilala ng Estados Unidos sa kasarinlan noong Hulyo 4, 1946.','Ano ang ipinakikita ng paghahambing?','Magkaibang pangyayaring pangkasaysayan ang deklarasyon at pagkilala noong 1946','Iisang petsa at pangyayari ang dalawa','Walang kasarinlan na kinilala noong 1946']
 ]],
 ['Malayang bansa: 1946–1986',[
  ['Muling pagbangon','Matapos ang digmaan, kailangang ayusin ang mga tahanan, paaralan at kabuhayan.','Aling programa ang direktang tumutugon sa rehabilitasyon?','Pagpapanumbalik ng serbisyo at hanapbuhay','Pagsasara ng lahat ng paaralan','Pagbabawal sa pagtulong sa nasira'],
  ['Ugnayang pang-ekonomiya','Maaaring manatiling nakadepende sa ibang bansa ang ekonomiya kahit may pormal na kasarinlan.','Anong tanong ang dapat siyasatin?','Paano naaapektuhan ng mga kasunduan ang pagpapasiya at kabuhayan?','Anong kulay ng gusali ang pinakamaganda?','Paano maiiwasan ang lahat ng pagsusuri?'],
  ['Mga patakaran at epekto','May patakarang nagbibigay-priyoridad sa mga negosyong Pilipino sa ilang gawaing pang-ekonomiya.','Ano ang dapat suriin bukod sa layunin?','Sino ang nakinabang at ano ang epekto sa mamamayan','Pangalan lamang ng patakaran','Kung mahaba ang pamagat'],
  ['Karapatan sa ilalim ng Batas Militar','May mga dokumentadong paglabag sa karapatang pantao noong Batas Militar. Mahalaga ang mga tala at patotoo ng mga biktima.','Aling paraan ang nararapat sa pag-aaral?','Suriin ang mapagkakatiwalaang dokumento at igalang ang dignidad ng mga biktima','Burahin ang patotoo dahil hindi komportable','Ipagpalagay na walang paglabag kung walang larawan sa isang aklat'],
  ['People Power 1986','Naging mahalagang bahagi ng pagbabalik ng demokrasya ang mapayapang pagkilos ng mamamayan noong EDSA People Power 1986.','Anong aral ang maaaring iugnay sa kasalukuyan?','Mahalaga ang pakikilahok at pangangalaga sa mga karapatan','Hindi kailangan ang pananagutan ng pinuno','Walang papel ang mamamayan sa demokrasya']
 ]],
 ['Malaya, maunlad at makataong lipunan',[
  ['Boses ng mamamayan','May pulong tungkol sa ligtas na tubig. Nagsumite ang mga residente ng datos at mungkahi.','Ano ang ambag ng ganitong pakikilahok?','Natutulungan ang pamahalaang tumugon batay sa pangangailangan at ebidensiya','Inaalis nito ang karapatan ng iba na magsalita','Pinapalitan nito ang lahat ng batas'],
  ['Suriin bago ibahagi','May kumakalat na pahayag tungkol sa isang pampublikong programa ngunit walang petsa o sanggunian.','Ano ang unang hakbang?','Hanapin ang orihinal na mapagkakatiwalaang sanggunian at petsa','Ibahagi agad dahil marami nang nagbahagi','Dagdagan ng sariling imbentong detalye'],
  ['Kaunlarang para sa lahat','May proyektong pangkabuhayan ngunit hindi nakasasali ang mga taong may kapansanan.','Anong pagbabago ang mas makatao?','Alisin ang hadlang at magbigay ng angkop na paraan ng pakikilahok','Iwan silang walang pagkakataon','Ituring na sapat ang kita kahit may naiiwan'],
  ['Kapayapaan at paggalang','May hindi pagkakasundo ang dalawang pangkat sa paggamit ng pampublikong lugar.','Aling hakbang ang makatarungan?','Makinig sa magkabilang panig at humanap ng solusyong gumagalang sa karapatan','Ipalagay agad na mali ang mas maliit na pangkat','Gumamit ng banta upang patahimikin ang iba'],
  ['Adbokasiyang may batayan','Gagawa ang klase ng mungkahi para sa suliranin sa basura sa paaralan.','Aling plano ang pinakamainam?','Mangalap ng datos, magmungkahi ng hakbang at suriin ang resulta','Gumawa ng poster na may imbentong datos','Magtakda ng layunin na walang paraan ng pagsukat']
 ]]
]};
const tracks=[];
for(const [grade,quarters] of Object.entries(bank)) {
 const venues=quarters.map(([theme,rows],q)=>{
  const id=`g${grade}.q${q+1}`,prefix=id+'.a';
  const days=rows.map((row,d)=>{
   const template=structuredClone(base.days[d]),original=template.interactions[0];
   const choices=[row[3],row[4],row[5]],correct=(Number(grade)+q+d)%3;
   const answers=[...choices.slice(3-correct),...choices.slice(0,3-correct)];
   // With rotation right by correct slots the correct answer is at correct.
   const question={prompt:row[2],answers,correctIndex:correct,explanation:`${row[3]}. ${row[1]}`};
   const taskId=`${prefix}.d${d+1}`;
   const interaction={...original,id:taskId+'.mission',kind:'npc',role:'Guro',label:row[0],context:row[1],question,grants:{xp:20,coins:1,collectibles:d===4?1:0}};
   // One evidence-based encounter per mission. Preserve validated world routes.
   return {...template,id:taskId,title:row[0],objective:`${d===4?'Ilapat':'Siyasatin'}: ${row[2]}`,quarter:q+1,gradeLevel:Number(grade),interactions:[interaction]};
  });
  return {id:prefix,code:`Q${q+1}`,quarter:q+1,title:theme,playable:true,
   environment:{...base.environment,settingNote:'Learning hub lamang; hindi muling paglikha ng makasaysayang tagpo.'},days};
 });
 tracks.push({schemaVersion:3,trackId:`ap-g${grade}-v1`,gradeLevel:Number(grade),contentStatus:'teacher-review',
  source:{title:'DepEd MATATAG Araling Panlipunan Grades 4–10, August 2023',url:source,pages:Number(grade)===4?'16–20':Number(grade)===5?'22–30':'32–40'},
  coverageNote:'Original starter missions across four quarters; not full competency coverage or an approved school lesson plan.',
  markahan:{id:`g${grade}`,title:`Grade ${grade} • Apat na Markahan`,topic:'Araling Panlipunan',venues}});
}
const result={schemaVersion:1,tracks};
for(const destination of ['assets/village/grade_quests.json','firebase/functions/content/grade_quests.json'])
 fs.writeFileSync(path.join(root,destination),JSON.stringify(result,null,2)+'\n');
console.log(`Built ${tracks.length} grade tracks, ${tracks.flatMap(t=>t.markahan.venues.flatMap(v=>v.days)).length} missions.`);
// Always restore the school AP6 sequence after generating the Grade 4–5 baseline.
require('./build_school_ap6.cjs');
require('./build_grade45.cjs');
