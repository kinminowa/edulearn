import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/gameplay_paths.dart';
import 'package:edulearn/features/journey/chapter_preview_map.dart';
import 'package:edulearn/features/journey/quarter_preview_art.dart';
import 'progress_test.dart' show MemoryRepository;

StudentStore createStore() {
  final data = jsonDecode(
    File('assets/village/grade_quests.json').readAsStringSync(),
  );
  final c = Curriculum.fromJson(
    (data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == 6),
  );
  return StudentStore(MemoryRepository(), curriculum: c)
    ..characterId = 'andres';
}

void main() {
  test('All 120 levels map once to repeating 5/5/7/7 path stops', () {
    final c = createStore().curriculum!;
    final seen = <String>[];
    for (var q = 1; q <= 4; q++) {
      final first = GamePathPage(c, q, 0);
      expect(first.stopCount, [5, 5, 7, 7][q - 1]);
      expect(first.all.length, [25, 25, 35, 35][q - 1]);
      expect(first.pageCount, 5);
      for (var page = 0; page < first.pageCount; page++) {
        final paths = GamePathPage(c, q, page);
        expect(paths.levels.length, first.stopCount);
        for (final day in paths.levels) {
          expect(GamePathPage.containing(c, q, day.id), page);
          expect(c.venue(day.venueId).data['quarter'], q);
          seen.add(day.id);
        }
      }
    }
    expect(seen, c.days.map((d) => d.id).toList());
    expect(seen.toSet().length, 120);
  });
  test(
    'actual completions continue within each quarter, with no reward duplication',
    () {
      final store = createStore(), c = store.curriculum!;
      var progress = store.journey!;
      final days = c.days.toList();
      for (var n = 0; n < days.length; n++) {
        final day = days[n];
        if (progress.currentDayId != day.id) progress = progress.select(day.id);
        expect(progress.unlocked(day.id), isTrue);
        for (final i in day.interactions) {
          progress = progress.answer(
            i.id,
            i.structured ? i.correctOrder : i.correctIndex,
          );
        }
        progress = progress.finish();
        final before = jsonEncode(progress.toJson());
        final next = nextQuarterGameLevel(progress);
        expect(jsonEncode(progress.toJson()), before);
        if (progress.pending != null) {
          expect(next, isNull);
          progress = progress.arrive(progress.pending!['to']!);
        } else {
          final expected =
              n + 1 < days.length &&
              c.venue(days[n + 1].venueId).data['quarter'] ==
                  c.venue(day.venueId).data['quarter'];
          expect(
            next?.id,
            expected ? days[n + 1].id : null,
            reason: 'Level ${n + 1}',
          );
          if (next != null) progress = progress.select(next.id);
        }
      }
      expect(progress.completed.length, 120);
      expect(progress.yearComplete, isTrue);
      final xp = progress.balance('xp');
      progress = progress.select(days.first.id);
      for (final i in days.first.interactions) {
        progress = progress.answer(
          i.id,
          i.structured ? i.correctOrder : i.correctIndex,
        );
      }
      expect(progress.balance('xp'), xp);
    },
  );
  testWidgets('Map stops launch game levels directly and page within a quarter', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = createStore(), c = store.curriculum!;
    String? entered;
    final before = jsonEncode(store.journey!.toJson());
    await tester.pumpWidget(
      MaterialApp(
        home: ChapterPreviewMap(
          store: store,
          opening: false,
          enable3d: false,
          onEnter: (d) => entered = d.id,
          onBack: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (var q = 1; q <= 4; q++) {
      final paths = GamePathPage(c, q, 0);
      final stops = find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key as ValueKey<String>).value.startsWith('path-stop-'),
      );
      expect(stops, findsNWidgets(paths.stopCount));
      expect(quarterPreviewPoints[q]!.length, paths.stopCount);
      if (q == 1) {
        await tester.tap(
          find.byKey(ValueKey('path-stop-${paths.levels.first.id}')),
        );
        await tester.pumpAndSettle();
        expect(entered, paths.levels.first.id);
        expect(find.byType(BottomSheet), findsNothing);
        final locked = tester.widget<OutlinedButton>(
          find.byKey(ValueKey('path-stop-${paths.levels[1].id}')),
        );
        expect(locked.onPressed, isNull);
      }
      await tester.tap(find.byTooltip('Next levels'));
      await tester.pumpAndSettle();
      final second = GamePathPage(c, q, 1);
      expect(
        find.text(
          'Levels ${second.number(second.levels.first)}–${second.number(second.levels.last)}',
        ),
        findsOneWidget,
      );
      expect(stops, findsNWidgets(paths.stopCount));
      expect(
        find.byKey(ValueKey('path-stop-${second.levels.first.id}')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      if (q < 4) {
        await tester.tap(find.byTooltip('Next quarter'));
        await tester.pumpAndSettle();
      }
    }
    expect(jsonEncode(store.journey!.toJson()), before);
  });
  testWidgets('Level 6 resumes at the first stop on the same Q1 map', (
    tester,
  ) async {
    final store = createStore(), days = createStore().curriculum!.days.toList();
    store.journey!.completed.addAll(days.take(5).map((d) => d.id));
    store.journey!.currentDayId = days[5].id;
    await tester.pumpWidget(
      MaterialApp(
        home: ChapterPreviewMap(
          store: store,
          opening: false,
          enable3d: false,
          onEnter: (_) {},
          onBack: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Levels 6–10'), findsOneWidget);
    expect(find.text('Markahan 1'), findsOneWidget);
    final first = tester.widget<OutlinedButton>(
      find.byKey(ValueKey('path-stop-${days[5].id}')),
    );
    expect(first.onPressed, isNotNull);
  });
}
