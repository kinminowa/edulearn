import 'dart:async';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import '../character/rizal_view.dart';
import 'gabay_audio.dart';
import 'gabay_content.dart';
import 'gabay_context.dart';
import 'gabay_speech.dart';

class GabayScreen extends StatefulWidget {
  const GabayScreen({
    super.key,
    required this.store,
    this.dayId,
    this.word,
    this.audio,
    this.companionBuilder,
  });
  final StudentStore store;
  final String? dayId, word;
  final GabayAudio? audio;
  final Widget Function(bool playing)? companionBuilder;
  @override
  State<GabayScreen> createState() => _GabayScreenState();
}

class _GabayScreenState extends State<GabayScreen> with WidgetsBindingObserver {
  late final GabayAudio audio = widget.audio ?? GabayAudio();
  final speech = GabaySpeech();
  late String dayId;
  late GabayWord word;
  bool traditional = false, englishSource = false, loading = false;
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    dayId = widget.dayId ?? widget.store.journey!.currentDayId;
    word =
        gabayWord(widget.word ?? '') ??
        wordsForLesson(widget.store.curriculum!.day(dayId)).first;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      unawaited(audio.stop());
      unawaited(speech.stop());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(audio.dispose());
    unawaited(speech.dispose());
    super.dispose();
  }

  Future<void> speakWord({required bool chinese}) async {
    await audio.stop();
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await speech.read(
        chinese ? word.chinese(traditional) : word.filipino,
        language: chinese ? (traditional ? "zh-TW" : "zh-CN") : "fil-PH",
      );
    } catch (e) {
      if (mounted) {
        setState(
          () => error =
              "An installed offline voice is needed for this language. The word and meaning remain available.",
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> listen({bool slow = false}) async {
    if (speech.playing.value) await speech.stop();
    if (word.audio == null || loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      await audio.play(word.audio!, slow: slow);
    } catch (_) {
      await audio.stop();
      if (mounted) {
        setState(() => error = 'Audio could not play. Please try again.');
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> translate() async {
    unawaited(audio.stop());
    unawaited(speech.stop());
    try {
      final opened = await launchUrl(
        googleTranslateUri(fromEnglish: englishSource),
        mode: LaunchMode.externalApplication,
      );
      if (!opened) throw StateError('No browser');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not open Google Translate. Please open the Translate app on your phone.',
            ),
          ),
        );
      }
    }
  }

  void chooseWord(GabayWord next) {
    unawaited(audio.stop());
    unawaited(speech.stop());
    setState(() {
      word = next;
      error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final day = widget.store.curriculum!.day(dayId);
    final lesson = widget.store.curriculum!.trackId == null
        ? gabayLesson(dayId)
        : null;
    final guide = GabayContext(widget.store, day);
    final words = wordsForLesson(widget.store.curriculum!.day(dayId));
    return Scaffold(
      appBar: AppBar(title: const Text('Gabay · Language buddy')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
        children: [
          const Text(
            'Learn Filipino with me',
            style: TextStyle(fontFamily: 'Baloo', fontSize: 28, color: forest),
          ),
          const Text('Filipino words, Chinese meanings, English support.'),
          const SizedBox(height: 12),
          const Text(
            'DRAFT · Translations await teacher review',
            style: TextStyle(fontSize: 11, color: Color(0xFF785327)),
          ),
          const SizedBox(height: 14),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(
                value: false,
                label: Text('简体中文', style: TextStyle(fontFamily: 'NotoSansSC')),
              ),
              ButtonSegment(
                value: true,
                label: Text('繁體中文', style: TextStyle(fontFamily: 'NotoSansSC')),
              ),
            ],
            selected: {traditional},
            onSelectionChanged: (value) =>
                setState(() => traditional = value.first),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: dayId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Quest lesson'),
            items: [
              for (final item in widget.store.curriculum!.days)
                DropdownMenuItem(
                  value: item.id,
                  child: Text(
                    '${widget.store.curriculum!.venue(item.venueId).code} · ${item.title}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) {
              if (id != null) {
                unawaited(audio.stop());
                unawaited(speech.stop());
                setState(() {
                  dayId = id;
                  word = wordsForLesson(widget.store.curriculum!.day(id)).first;
                  error = null;
                });
              }
            },
          ),
          const SizedBox(height: 14),
          Card(
            color: const Color(0xFFEAF5E6),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    day.objective,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  if (lesson != null) ...[
                    Text(
                      lesson.chinese(traditional),
                      style: const TextStyle(
                        fontFamily: 'NotoSansSC',
                        fontSize: 17,
                        height: 1.7,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(lesson.english),
                  ] else ...[
                    Text(
                      traditional
                          ? '閱讀本課的菲律賓語資料，找出證據，再解釋你的想法。詞語說明在下方。'
                          : '阅读本课的菲律宾语资料，找出证据，再解释你的想法。词语说明在下方。',
                      style: const TextStyle(fontFamily: 'NotoSansSC'),
                    ),
                    const SizedBox(height: 8),
                    Text(guide.english),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tap a word · 点选词语',
            style: TextStyle(
              fontFamily: 'NotoSansSC',
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in words)
                ChoiceChip(
                  label: Text(entry.filipino),
                  selected: word == entry,
                  onSelected: (_) => chooseWord(entry),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    word.filipino,
                    style: const TextStyle(
                      fontFamily: 'Baloo',
                      fontSize: 32,
                      color: forest,
                    ),
                  ),
                  Text(
                    word.chinese(traditional),
                    style: const TextStyle(
                      fontFamily: 'NotoSansSC',
                      fontSize: 24,
                    ),
                  ),
                  Text(
                    word.pinyin,
                    style: const TextStyle(color: Color(0xFF785327)),
                  ),
                  const SizedBox(height: 8),
                  Text(word.english),
                  const SizedBox(height: 8),
                  Text('Syllables: ${word.syllables}'),
                  const SizedBox(height: 8),
                  ListenableBuilder(
                    listenable: Listenable.merge([
                      audio.playing,
                      speech.playing,
                    ]),
                    builder: (context, _) {
                      final playing =
                          audio.playing.value || speech.playing.value;
                      return Column(
                        children: [
                          SizedBox(
                            height: 190,
                            child:
                                widget.companionBuilder?.call(playing) ??
                                CompanionView(
                                  character: widget.store.character,
                                  celebrating: playing,
                                ),
                          ),
                          Text(
                            playing
                                ? 'Listen, then try saying it!'
                                : 'Gabay is ready to help you.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          if (word.audio != null) ...[
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                FilledButton.icon(
                                  onPressed: loading ? null : () => listen(),
                                  icon: const Icon(Icons.volume_up_rounded),
                                  label: const Text('Listen'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: loading
                                      ? null
                                      : () => listen(slow: true),
                                  icon: const Icon(Icons.slow_motion_video),
                                  label: const Text('Listen slowly'),
                                ),
                                if (playing)
                                  IconButton(
                                    tooltip: 'Stop audio',
                                    onPressed: () {
                                      unawaited(audio.stop());
                                      unawaited(speech.stop());
                                    },
                                    icon: const Icon(
                                      Icons.stop_circle_outlined,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Bundled Filipino recording · plays offline',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 11),
                            ),
                          ] else
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                'Pronunciation recording to be added for this word.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          if (speech.supported) ...[
                            Wrap(
                              spacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: loading
                                      ? null
                                      : () => speakWord(chinese: false),
                                  icon: const Icon(Icons.volume_up),
                                  label: const Text('Read Filipino word'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: loading
                                      ? null
                                      : () => speakWord(chinese: true),
                                  icon: const Icon(Icons.volume_up),
                                  label: const Text(
                                    '朗读普通话',
                                    style: TextStyle(fontFamily: 'NotoSansSC'),
                                  ),
                                ),
                                if (playing)
                                  TextButton(
                                    onPressed: () {
                                      unawaited(audio.stop());
                                      unawaited(speech.stop());
                                    },
                                    child: const Text('Stop reading'),
                                  ),
                              ],
                            ),
                            const Text(
                              'Device voices · Filipino / Mandarin · offline voice must be installed',
                              style: TextStyle(fontSize: 11),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        error!,
                        style: const TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'Want to say something else?',
            style: TextStyle(fontFamily: 'Baloo', fontSize: 22),
          ),
          const Text(
            'Use Google Translate for your own words and voice. It opens outside EduLearn; no microphone recording happens in this app.',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              englishSource ? 'English → Filipino' : 'Chinese → Filipino',
            ),
            subtitle: const Text('Choose your input language'),
            value: englishSource,
            onChanged: (value) => setState(() => englishSource = value),
          ),
          OutlinedButton.icon(
            onPressed: translate,
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open Google Translate'),
          ),
          const Text(
            'In Translate, select the microphone if available. Return to EduLearn to continue your quest. Internet may be required.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Audio credits'),
                content: const SingleChildScrollView(
                  child: SelectableText(
                    '“Pilipinas” — Mlgc1998, Lingua Libre / Wikimedia Commons. CC BY-SA 4.0. Bundled MP3 is Wikimedia’s transcode, otherwise unchanged. Slower playback does not change the file.\n\nhttps://commons.wikimedia.org/wiki/File:LL-Q34057_(tgl)-Mlgc1998-Pilipinas.wav\n\nhttps://creativecommons.org/licenses/by-sa/4.0/\n\nOnly this sample word has a recording in the draft. More teacher-reviewed recordings and translations are needed.',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
            child: const Text('Audio credits & draft coverage'),
          ),
        ],
      ),
    );
  }
}
