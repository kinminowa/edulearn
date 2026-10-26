import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import '../journey/explorer_journal.dart';
import '../journey/lesson_library.dart';
import 'gabay_context.dart';
import 'gabay_screen.dart';
import 'gabay_speech.dart';
import 'gabay_language.dart';
import 'gabay_companion.dart';

class GabayHubScreen extends StatefulWidget {
  const GabayHubScreen({
    super.key,
    required this.store,
    this.gameplay = false,
    this.interactionId,
    this.speech,
    this.initialDayId,
  });
  final StudentStore store;
  final bool gameplay;
  final String? interactionId;
  final String? initialDayId;
  final GabaySpeech? speech;
  @override
  State<GabayHubScreen> createState() => _GabayHubScreenState();
}

class _GabayHubScreenState extends State<GabayHubScreen>
    with WidgetsBindingObserver {
  late String dayId;
  late final GabaySpeech speech = widget.speech ?? GabaySpeech();
  String mode = 'mission';
  bool english = false, loading = false;
  GabayLanguage selectedLanguage = GabayLanguage.filipino;
  GabayTranslations? translations;
  bool get chinese => selectedLanguage.chinese;
  String tr(String normal, String simplified, [String? traditional]) => !chinese
      ? normal
      : selectedLanguage == GabayLanguage.traditional
      ? (traditional ?? simplified)
      : simplified;
  String? error;
  @override
  void initState() {
    super.initState();
    dayId = widget.initialDayId ?? widget.store.journey!.currentDayId;
    WidgetsBinding.instance.addObserver(this);
    unawaited(loadPreference());
    unawaited(loadTranslations());
  }

  Future<void> loadTranslations() async {
    try {
      final value = await GabayTranslations.load();
      if (mounted) setState(() => translations = value);
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Chinese lesson support could not load. Filipino evidence remains available.',
        );
      }
    }
  }

  Future<void> chooseLanguage(GabayLanguage value) async {
    await speech.stop();
    if (!mounted) return;
    setState(() {
      selectedLanguage = value;
      english = false;
      error = null;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('gabay_language', value.code);
  }

  Future<void> loadPreference() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        selectedLanguage = GabayLanguage.fromCode(
          prefs.getString('gabay_language'),
        );
        english = !chinese && (prefs.getBool('gabay_english_support') ?? false);
      });
    }
  }

  Future<void> language(bool value) async {
    await speech.stop();
    if (!mounted) return;
    setState(() => english = value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('gabay_english_support', value);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(speech.stop());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(speech.dispose());
    super.dispose();
  }

  Future<void> read(GabayContext context) async {
    final localized = translations?.forLesson(context, selectedLanguage);
    if (chinese && localized == null) {
      setState(
        () => error = tr(
          '',
          '本课资料已更改或尚未翻译。请查看菲律宾语原文；不会播放旧翻译。',
          '本課資料已更改或尚未翻譯。請查看菲律賓語原文；不會播放舊翻譯。',
        ),
      );
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await speech.read(
        chinese
            ? '${localized!['title']}。${mode == 'hint'
                  ? localized['hint']
                  : mode == 'mission'
                  ? chineseNextStep(context)
                  : localized['explanation']}'
            : english
            ? context.english
            : mode == 'hint'
            ? context.hint
            : mode == 'mission'
            ? context.nextStep
            : '${context.day.title}. ${context.reading}',
        english: english,
        language: chinese ? selectedLanguage.locale : null,
      );
    } on PlatformException catch (e) {
      if (mounted && e.code != 'cancelled') {
        setState(
          () => error = chinese
              ? tr(
                  '',
                  '无法启动普通话语音。请在 Android 的文字转语音设置中安装离线普通话语音。',
                  '無法啟動普通話語音。請在 Android 的文字轉語音設定中安裝離線普通話語音。',
                )
              : e.message ?? 'The device voice could not start.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Read aloud needs an installed offline voice in the Android app. You can continue reading here.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> introduce() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await speech.read(
        tr(
          'Kumusta! Ako si Gabay. Tara, matuto.',
          '你好！我是你的学习伙伴。我们一起学习吧。',
          '你好！我是你的學習夥伴。我們一起學習吧。',
        ),
        language: selectedLanguage.locale,
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => error = tr(
            'A matching recording or installed offline voice is needed to hear Gabay.',
            '需要匹配的录音或已安装的离线普通话语音。',
            '需要相符的錄音或已安裝的離線普通話語音。',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String chineseNextStep(GabayContext guide) {
    final j = widget.store.journey!;
    if (j.completed.contains(guide.day.id)) {
      return tr('', '你已完成本课。可以复习资料和已保存的发现。', '你已完成本課。可以複習資料和已儲存的發現。');
    }
    if (guide.day.id != j.currentDayId) {
      return tr('', '你正在复习。本页不会改变已保存的当前关卡。', '你正在複習。本頁不會改變已儲存的目前關卡。');
    }
    if (j.pending != null) {
      return tr('', '本关结束记录已保存。返回游戏，继续前往下一关。', '本關結束紀錄已儲存。返回遊戲，繼續前往下一關。');
    }
    if (guide.day.interactions.every((i) => j.claims.contains(i.id))) {
      return tr('', '本关探索已完成。前往终点标记，保存关卡进度。', '本關探索已完成。前往終點標記，儲存關卡進度。');
    }
    return tr(
      '',
      '前往尚未完成的任务标记，靠近后按 Interact 阅读线索并作答。点击下方路线按钮，可在游戏中显示路径。',
      '前往尚未完成的任務標記，靠近後按 Interact 閱讀線索並作答。點擊下方路線按鈕，可在遊戲中顯示路徑。',
    );
  }

  Future<void> openPage(Widget page) async {
    await speech.stop();
    if (!mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) {
      final store = widget.store,
          day = store.curriculum!.day(dayId),
          guide = GabayContext(store, day),
          venue = store.curriculum!.venue(day.venueId);
      final localized = translations?.forLesson(guide, selectedLanguage);
      final translated = localized != null;
      final current = day.id == store.journey!.currentDayId;
      final gameHint =
          widget.gameplay &&
          current &&
          widget.interactionId != null &&
          !store.journey!.claims.contains(widget.interactionId) &&
          store.journey!.pending == null;
      return Theme(
        data: chinese
            ? Theme.of(context).copyWith(
                textTheme: Theme.of(
                  context,
                ).textTheme.apply(fontFamily: 'NotoSansSC'),
                primaryTextTheme: Theme.of(
                  context,
                ).primaryTextTheme.apply(fontFamily: 'NotoSansSC'),
              )
            : Theme.of(context),
        child: Builder(
          builder: (context) => Scaffold(
            backgroundColor: const Color(0xFFBFE3B4),
            appBar: AppBar(
              backgroundColor: const Color(0xFFBFE3B4),
              title: Text(
                tr(
                  'Gabay · Learning companion',
                  'Gabay · 学习伙伴',
                  'Gabay · 學習夥伴',
                ),
              ),
            ),
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1E6B2E),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ValueListenableBuilder<bool>(
                            valueListenable: speech.playing,
                            builder: (_, playing, _) =>
                                GabayCompanion(speaking: playing),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              tr(
                                'Kumusta! Tara, matuto.',
                                '你好！一起学习吧。',
                                '你好！一起學習吧。',
                              ),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: tr(
                              'Hear Gabay’s voice',
                              '听听学习伙伴的声音',
                              '聽聽學習夥伴的聲音',
                            ),
                            onPressed: loading ? null : introduce,
                            icon: const Icon(
                              Icons.volume_up_rounded,
                              color: Color(0xFFFFD454),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Grade ${store.curriculum!.gradeLevel ?? 6} · ${venue.code}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        localized?['title'] as String? ?? day.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Learning progress · ${store.journey!.completed.length}/${store.curriculum!.days.length} gameplay levels',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                LinearProgressIndicator(
                  value:
                      store.journey!.completed.length /
                      store.curriculum!.days.length,
                  color: const Color(0xFF1E6B2E),
                  backgroundColor: Colors.white,
                ),
                if (dayId != store.journey!.currentDayId)
                  TextButton.icon(
                    onPressed: () {
                      unawaited(speech.stop());
                      setState(() => dayId = store.journey!.currentDayId);
                    },
                    icon: const Icon(Icons.my_location),
                    label: const Text('Return to my current game level'),
                  ),
                const SizedBox(height: 16),
                DropdownButtonFormField<GabayLanguage>(
                  key: ValueKey(selectedLanguage),
                  initialValue: selectedLanguage,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: tr('Gabay language / 语言', '学习语言', '學習語言'),
                  ),
                  items: [
                    for (final value in GabayLanguage.values)
                      DropdownMenuItem(
                        value: value,
                        child: Text(
                          value.label,
                          style: const TextStyle(
                            fontFamilyFallback: ['NotoSansSC'],
                          ),
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) unawaited(chooseLanguage(value));
                  },
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('gabay-lesson-$dayId'),
                  initialValue: dayId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: tr(
                      'Current game level / Review another level',
                      '当前课程 / 复习其他课程',
                      '目前課程 / 複習其他課程',
                    ),
                  ),
                  items: [
                    for (final d in store.curriculum!.days)
                      DropdownMenuItem(
                        value: d.id,
                        child: Text(
                          '${store.curriculum!.venue(d.venueId).code} · ${translations?.forLesson(GabayContext(store, d), selectedLanguage)?['title'] ?? d.title}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (id) {
                    if (id != null) {
                      unawaited(speech.stop());
                      setState(() {
                        dayId = id;
                        error = null;
                      });
                    }
                  },
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in {
                      'mission': tr('What should I do?', '下一步做什么？', '下一步做什麼？'),
                      'explain': tr('Explain this lesson', '解释本课', '解釋本課'),
                      'hint': tr('Help me think', '帮我思考', '幫我思考'),
                    }.entries)
                      ChoiceChip(
                        label: Text(entry.value),
                        selected: mode == entry.key,
                        onSelected: (_) {
                          unawaited(speech.stop());
                          setState(() => mode = entry.key);
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (mode == 'mission') ...[
                  Text(
                    chinese
                        ? ((localized?['title'] as String?) ??
                              tr('', '本课任务', '本課任務'))
                        : day.objective,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Text(chinese ? chineseNextStep(guide) : guide.nextStep),
                  const SizedBox(height: 12),
                  Text(
                    '${guide.foundClues}/${(day.data['adventure']?['clues'] as List? ?? []).length} ${tr('lesson clues saved', '条线索已保存', '條線索已儲存')}',
                  ),
                  if (widget.gameplay && current)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: FilledButton.icon(
                        onPressed: () => Navigator.pop(context, 'directions'),
                        icon: const Icon(Icons.route),
                        label: Text(
                          tr(
                            'Show me the path in the game',
                            '在游戏中显示路线',
                            '在遊戲中顯示路線',
                          ),
                        ),
                      ),
                    ),
                  if (!widget.gameplay) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const ValueKey('gabay-play-lesson'),
                      onPressed: canPlayLesson(store, day)
                          ? () async {
                              await speech.stop();
                              if (context.mounted) {
                                await openLessonGame(context, store, day);
                              }
                            }
                          : null,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(
                        store.journey!.completed.contains(day.id)
                            ? 'Replay this level'
                            : 'Continue this level',
                      ),
                    ),
                    const Text(
                      'Reading the game brief keeps your saved progress. Play the level to complete its discoveries. Teacher manuscripts are in Classroom.',
                    ),
                  ],
                ],
                if (mode == 'explain') ...[
                  Text(
                    tr('Lesson evidence', '本课学习说明', '本課學習說明'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  if (chinese) ...[
                    Text(
                      translated
                          ? tr(
                              '',
                              '中文学习说明 · 教师审核待完成（不是全文翻译）',
                              '中文學習說明 · 教師審核待完成（不是全文翻譯）',
                            )
                          : tr(
                              '',
                              '本课尚无匹配的中文说明，或教师已更新资料。请查看原文。',
                              '本課尚無相符的中文說明，或教師已更新資料。請查看原文。',
                            ),
                    ),
                    const SizedBox(height: 10),
                    if (translated)
                      SelectableText(
                        localized['explanation'] as String,
                        style: const TextStyle(
                          fontFamilyFallback: ['NotoSansSC'],
                          height: 1.7,
                        ),
                      ),
                    ExpansionTile(
                      title: Text(
                        tr('Filipino source evidence', '菲律宾语原始资料', '菲律賓語原始資料'),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: SelectableText(guide.reading),
                        ),
                      ],
                    ),
                  ] else
                    SelectableText(guide.reading),
                  if (guide.data['period'] != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        guide.data['period'] as String,
                        style: const TextStyle(fontStyle: FontStyle.italic),
                      ),
                    ),
                  const SizedBox(height: 14),
                  if (!chinese)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('English learning support'),
                      subtitle: const Text(
                        'A short explanation alongside the Filipino reading',
                      ),
                      value: english,
                      onChanged: language,
                    ),
                  if (english && !chinese)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(guide.english),
                      ),
                    ),
                  const SizedBox(height: 12),
                  for (final term
                      in (chinese
                          ? []
                          : guide.data['vocabulary'] as List? ?? []))
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(term['term'] as String),
                      subtitle: Text(term['meaning'] as String),
                    ),
                  Text(
                    (chinese
                            ? (localized?['reflection'] as String?)
                            : (guide.data['reflection'] as String?)) ??
                        'Aling detalye sa binasa ang batayan ng iyong paliwanag?',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    guide.data['reviewStatus'] ==
                            'includes-teacher-published-edits'
                        ? tr(
                            'Includes your teacher’s published evidence.',
                            '包含教师发布的资料。',
                            '包含教師發布的資料。',
                          )
                        : tr(
                            'Learning draft · teacher review pending',
                            '学习草稿 · 等待教师审核',
                            '學習草稿 · 等待教師審核',
                          ),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF785327),
                    ),
                  ),
                  for (final source in guide.sources)
                    TextButton.icon(
                      onPressed: () async {
                        await speech.stop();
                        final uri = Uri.tryParse(source['url'] as String);
                        if (uri != null && uri.scheme == 'https') {
                          try {
                            final opened = await launchUrl(
                              uri,
                              mode: LaunchMode.externalApplication,
                            );
                            if (!opened) throw StateError('Cannot open');
                          } catch (_) {
                            if (mounted) {
                              setState(
                                () => error =
                                    'The source could not open. Your lesson is still available here.',
                              );
                            }
                          }
                        }
                      },
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: Text(
                        '${tr('Source', '来源', '來源')} · ${source['id'] ?? 'lesson reference'}',
                      ),
                    ),
                ],
                if (mode == 'hint') ...[
                  Text(
                    tr('Think it through', '一起想一想', '一起想一想'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    chinese
                        ? ((localized?['hint'] as String?) ??
                              tr('', '请先查看教师更新后的原文。', '請先查看教師更新後的原文。'))
                        : guide.hint,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr(
                      'This reading strategy does not use your game hint allowance.',
                      '这种阅读建议不消耗游戏提示次数。',
                      '這種閱讀建議不消耗遊戲提示次數。',
                    ),
                  ),
                  if (gameHint) ...[
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: store.hintsRemaining > 0
                          ? () => Navigator.pop(context, 'hint')
                          : null,
                      icon: const Icon(Icons.lightbulb_outline),
                      label: Text(
                        '${tr('Use a game hint', '使用游戏提示', '使用遊戲提示')} (${store.hintsRemaining}/3)',
                      ),
                    ),
                    Text(
                      tr(
                        'Game hints use the same saved allowance as the question screen; they do not award points or complete a task.',
                        '游戏提示与答题页面共用已保存的次数，不会加分或完成任务。',
                        '遊戲提示與答題頁面共用已儲存的次數，不會加分或完成任務。',
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 20),
                ValueListenableBuilder<bool>(
                  valueListenable: speech.playing,
                  builder: (context, playing, _) => Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      if (speech.supported)
                        OutlinedButton.icon(
                          onPressed: loading || (chinese && !translated)
                              ? null
                              : () => read(guide),
                          icon: const Icon(Icons.volume_up),
                          label: Text(
                            chinese
                                ? tr('', '朗读普通话', '朗讀普通話')
                                : english
                                ? 'Read English support'
                                : 'Read Filipino lesson',
                          ),
                        ),
                      if (playing || loading)
                        OutlinedButton.icon(
                          onPressed: () => speech.stop(),
                          icon: const Icon(Icons.stop_circle_outlined),
                          label: Text(tr('Stop reading', '停止朗读', '停止朗讀')),
                        ),
                    ],
                  ),
                ),
                Text(
                  speech.supported
                      ? tr(
                          'Read aloud uses a matching saved recording when available, otherwise an installed offline device voice.',
                          '优先播放匹配的离线录音，否则使用已安装的普通话语音。',
                          '優先播放相符的離線錄音，否則使用已安裝的普通話語音。',
                        )
                      : 'Read aloud is available in the Android app with an installed offline voice.',
                  style: const TextStyle(fontSize: 12),
                ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      error!,
                      style: const TextStyle(
                        color: Colors.red,
                        fontFamilyFallback: ['NotoSansSC'],
                      ),
                    ),
                  ),
                const Divider(height: 32),
                if (!widget.gameplay)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.library_books, color: forest),
                    title: Text(
                      'Browse ${store.curriculum!.days.length} gameplay levels',
                    ),
                    subtitle: const Text(
                      'Lesson readings, chapter progress and playable activities',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => openPage(LessonLibraryScreen(store: store)),
                  ),

                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.translate, color: forest),
                  title: Text(
                    tr(
                      'Filipino · English · Chinese word help',
                      '菲律宾语 / 中文词语帮助',
                      '菲律賓語 / 中文詞語幫助',
                    ),
                  ),
                  subtitle: Text(
                    tr(
                      'Word meanings, Chinese scripts and available recordings',
                      '词义、拼音和发音',
                      '詞義、拼音和發音',
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      openPage(GabayScreen(store: store, dayId: dayId)),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.menu_book, color: forest),
                  title: Text(tr('Review my discoveries', '复习我的发现', '複習我的發現')),
                  subtitle: Text(
                    tr(
                      'Open your saved Explorer journal',
                      '打开已保存的探索日记',
                      '開啟已儲存的探索日記',
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openPage(ExplorerJournalScreen(store: store)),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
