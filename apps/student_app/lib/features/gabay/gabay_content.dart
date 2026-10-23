import '../journey/curriculum.dart';

class GabayWord {
  const GabayWord(
    this.filipino,
    this.english,
    this.simplified,
    this.traditional,
    this.pinyin,
    this.syllables, {
    this.audio,
  });
  final String filipino, english, simplified, traditional, pinyin, syllables;
  final String? audio;
  String chinese(bool traditionalScript) =>
      traditionalScript ? traditional : simplified;
  Map<String, String> get publicData => {'word': filipino};
}

const gabayWords = <GabayWord>[
  GabayWord('mapa', 'map', '地图', '地圖', 'dìtú', 'ma-pa'),
  GabayWord('iskala', 'scale', '比例尺', '比例尺', 'bǐlìchǐ', 'is-ka-la'),
  GabayWord('daungan', 'port', '港口', '港口', 'gǎngkǒu', 'da-u-ngan'),
  GabayWord('reporma', 'reform', '改革', '改革', 'gǎigé', 're-por-ma'),
  GabayWord('soberaniya', 'sovereignty', '主权', '主權', 'zhǔquán', 'so-be-ran-ya'),
  GabayWord(
    'konstitusyon',
    'constitution',
    '宪法',
    '憲法',
    'xiànfǎ',
    'kons-ti-tus-yon',
  ),
  GabayWord('republika', 'republic', '共和国', '共和國', 'gònghéguó', 're-pub-li-ka'),
  GabayWord('digmaan', 'war', '战争', '戰爭', 'zhànzhēng', 'dig-ma-an'),
  GabayWord(
    'pamahalaan',
    'government',
    '政府',
    '政府',
    'zhèngfǔ',
    'pa-ma-ha-la-an',
  ),
  GabayWord('kasunduan', 'agreement', '协议', '協議', 'xiéyì', 'ka-sun-du-an'),
  GabayWord('halalan', 'election', '选举', '選舉', 'xuǎnjǔ', 'ha-la-lan'),
  GabayWord('sensura', 'censorship', '审查', '審查', 'shěnchá', 'sen-su-ra'),
  GabayWord(
    'pananagutan',
    'accountability',
    '问责',
    '問責',
    'wènzé',
    'pa-na-na-gu-tan',
  ),
  GabayWord('patunay', 'evidence', '证据', '證據', 'zhèngjù', 'pa-tu-nay'),
  GabayWord(
    'kooperatiba',
    'cooperative',
    '合作社',
    '合作社',
    'hézuòshè',
    'ko-o-pe-ra-ti-ba',
  ),
  GabayWord(
    'manggagawa',
    'worker',
    '劳动者',
    '勞動者',
    'láodòngzhě',
    'mang-ga-ga-wa',
  ),
  GabayWord('magsasaka', 'farmer', '农民', '農民', 'nóngmín', 'mag-sa-sa-ka'),
  GabayWord('batas', 'law', '法律', '法律', 'fǎlǜ', 'ba-tas'),
  GabayWord('datos', 'data', '数据', '數據', 'shùjù', 'da-tos'),

  GabayWord(
    'Pilipinas',
    'Philippines',
    '菲律宾',
    '菲律賓',
    'Fēilǜbīn',
    'Pi-li-pi-nas',
    audio: 'audio/gabay/pilipinas.mp3',
  ),
  GabayWord('lupa', 'land / soil', '陆地／土壤', '陸地／土壤', 'lùdì / tǔrǎng', 'lu-pa'),
  GabayWord('tubig', 'water', '水', '水', 'shuǐ', 'tu-big'),
  GabayWord(
    'baybayin',
    'coast / shoreline (in this lesson)',
    '海岸',
    '海岸',
    'hǎi’àn',
    'bay-ba-yin',
  ),
  GabayWord('pamayanan', 'community', '社区', '社區', 'shèqū', 'pa-ma-ya-nan'),
  GabayWord(
    'kapuluan',
    'archipelago / group of islands',
    '群岛',
    '群島',
    'qúndǎo',
    'ka-pu-lu-an',
  ),
  GabayWord('pulo', 'island', '岛屿', '島嶼', 'dǎoyǔ', 'pu-lo'),
  GabayWord('dagat', 'sea', '海', '海', 'hǎi', 'da-gat'),
  GabayWord(
    'katubigan',
    'bodies of water',
    '水域',
    '水域',
    'shuǐyù',
    'ka-tu-bi-gan',
  ),
  GabayWord(
    'kabuhayan',
    'livelihood / how people earn a living',
    '生计',
    '生計',
    'shēngjì',
    'ka-bu-ha-yan',
  ),
  GabayWord('teritoryo', 'territory', '领土', '領土', 'lǐngtǔ', 'te-ri-tor-yo'),
  GabayWord(
    'himpapawid',
    'airspace / sky',
    '领空／天空',
    '領空／天空',
    'lǐngkōng / tiānkōng',
    'him-pa-pa-wid',
  ),
  GabayWord(
    'pangangalaga',
    'care / protection',
    '保护',
    '保護',
    'bǎohù',
    'pa-nga-nga-la-ga',
  ),
  GabayWord(
    'kalayaan',
    'freedom / independence',
    '自由／独立',
    '自由／獨立',
    'zìyóu / dúlì',
    'ka-la-ya-an',
  ),
  GabayWord(
    'nasyonalismo',
    'nationalism',
    '民族主义',
    '民族主義',
    'mínzú zhǔyì',
    'nas-yo-na-lis-mo',
  ),
  GabayWord(
    'pamahalaan',
    'government',
    '政府',
    '政府',
    'zhèngfǔ',
    'pa-ma-ha-la-an',
  ),
  GabayWord('karapatan', 'rights', '权利', '權利', 'quánlì', 'ka-ra-pa-tan'),
  GabayWord('demokrasya', 'democracy', '民主', '民主', 'mínzhǔ', 'de-mok-ras-ya'),
  GabayWord('kasarinlan', 'independence', '独立', '獨立', 'dúlì', 'ka-sa-rin-lan'),
  GabayWord('mamamayan', 'citizen', '公民', '公民', 'gōngmín', 'ma-ma-ma-yan'),
];

// These are draft learning supports, not replacements for the assessed curriculum.
class GabayLesson {
  const GabayLesson(
    this.id,
    this.english,
    this.simplified,
    this.traditional,
    this.words,
  );
  final String id, english, simplified, traditional;
  final List<String> words;
  String chinese(bool traditionalScript) =>
      traditionalScript ? traditional : simplified;
}

const gabayLessons = <GabayLesson>[
  GabayLesson(
    'm1.a.d1',
    'Recognise land and water as parts of the Philippine environment.',
    '认识陆地和水是菲律宾环境的一部分。',
    '認識陸地和水是菲律賓環境的一部分。',
    ['Pilipinas', 'lupa', 'tubig', 'baybayin', 'pamayanan'],
  ),
  GabayLesson(
    'm1.a.d2',
    'Explain what an archipelago is: a group of islands.',
    '解释群岛的含义：由多个岛屿组成的岛群。',
    '解釋群島的含義：由多個島嶼組成的島群。',
    ['Pilipinas', 'kapuluan', 'pulo'],
  ),
  GabayLesson(
    'm1.a.d3',
    'Connect islands, seas and the ways people earn a living.',
    '了解岛屿、海洋与人们生计之间的联系。',
    '了解島嶼、海洋與人們生計之間的聯繫。',
    ['Pilipinas', 'pulo', 'dagat', 'katubigan', 'kabuhayan'],
  ),
  GabayLesson(
    'm1.a.d4',
    'Recognise land, bodies of water and airspace when studying territory.',
    '学习领土时，认识陆地、水域和领空。',
    '學習領土時，認識陸地、水域和領空。',
    ['Pilipinas', 'lupa', 'katubigan', 'himpapawid', 'teritoryo'],
  ),
  GabayLesson(
    'm1.a.d5',
    'Explain why territory matters and why we should care for it.',
    '解释领土的重要性以及保护领土的意义。',
    '解釋領土的重要性以及保護領土的意義。',
    ['Pilipinas', 'teritoryo', 'pangangalaga'],
  ),
];
GabayLesson? gabayLesson(String id) {
  final territory = RegExp(r'^pcc6\.q1\.c1\.d([1-5])$').firstMatch(id);
  if (territory != null) {
    return gabayLessons[int.parse(territory.group(1)!) - 1];
  }
  final school = RegExp(r'^pcc6\.q([1-4])\.c([1-7])\.d[1-5]$').firstMatch(id);
  if (school != null) {
    final index =
        const [0, 5, 10, 17][int.parse(school.group(1)!) - 1] +
        int.parse(school.group(2)!) -
        1;
    if (index < schoolGabayTopics.length) {
      final topic = schoolGabayTopics[index];
      return GabayLesson(
        id,
        'Study: ${topic[0]}. Read the Filipino evidence, then identify concepts, connect ideas, order events and explain your answer.',
        '学习：${topic[1]}。阅读菲律宾语资料，认识概念、联系观点、排列事件，并解释答案。',
        '學習：${topic[2]}。閱讀菲律賓語資料，認識概念、聯繫觀點、排列事件，並解釋答案。',
        const ['Pilipinas', 'pamayanan', 'pangangalaga'],
      );
    }
  }
  for (final lesson in gabayLessons) {
    if (lesson.id == id) return lesson;
  }
  return null;
}

GabayWord? gabayWord(String word) {
  for (final entry in gabayWords) {
    if (entry.filipino.toLowerCase() == word.toLowerCase()) return entry;
  }
  return null;
}

List<GabayWord> wordsForDay(String dayId) {
  final lesson = gabayLesson(dayId);
  return lesson == null
      ? gabayWords
      : [for (final word in lesson.words) gabayWord(word)!];
}

Uri googleTranslateUri({bool fromEnglish = false}) => Uri.https(
  'translate.google.com',
  '/',
  {'sl': fromEnglish ? 'en' : 'zh-CN', 'tl': 'tl', 'op': 'translate'},
);

// Bilingual topic support follows the school sequence; not a verbatim lesson translation.
const schoolGabayTopics = <List<String>>[
  ['Philippine territory', '菲律宾领土', '菲律賓領土'],
  ['National consciousness', '民族意识', '民族意識'],
  ['Movements and nationalism', '民族主义运动', '民族主義運動'],
  ['Revolution and independence', '革命与独立', '革命與獨立'],
  ['Philippine–American War', '菲美战争', '菲美戰爭'],
  ['Reviewing independence', '重温独立历程', '重溫獨立歷程'],
  ['Philippine–American War evidence', '菲美战争史料', '菲美戰爭史料'],
  ['Cultural changes under American rule', '美国统治时期的文化变化', '美國統治時期的文化變化'],
  ['Government and economic changes', '政府与经济的变化', '政府與經濟的變化'],
  ['Life in the Commonwealth', '自治邦时期的生活', '自治邦時期的生活'],
  ['Japanese occupation', '日本占领时期', '日本佔領時期'],
  ['Administration during occupation', '占领时期的行政管理', '佔領時期的行政管理'],
  ['Challenges of independence', '独立后的挑战', '獨立後的挑戰'],
  ['Sovereignty and nationhood', '主权与国家地位', '主權與國家地位'],
  ['Third Republic: Roxas to Magsaysay', '第三共和国：罗哈斯至麦格赛赛', '第三共和國：羅哈斯至麥格賽賽'],
  ['Third Republic: Garcia to Marcos', '第三共和国：加西亚至马科斯', '第三共和國：加西亞至馬科斯'],
  ['Sustaining the Third Republic', '维护第三共和国', '維護第三共和國'],
  ['Martial Law', '戒严时期', '戒嚴時期'],
  ['Responses to New Republic policies', '对新共和国政策的回应', '對新共和國政策的回應'],
  ['New Republic, 1981–1986', '新共和国，1981至1986年', '新共和國，1981至1986年'],
  ['Restoration of democracy', '恢复民主', '恢復民主'],
  ['Nation-building since 1986', '1986年以来的国家建设', '1986年以來的國家建設'],
  ['Contemporary social issues', '当代社会议题', '當代社會議題'],
  ['Citizens and development', '公民与发展', '公民與發展'],
];

List<GabayWord> wordsForLesson(LearningDay day) {
  if (day.id.startsWith('m1.')) return wordsForDay(day.id);
  final text =
      '${day.title} ${day.objective} ${day.interactions.map((i) => i.data['context']).join(' ')}'
          .toLowerCase();
  final matching = gabayWords
      .where((w) => text.contains(w.filipino.toLowerCase()))
      .toList();
  return matching.isEmpty ? gabayWords : matching;
}
