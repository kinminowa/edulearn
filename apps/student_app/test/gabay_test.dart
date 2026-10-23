import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/gabay/gabay_audio.dart';
import 'package:edulearn/features/gabay/gabay_content.dart';
import 'package:edulearn/features/gabay/gabay_screen.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'progress_test.dart' show MemoryRepository;

class TestAudio extends GabayAudio {
  String? asset;
  bool slow = false;
  @override
  Future<void> play(String path, {bool slow = false}) async {
    asset = path;
    this.slow = slow;
    playing.value = true;
  }

  @override
  Future<void> stop() async {
    playing.value = false;
  }
}

void main() {
  testWidgets(
    'school AP6 Gabay uses real course IDs through Q4 without legacy lookup errors',
    (tester) async {
      final data = jsonDecode(
        File('assets/village/grade_quests.json').readAsStringSync(),
      );
      final curriculum = Curriculum.fromJson(
        (data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == 6),
      );
      for (final day in curriculum.days) {
        expect(gabayLesson(day.id), isNotNull, reason: day.id);
        expect(wordsForDay(day.id), isNotEmpty, reason: day.id);
      }
      final store = StudentStore(MemoryRepository(), curriculum: curriculum);
      await tester.pumpWidget(
        MaterialApp(
          home: GabayScreen(
            store: store,
            dayId: curriculum.days.last.id,
            audio: TestAudio(),
            companionBuilder: (_) => const SizedBox(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.textContaining('阅读本课'), findsOneWidget);
      await tester.tap(find.text('繁體中文'));
      await tester.pumpAndSettle();
      expect(find.textContaining('閱讀本課'), findsOneWidget);
      expect(store.journey!.claims, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
  StudentStore createStore() => StudentStore(
    MemoryRepository(),
    curriculum: Curriculum.fromJson(
      jsonDecode(File('assets/village/curriculum.json').readAsStringSync()),
    ),
  );
  test(
    'draft translations cover playable lesson IDs and only real bundled audio is exposed',
    () {
      final store = createStore();
      final playable = store.curriculum!.venues
          .where((v) => v.playable)
          .expand((v) => v.days)
          .map((d) => d.id);
      expect(gabayLessons.map((l) => l.id), orderedEquals(playable));
      for (final lesson in gabayLessons) {
        expect(wordsForDay(lesson.id).length, lesson.words.length);
        expect(lesson.simplified, isNotEmpty);
        expect(lesson.traditional, isNotEmpty);
      }
      final audio = File(
        'assets/${gabayWords.firstWhere((w) => w.audio != null).audio}',
      ).readAsBytesSync();
      expect(audio.length, greaterThan(1000));
      expect(gabayWords.where((w) => w.audio != null).length, 1);
      final url = googleTranslateUri();
      expect(url.host, 'translate.google.com');
      expect(url.queryParameters, {
        'sl': 'zh-CN',
        'tl': 'tl',
        'op': 'translate',
      });
      expect(googleTranslateUri(fromEnglish: true).queryParameters['sl'], 'en');
    },
  );
  testWidgets(
    'Gabay switches Chinese scripts, plays bundled audio and leaves progression unchanged',
    (tester) async {
      final store = createStore(), audio = TestAudio();
      final initialDay = store.journey!.currentDayId;
      await tester.pumpWidget(
        MaterialApp(
          home: GabayScreen(
            store: store,
            audio: audio,
            companionBuilder: (playing) =>
                Text(playing ? 'Animated companion' : 'Steady companion'),
          ),
        ),
      );
      await tester.tap(find.text('繁體中文'));
      await tester.pumpAndSettle();
      expect(find.text('認識陸地和水是菲律賓環境的一部分。'), findsOneWidget);
      await tester.ensureVisible(find.text('Listen slowly'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Listen slowly'));
      await tester.pumpAndSettle();
      expect(audio.asset, 'audio/gabay/pilipinas.mp3');
      expect(audio.slow, isTrue);
      expect(find.text('Animated companion'), findsOneWidget);
      await tester.tap(find.byTooltip('Stop audio'));
      await tester.pumpAndSettle();
      expect(find.text('Steady companion'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('lupa'), -200);
      await tester.pumpAndSettle();
      await tester.tap(find.text('lupa'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('Pronunciation recording to be added for this word.'),
      );
      expect(
        find.text('Pronunciation recording to be added for this word.'),
        findsOneWidget,
      );
      expect(find.text('Listen'), findsNothing);
      expect(store.journey!.currentDayId, initialDay);
      expect(store.journey!.claims, isEmpty);
      expect(store.journey!.completed, isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
