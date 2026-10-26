import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/lesson_library.dart';
import 'package:edulearn/features/gabay/gabay_context.dart';
import 'package:edulearn/features/gabay/gabay_hub.dart';
import 'progress_test.dart' show MemoryRepository;

StudentStore course() {
  final data = jsonDecode(
    File('assets/village/grade_quests.json').readAsStringSync(),
  );
  return StudentStore(
    MemoryRepository(),
    curriculum: Curriculum.fromJson(
      (data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == 6),
    ),
  );
}

void main() {
  test('120 gameplay levels retain their existing content and saved IDs', () {
    final store = course(), c = store.curriculum!;
    expect(c.days.length, 120);
    expect(c.quarterNumbers.map((q) => c.quarterVenues(q).length), [
      5,
      5,
      7,
      7,
    ]);
    for (final day in c.days) {
      expect(GabayContext(store, day).reading, isNotEmpty, reason: day.id);
      expect(day.interactions, isNotEmpty, reason: day.id);
      expect(day.data['entry'], isNotNull);
      expect(day.data['destination'], isNotNull);
    }
    expect(canPlayLesson(store, c.days.first), isTrue);
    expect(canPlayLesson(store, c.days.last), isFalse);
  });
  testWidgets(
    'library opens actual lesson and matching Gabay without awarding progress',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = course(), day = store.curriculum!.days.first;
      final before = jsonEncode(store.journey!.toJson());
      await tester.pumpWidget(
        MaterialApp(home: LessonLibraryScreen(store: store)),
      );
      await tester.pumpAndSettle();
      expect(find.text('0/120 gameplay levels completed'), findsOneWidget);
      await tester.ensureVisible(find.byKey(ValueKey('lesson-${day.id}')));
      await tester.tap(find.byKey(ValueKey('lesson-${day.id}')));
      await tester.pumpAndSettle();
      expect(find.text(GabayContext(store, day).reading), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Gabay for this level'),
        350,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Gabay for this level'));
      await tester.pumpAndSettle();
      expect(find.byType(GabayHubScreen), findsOneWidget);
      expect(
        tester.widget<GabayHubScreen>(find.byType(GabayHubScreen)).initialDayId,
        day.id,
      );
      expect(jsonEncode(store.journey!.toJson()), before);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('lesson 120 is readable but its gameplay remains locked', (
    tester,
  ) async {
    final store = course(), day = store.curriculum!.days.last;
    await tester.pumpWidget(
      MaterialApp(
        home: LessonDetailScreen(store: store, dayId: day.id),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(day.title), findsWidgets);
    expect(find.text(GabayContext(store, day).reading), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('play-lesson')),
      350,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('play-lesson')))
          .onPressed,
      isNull,
    );
    expect(store.journey!.completed, isEmpty);
  });
}
