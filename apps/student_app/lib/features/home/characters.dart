import '../../core/student_store.dart';

/// Home-only roster. Edit these placeholder requirements without changing progress rules.
enum CharacterUnlockType { defaultCharacter, level, quarterComplete, reward }

class HomeCharacter {
  const HomeCharacter(
    this.id,
    this.name,
    this.unlockType,
    this.unlockValue, {
    this.imagePath = '',
    this.backgroundPath = '',
  });
  final String id;
  final String name;
  final CharacterUnlockType unlockType;
  final Object? unlockValue;
  final String imagePath;
  final String backgroundPath;

  /// A single optimized stage from the supplied Blender boards, loaded on focus.
  String get sceneAsset => 'assets/backgrounds/3d/$id.glb';
  String get portraitPath => 'assets/images/home_characters/portraits/$id.png';
  CharacterIntroduction get introduction => characterIntroductions[id]!;

  /// Owned characters (the default and any the student has used) never lock
  /// again; the others unlock by their progress rule.
  bool isUnlocked(StudentStore store) =>
      store.ownedCharacters.contains(id) || _meetsRequirement(store);

  bool _meetsRequirement(StudentStore store) => switch (unlockType) {
    CharacterUnlockType.defaultCharacter => true,
    CharacterUnlockType.level =>
      (store.journey == null
              ? store.nextLevel
              : store.journey!.completed.length + 1) >=
          (unlockValue as int),
    CharacterUnlockType.quarterComplete =>
      store.journey?.quarterComplete(unlockValue as int) ?? false,
    CharacterUnlockType.reward =>
      store.journey?.claims.contains(unlockValue) ?? false,
  };
  String get requirement => switch (unlockType) {
    CharacterUnlockType.defaultCharacter => 'Unlocked',
    CharacterUnlockType.level => 'Reach Level $unlockValue',
    CharacterUnlockType.quarterComplete => 'Finish Q$unlockValue',
    CharacterUnlockType.reward => 'Earn reward: $unlockValue',
  };

  static const all = [
    HomeCharacter(
      'andres',
      'Andres Bonifacio',
      CharacterUnlockType.defaultCharacter,
      null,
      imagePath: 'assets/images/home_characters/andres.png',
      backgroundPath: 'assets/backgrounds/andres.png',
    ),
    HomeCharacter(
      'emilio_jacinto',
      'Emilio Jacinto',
      CharacterUnlockType.level,
      5,
      imagePath: 'assets/images/home_characters/emilio_jacinto.png',
      backgroundPath: 'assets/backgrounds/emilio_jacinto.png',
    ),
    HomeCharacter(
      'emilio_aguinaldo',
      'Emilio Aguinaldo',
      CharacterUnlockType.quarterComplete,
      1,
      imagePath: 'assets/images/home_characters/emilio_aguinaldo.png',
      backgroundPath: 'assets/backgrounds/emilio_aguinaldo.png',
    ),
    HomeCharacter(
      'apolinario_mabini',
      'Apolinario Mabini',
      CharacterUnlockType.level,
      10,
      imagePath: 'assets/images/home_characters/apolinario_mabini.png',
      backgroundPath: 'assets/backgrounds/apolinario_mabini.png',
    ),
    HomeCharacter(
      'antonio_luna',
      'Antonio Luna',
      CharacterUnlockType.level,
      15,
      imagePath: 'assets/images/home_characters/antonio_luna.png',
      backgroundPath: 'assets/backgrounds/antonio_luna.png',
    ),
    HomeCharacter(
      'gregorio_del_pilar',
      'Gregorio del Pilar',
      CharacterUnlockType.level,
      20,
      imagePath: 'assets/images/home_characters/gregorio_del_pilar.png',
      backgroundPath: 'assets/backgrounds/gregorio_del_pilar.png',
    ),
    HomeCharacter(
      'manuel_quezon',
      'Manuel L. Quezon',
      CharacterUnlockType.quarterComplete,
      2,
      imagePath: 'assets/images/home_characters/manuel_quezon.png',
      backgroundPath: 'assets/backgrounds/manuel_quezon.png',
    ),
    HomeCharacter(
      'sergio_osmena',
      'Sergio Osmeña',
      CharacterUnlockType.level,
      35,
      imagePath: 'assets/images/home_characters/sergio_osmena.png',
      backgroundPath: 'assets/backgrounds/sergio_osmena.png',
    ),
    HomeCharacter(
      'josefa_llanes_escoda',
      'Josefa Llanes Escoda',
      CharacterUnlockType.level,
      40,
      imagePath: 'assets/images/home_characters/josefa_llanes_escoda.png',
      backgroundPath: 'assets/backgrounds/josefa_llanes_escoda.png',
    ),
    HomeCharacter(
      'jose_abad_santos',
      'José Abad Santos',
      CharacterUnlockType.level,
      45,
      imagePath: 'assets/images/home_characters/jose_abad_santos.png',
      backgroundPath: 'assets/backgrounds/jose_abad_santos.png',
    ),
    HomeCharacter(
      'manuel_roxas',
      'Manuel Roxas',
      CharacterUnlockType.quarterComplete,
      3,
      imagePath: 'assets/images/home_characters/manuel_roxas.png',
      backgroundPath: 'assets/backgrounds/manuel_roxas.png',
    ),
    HomeCharacter(
      'elpidio_quirino',
      'Elpidio Quirino',
      CharacterUnlockType.level,
      65,
      imagePath: 'assets/images/home_characters/elpidio_quirino.png',
      backgroundPath: 'assets/backgrounds/elpidio_quirino.png',
    ),
    HomeCharacter(
      'ramon_magsaysay',
      'Ramon Magsaysay',
      CharacterUnlockType.level,
      75,
      imagePath: 'assets/images/home_characters/ramon_magsaysay.png',
      backgroundPath: 'assets/backgrounds/ramon_magsaysay.png',
    ),
    HomeCharacter(
      'carlos_garcia',
      'Carlos P. Garcia',
      CharacterUnlockType.level,
      85,
      imagePath: 'assets/images/home_characters/carlos_garcia.png',
      backgroundPath: 'assets/backgrounds/carlos_garcia.png',
    ),
    HomeCharacter(
      'diosdado_macapagal',
      'Diosdado Macapagal',
      CharacterUnlockType.quarterComplete,
      4,
      imagePath: 'assets/images/home_characters/diosdado_macapagal.png',
      backgroundPath: 'assets/backgrounds/diosdado_macapagal.png',
    ),
    HomeCharacter(
      'rizal',
      'Jose Rizal',
      CharacterUnlockType.level,
      3,
      imagePath: 'assets/images/home_characters/rizal.png',
    ),
    HomeCharacter(
      'gabriela',
      'Gabriela Silang',
      CharacterUnlockType.level,
      12,
      imagePath: 'assets/images/home_characters/gabriela.png',
    ),
    HomeCharacter(
      'melchora',
      'Melchora Aquino',
      CharacterUnlockType.level,
      25,
      imagePath: 'assets/images/home_characters/melchora.png',
    ),
  ];
  static HomeCharacter find(String? id) =>
      all.firstWhere((c) => c.id == id, orElse: () => all.first);
}

class CharacterIntroduction {
  const CharacterIntroduction({
    required this.role,
    required this.years,
    required this.summary,
    required this.contributions,
    required this.reflection,
    required this.sourceTitle,
    required this.sourceUrl,
  });
  final String role, years, summary, reflection, sourceTitle, sourceUrl;
  final List<String> contributions;
}

// Short, child-friendly paraphrases; source links let families explore the context.
const characterIntroductions = <String, CharacterIntroduction>{
  "andres": CharacterIntroduction(
    role: "Supremo ng Katipunan",
    years: "1863–1897",
    summary:
        "Si Andres Bonifacio ay isa sa mga nagtatag at namuno sa Katipunan. Nagtipon ang samahang ito ng mga Pilipinong naghahangad ng kalayaan mula sa pamamahala ng Espanya.",
    contributions: [
      "Kasamang nagtatag ng Katipunan noong 1892.",
      "Namuno sa kilusang humantong sa Himagsikan ng 1896.",
    ],
    reflection:
        "Paano nakatutulong ang pagtutulungan sa isang mahalagang layunin?",
    sourceTitle: "Proclamation No. 884",
    sourceUrl: "https://lawphil.net/executive/proc/proc1992/proc_884_1992.html",
  ),
  "emilio_jacinto": CharacterIntroduction(
    role: "Manunulat at Katipunero",
    years: "1875–1899",
    summary:
        "Si Emilio Jacinto ay manunulat at pinuno sa Katipunan. Ginamit niya ang panulat upang magpaliwanag ng mga prinsipyo at pananagutan ng mga kasapi.",
    contributions: [
      "Sumulat ng Kartilya ng Katipunan at Liwanag at Dilim.",
      "Tumulong sa pagtatatag ng pahayagang Kalayaan.",
    ],
    reflection: "Paano natin maisasabuhay ang paggalang at mabuting asal?",
    sourceTitle: "NHCP · Emilio Jacinto",
    sourceUrl:
        "https://philhistoricsites.nhcp.gov.ph/registry_database/pook-na-pinaglibingan-kay-emilio-jacinto/",
  ),
  "emilio_aguinaldo": CharacterIntroduction(
    role: "Pangulo ng Unang Republika",
    years: "1869–1964",
    summary:
        "Si Emilio Aguinaldo ay pinunong rebolusyonaryo at naging pangulo ng Unang Republika ng Pilipinas. Sa Malolos, nagtipon ang mga kinatawan upang bumuo ng saligang batas.",
    contributions: [
      "Pinamunuan ang Unang Republika na pinasinayaan noong 1899.",
      "Ipinatawag ang Kongreso ng Malolos noong 1898.",
    ],
    reflection: "Bakit mahalaga ang saligang batas sa isang bansa?",
    sourceTitle: "NHCP · Emilio Aguinaldo",
    sourceUrl:
        "https://philhistoricsites.nhcp.gov.ph/registry_database/emilio-aguinaldo-y-famy-malolos/",
  ),
  "apolinario_mabini": CharacterIntroduction(
    role: "Tagapayo at palaisip",
    years: "1864–1903",
    summary:
        "Si Apolinario Mabini ay abogado, manunulat, at tagapayo ng pamahalaang rebolusyonaryo. Patuloy siyang naglingkod sa kabila ng kapansanang dulot ng polio.",
    contributions: [
      "Naging punong tagapayo ni Emilio Aguinaldo.",
      "Nanungkulan bilang punong ministro at kalihim ng ugnayang panlabas noong 1899.",
    ],
    reflection: "Paano makatutulong ang maingat na pag-iisip sa pagpapasiya?",
    sourceTitle: "NHCP · Apolinario Mabini",
    sourceUrl:
        "https://philhistoricsites.nhcp.gov.ph/registry_database/apolinario-mabini-national-monument/",
  ),
  "antonio_luna": CharacterIntroduction(
    role: "Heneral, siyentista, manunulat",
    years: "1866–1899",
    summary:
        "Si Antonio Luna ay heneral na may pagsasanay din sa parmasya. Naglingkod siya bilang manunulat at pinunong militar noong panahon ng pakikibaka para sa kalayaan.",
    contributions: [
      "Itinatag ang pahayagang La Independencia noong 1898.",
      "Naging punong komandante ng hukbo ng Republika noong 1899.",
    ],
    reflection: "Bakit mahalaga ang paghahanda at disiplina sa isang pangkat?",
    sourceTitle: "NHCP · Antonio Luna",
    sourceUrl:
        "https://nhcphistoricsites.blogspot.com/2020/11/antonio-luna-1866-1899.html",
  ),
  "gregorio_del_pilar": CharacterIntroduction(
    role: "Heneral sa Pasong Tirad",
    years: "1875–1899",
    summary:
        "Si Gregorio del Pilar ay batang heneral na nakilala sa Labanan sa Pasong Tirad. Kasama ng kanyang pangkat, ipinagtanggol niya ang landas upang makaurong ang pamahalaan ni Aguinaldo.",
    contributions: [
      "Namuno sa pagtatanggol sa Pasong Tirad noong 2 Disyembre 1899.",
      "Tumulong na pangalagaan ang pag-urong ni Aguinaldo at ng kanyang mga kasama.",
    ],
    reflection: "Ano ang pananagutan ng isang pinuno sa kanyang mga kasama?",
    sourceTitle: "NHCP · Battle of Tirad Pass",
    sourceUrl:
        "https://philhistoricsites.nhcp.gov.ph/registry_database/battle-of-tirad-pass/",
  ),
  "manuel_quezon": CharacterIntroduction(
    role: "Pangulo ng Komonwelt",
    years: "1878–1944",
    summary:
        "Si Manuel L. Quezon ay naging unang pangulo ng Komonwelt ng Pilipinas. Bago ito, naglingkod siya sa kapulungan at Senado at nagsulong ng paghahanda para sa kalayaan.",
    contributions: [
      "Naging pangulo ng Senado mula 1916.",
      "Pinamunuan ang misyon para sa batas pangkalayaan noong 1934.",
    ],
    reflection:
        "Bakit kailangan ang paghahanda bago ang isang malaking pagbabago?",
    sourceTitle: "Senate · Manuel Luis Quezon",
    sourceUrl: "https://legacy.senate.gov.ph/senators/senpres/quezon.asp",
  ),
  "sergio_osmena": CharacterIntroduction(
    role: "Pinuno mula sa Cebu",
    years: "1878–1961",
    summary:
        "Si Sergio Osmeña ay pinunong mula sa Cebu na naglingkod sa iba’t ibang bahagi ng pamahalaan. Naging pangulo siya ng Komonwelt noong mga huling taon ng Ikalawang Digmaang Pandaigdig.",
    contributions: [
      "Naging unang ispiker ng Kapulungang Pilipino.",
      "Nanungkulan bilang pangulo ng Komonwelt noong 1944–1946.",
    ],
    reflection: "Paano nagbabago ang tungkulin ng pinuno sa panahon ng krisis?",
    sourceTitle: "NHCP · Sergio Osmeña",
    sourceUrl:
        "https://philhistoricsites.nhcp.gov.ph/registry_database/sergio-osmena-house-historical-landmark/",
  ),
  "josefa_llanes_escoda": CharacterIntroduction(
    role: "Tagapagtaguyod ng kababaihan",
    years: "1898–1945",
    summary:
        "Si Josefa Llanes Escoda ay guro at tagapagtaguyod ng mga karapatan ng kababaihan. Nagsulong siya ng pagkakataong matuto, mamuno, at makilahok sa lipunan.",
    contributions: [
      "Isa sa mga nagsulong ng karapatang bumoto ng kababaihan noong 1937.",
      "Sinimulan ang Girl Scouts of the Philippines bago ito naisabatas noong 1940.",
    ],
    reflection: "Paano mabibigyan ng patas na pagkakataon ang bawat isa?",
    sourceTitle: "NHCP · Josefa Llanes Escoda",
    sourceUrl:
        "https://memory.nhcp.gov.ph/historical-sites/josefa-llanes-escoda/",
  ),
  "jose_abad_santos": CharacterIntroduction(
    role: "Punong mahistrado",
    years: "1886–1942",
    summary:
        "Si José Abad Santos ay abogado at punong mahistrado ng Korte Suprema. Kilala siya sa pagpapanatili ng kanyang katapatan sa bansa sa panahon ng digmaan.",
    contributions: [
      "Naging punong mahistrado noong Disyembre 1941.",
      "Tumangging makiisa sa puwersang mananakop noong 1942.",
    ],
    reflection: "Bakit mahalaga ang paninindigan para sa tama?",
    sourceTitle: "NHCP · Jose Abad Santos",
    sourceUrl:
        "https://philhistoricsites.nhcp.gov.ph/registry_database/jose-abad-santos/",
  ),
  "manuel_roxas": CharacterIntroduction(
    role: "Pangulo sa panahon ng pagbangon",
    years: "1892–1948",
    summary:
        "Si Manuel Roxas ay naging huling pangulo ng Komonwelt at unang pangulo ng Ikatlong Republika. Naglingkod siya sa panahong muling bumabangon ang bansa matapos ang digmaan.",
    contributions: [
      "Naging ispiker ng Kapulungan at pangulo ng Senado.",
      "Nanungkulan bilang pangulo noong 1946–1948.",
    ],
    reflection:
        "Ano ang unang dapat pagtuunan sa muling pagbangon ng isang pamayanan?",
    sourceTitle: "NHCP · Manuel Acuña Roxas",
    sourceUrl:
        "https://philhistoricsites.nhcp.gov.ph/registry_database/birthplace-of-manuel-acuna-roxas/",
  ),
  "elpidio_quirino": CharacterIntroduction(
    role: "Pinuno sa muling pagbangon",
    years: "1890–1956",
    summary:
        "Si Elpidio Quirino ay guro, abogado, at naging pangulo ng Pilipinas. Nakatuon ang kanyang pamahalaan sa pagbangon ng ekonomiya at pagpapanumbalik ng kapayapaan matapos ang digmaan.",
    contributions: [
      "Naging pangalawang pangulo noong 1946.",
      "Nagsimulang manungkulan bilang pangulo noong 1948.",
    ],
    reflection: "Paano magkakaugnay ang kabuhayan at kapayapaan?",
    sourceTitle: "NHCP · Elpidio Quirino",
    sourceUrl:
        "https://philhistoricsites.nhcp.gov.ph/registry_database/elpidio-r-quirino-1890-1956/",
  ),
  "ramon_magsaysay": CharacterIntroduction(
    role: "Pinuno mula sa Zambales",
    years: "1907–1957",
    summary:
        "Si Ramon Magsaysay ay naging pinunong gerilya noong digmaan at kalaunan ay pangulo ng Pilipinas. Mula sa Zambales, naglingkod siya sa mga tungkuling sibilyan at militar.",
    contributions: [
      "Hinirang na kalihim ng tanggulang pambansa noong 1950.",
      "Naging pangulo ng Pilipinas noong 1953.",
    ],
    reflection:
        "Paano makikinig ang isang pinuno sa pangangailangan ng mamamayan?",
    sourceTitle: "NHCP via PIA · Ramon Magsaysay",
    sourceUrl:
        "https://pia.gov.ph/press-release/nhcp-observes-the-69th-death-anniversary-of-ramon-magsaysay/",
  ),
  "carlos_garcia": CharacterIntroduction(
    role: "Guro, makata, at pangulo",
    years: "1896–1971",
    summary:
        "Si Carlos P. Garcia ay guro, makata, at naging pangulo ng Pilipinas. Naglingkod din siya bilang gobernador ng Bohol, senador, at pangalawang pangulo.",
    contributions: [
      "Naging senador bago mahalal na pangalawang pangulo noong 1953.",
      "Binigyang-diin ng patakarang Filipino First ang pakikilahok ng mga Pilipino sa ekonomiya.",
    ],
    reflection:
        "Paano tayo makatutulong sa mga lokal na produkto at hanapbuhay?",
    sourceTitle: "Senate · Carlos P. Garcia",
    sourceUrl:
        "https://legacy.senate.gov.ph/senators/former_senators/carlos_garcia.htm",
  ),
  "diosdado_macapagal": CharacterIntroduction(
    role: "Pangulo at tagapagtaguyod ng reporma",
    years: "1910–1997",
    summary:
        "Si Diosdado Macapagal ay abogado at naging pangulo ng Pilipinas. Kabilang sa mga hakbang sa kanyang panahon ang pagbabago sa paggunita ng Araw ng Kalayaan at reporma sa lupang sakahan.",
    contributions: [
      "Itinakda ang pagdiriwang ng kalayaan sa Hunyo 12.",
      "Nilagdaan ang Agricultural Land Reform Code noong 1963.",
    ],
    reflection: "Bakit mahalaga sa kasaysayan ang mga paggunita at batas?",
    sourceTitle: "NCCA · Philippine History Source Book",
    sourceUrl:
        "https://ncca.gov.ph/wp-content/uploads/2021/09/PHILIPPINE-HISTORY-SOURCE-BOOK-FINAL-SEP022021.pdf",
  ),
  "rizal": CharacterIntroduction(
    role: "Manggagamot at manunulat",
    years: "1861–1896",
    summary:
        "Si Jose Rizal ay manggagamot at manunulat na gumamit ng panulat upang suriin ang kalagayan ng lipunan. Naging mahalaga ang kanyang mga akda sa paghubog ng kamalayang makabayan.",
    contributions: [
      "Sumulat ng Noli Me Tangere at El Filibusterismo.",
      "Naglingkod sa Dapitan bilang manggagamot at guro.",
    ],
    reflection:
        "Paano makatutulong ang pagbasa at pag-aaral sa ating pamayanan?",
    sourceTitle: "NCCA · Philippine literature",
    sourceUrl:
        "https://ncca.gov.ph/about-ncca-3/subcommissions/subcommission-on-the-arts-sca/literary-arts/the-literary-forms-in-philippine-literature/",
  ),
  "gabriela": CharacterIntroduction(
    role: "Pinuno ng pag-aalsa sa Ilocos",
    years: "1731–1763",
    summary:
        "Si Gabriela Silang ay pinunong nagpatuloy ng pag-aalsa sa Ilocos matapos mamatay si Diego Silang. Naging mahalagang bahagi siya ng paglaban sa pamamahalang kolonyal noong 1763.",
    contributions: [
      "Ipinagpatuloy ang pamumuno matapos ang pagkamatay ni Diego.",
      "Nagtipon ng mga kasamahan para sa pag-aalsa sa Ilocos.",
    ],
    reflection:
        "Paano naipakikita ang tapang at pamumuno sa iba’t ibang paraan?",
    sourceTitle: "University of Pennsylvania · Gabriela Silang",
    sourceUrl: "https://ccat.sas.upenn.edu/tagalog/bayani.html",
  ),
  "melchora": CharacterIntroduction(
    role: "Tandang Sora · Ina ng Katipunan",
    years: "1812–1919",
    summary:
        "Si Melchora Aquino, o Tandang Sora, ay tumulong sa mga Katipunero. Nagbigay siya ng pagkain, kanlungan, at pag-aalaga sa mga nangangailangan sa panahon ng himagsikan.",
    contributions: [
      "Naglaan ng pagkain at tulong sa mga Katipunero.",
      "Ipinagamit ang kanyang tahanan bilang kanlungan at lugar ng pagpupulong.",
    ],
    reflection:
        "Bakit mahalagang bahagi ng kabayanihan ang pag-aalaga sa kapwa?",
    sourceTitle: "Quezon City · Tandang Sora",
    sourceUrl:
        "https://quezoncity.gov.ph/program/tandang-sora-womens-museum-2/",
  ),
};
