import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/core/theme.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/gabay/gabay_context.dart';
import 'package:edulearn/features/gabay/gabay_content.dart';
import 'package:edulearn/features/gabay/gabay_hub.dart';
import 'package:edulearn/features/gabay/gabay_speech.dart';
import 'package:edulearn/features/gabay/gabay_language.dart';
import 'progress_test.dart' show MemoryRepository;

class TestSpeech extends GabaySpeech {
  String? text;
  String? locale;
  bool english = false;
  int stops = 0;
  @override
  bool get supported => true;
  @override
  Future<void> read(
    String value, {
    bool english = false,
    bool slow = false,
    String? language,
  }) async {
    text = value;
    locale = language;
    this.english = english;
    playing.value = true;
  }

  @override
  Future<void> stop() async {
    stops++;
    playing.value = false;
  }

  @override
  Future<void> dispose() async {
    await stop();
    playing.dispose();
  }
}

void main() {
  final tracks =
      jsonDecode(
            File('assets/village/grade_quests.json').readAsStringSync(),
          )['tracks']
          as List;
  Curriculum curriculum(int grade) => Curriculum.fromJson(
    Map<String, dynamic>.from(
      tracks.firstWhere((t) => t['gradeLevel'] == grade),
    ),
  );
  setUpAll(() async {
    await GabayTranslations.load();
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'all 160 Chinese explanations match actual evidence and reject teacher changes',
    (tester) async {
      final translations = await GabayTranslations.load();
      expect(translations.records.length, 160);
      for (final grade in [4, 5, 6]) {
        final c = curriculum(grade);
        final store = StudentStore(MemoryRepository(), curriculum: c);
        for (final day in c.days) {
          final guide = GabayContext(store, day);
          for (final language in [
            GabayLanguage.simplified,
            GabayLanguage.traditional,
          ]) {
            final localized = translations.forLesson(guide, language);
            expect(localized, isNotNull, reason: day.id);
            expect(localized!['explanation'], isNotEmpty);
          }
          day.interactions.first.data['context'] = 'Teacher updated evidence';
          expect(
            translations.forLesson(guide, GabayLanguage.simplified),
            isNull,
          );
        }
      }
    },
  );
  testWidgets(
    'Mandarin selection reads matching text, persists and keeps progress',
    (tester) async {
      SharedPreferences.setMockInitialValues({'gabay_language': 'zh-Hans'});
      final c = curriculum(6),
          store = StudentStore(MemoryRepository(), curriculum: c),
          speech = TestSpeech();
      final before = store.journey!.toJson();
      await tester.pumpWidget(
        MaterialApp(
          home: GabayHubScreen(store: store, speech: speech),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('你好！一起学习吧。'), findsOneWidget);
      await tester.tap(find.byTooltip('听听学习伙伴的声音'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(speech.text, '你好！我是你的学习伙伴。我们一起学习吧。');
      expect(speech.locale, 'zh-CN');
      await speech.stop();
      await tester.pumpAndSettle();
      await tester.tap(find.text('解释本课'));
      await tester.pumpAndSettle();
      expect(find.textContaining('先查看图例'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('朗读普通话'),
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('朗读普通话'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(speech.locale, 'zh-CN');
      expect(speech.text, contains('地图与符号'));
      expect(speech.playing.value, isTrue);
      expect(store.journey!.toJson(), before);
      await tester.ensureVisible(find.text('停止朗读'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('停止朗读'));
      await tester.pumpAndSettle();
      expect(speech.playing.value, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'all grades use their real evidence; Grade 5 never falls into territory translations',
    () {
      for (final grade in [4, 5, 6]) {
        final c = curriculum(grade),
            store = StudentStore(MemoryRepository(), curriculum: c);
        for (final day in c.days) {
          final g = GabayContext(store, day);
          expect(g.reading, contains(day.interactions.first.data['context']));
          expect(wordsForLesson(day), isNotEmpty);
        }
      }
      expect(gabayLesson('g5.q1.a.d1'), isNull);
    },
  );
  test(
    'direct teacher changes override generic Gabay reading and coaching',
    () {
      final c = curriculum(6),
          store = StudentStore(MemoryRepository(), curriculum: c),
          day = c.days.first;
      day.interactions.first.data['context'] =
          'Custom teacher evidence about a classroom source.';
      final g = GabayContext(store, day);
      expect(g.reading, contains('Custom teacher evidence'));
      expect(g.english, isNot(contains('map legend')));
      expect(g.hint, contains('guro'));
    },
  );
  testWidgets(
    'Home-style Gabay reads actual lesson, stops voice on exit and preserves progress',
    (tester) async {
      final c = curriculum(6),
          store = StudentStore(MemoryRepository(), curriculum: c),
          speech = TestSpeech();
      final before = store.journey!.toJson();
      await tester.pumpWidget(
        MaterialApp(
          home: GabayHubScreen(store: store, speech: speech),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(c.days.first.title), findsOneWidget);
      await tester.tap(find.text('Explain this lesson'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(GabayContext(store, c.days.first).reading),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text(GabayContext(store, c.days.first).reading),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Read Filipino lesson'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read Filipino lesson'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        speech.text,
        contains(c.days.first.interactions.first.data['context']),
      );
      expect(speech.english, isFalse);
      expect(store.journey!.toJson(), before);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(speech.stops, greaterThan(0));
    },
  );
  testWidgets(
    'Gameplay Gabay returns direction and paid hint requests without awarding progress',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final c = curriculum(6),
          store = StudentStore(MemoryRepository(), curriculum: c),
          id = c.days.first.interactions.first.id;
      String? request;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  request = await Navigator.push<String>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => GabayHubScreen(
                        store: store,
                        gameplay: true,
                        interactionId: id,
                        speech: TestSpeech(),
                      ),
                    ),
                  );
                },
                child: const Text('Open Gabay'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Gabay'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Show me the path in the game'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show me the path in the game'));
      await tester.pumpAndSettle();
      expect(request, 'directions');
      await tester.tap(find.text('Open Gabay'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Help me think'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Use a game hint (3/3)'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use a game hint (3/3)'));
      await tester.pumpAndSettle();
      expect(request, 'hint');
      expect(store.hintsRemaining, 3);
      expect(store.journey!.claims, isEmpty);
      await store.useHint(id);
      expect(store.hintsRemaining, 2);
      expect(store.journey!.claims, isEmpty);
    },
  );
  testWidgets('capture actual Gabay hub with sample progress', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      await ui.loadFontFromList(
        File('assets/fonts/Montserrat-Variable.ttf').readAsBytesSync(),
        fontFamily: 'Montserrat',
      );
      await ui.loadFontFromList(
        File('assets/fonts/Baloo-Regular.ttf').readAsBytesSync(),
        fontFamily: 'Baloo',
      );
      await ui.loadFontFromList(
        File('assets/fonts/NotoSansSC-Variable.ttf').readAsBytesSync(),
        fontFamily: 'NotoSansSC',
      );
      await ui.loadFontFromList(
        File(
          'C:/flutter/bin/cache/artifacts/material_fonts/roboto-regular.ttf',
        ).readAsBytesSync(),
        fontFamily: 'Roboto',
      );
      await ui.loadFontFromList(
        File(
          'C:/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytesSync(),
        fontFamily: 'MaterialIcons',
      );
    });
    final c = curriculum(6),
        store = StudentStore(MemoryRepository(), curriculum: c),
        key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: eduTheme().copyWith(
            textTheme: eduTheme().textTheme.apply(fontFamily: 'Roboto'),
          ),
          home: GabayHubScreen(
            store: store,
            gameplay: true,
            speech: TestSpeech(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image =
          await (key.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '../../../EduLearn-integrated-Gabay-preview.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await tester.tap(find.text('Filipino').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('中文（简体）').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('解释本课'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -320));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image =
          await (key.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '../../../EduLearn-Mandarin-Gabay-preview.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  });
}
