import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/home/quest_dashboard.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/journey_map.dart';
import 'progress_test.dart' show MemoryRepository;
import 'quarter_map_checks.dart';

void main() {
  testWidgets(
    'Q2 map preserves saved progress and shows every path stop',
    (tester) => checkQuarterMap(tester, 2),
  );
  testWidgets('school course browses all quarters without changing progress', (
    tester,
  ) async {
    final store = quarterStore();
    addTearDown(store.dispose);
    final before = jsonEncode(store.journey!.toJson());
    await tester.pumpWidget(MaterialApp(home: JourneyMapScreen(store: store)));
    await tester.pumpAndSettle();
    for (var q = 1; q <= 4; q++) {
      expect(find.text('Markahan $q'), findsOneWidget);
      if (q < 4) {
        await tester.tap(find.byTooltip('Next quarter'));
        await tester.pumpAndSettle();
      }
    }
    await tester.tap(find.byTooltip('Previous quarter'));
    await tester.pumpAndSettle();
    expect(find.text('Markahan 3'), findsOneWidget);
    expect(jsonEncode(store.journey!.toJson()), before);
    expect(tester.takeException(), isNull);
  });
  StudentStore createStore() => StudentStore(
    MemoryRepository(),
    curriculum: Curriculum.fromJson(
      jsonDecode(File('assets/village/curriculum.json').readAsStringSync()),
    ),
  );

  testWidgets('tester can open Classroom without Firebase or a join code', (
    tester,
  ) async {
    final store = createStore();
    await tester.pumpWidget(
      MaterialApp(
        home: QuestDashboard(store: store, background: const SizedBox()),
      ),
    );
    await tester.ensureVisible(find.text('Classroom'));
    await tester.tap(find.text('Classroom'));
    await tester.pumpAndSettle();
    expect(find.text('Stream'), findsOneWidget);
    expect(find.text('Classwork'), findsOneWidget);
    expect(find.text('People'), findsOneWidget);
    expect(find.text('OFFLINE PREVIEW'), findsOneWidget);
    expect(find.text('Student join code'), findsNothing);
    expect(store.journey!.claims, isEmpty);
  });

  testWidgets(
    'dashboard keeps rewards in a sheet and Play opens existing map',
    (tester) async {
      final store = createStore();
      await tester.pumpWidget(
        MaterialApp(
          home: QuestDashboard(
            store: store,
            background: const SizedBox(key: ValueKey('dashboard-video')),
          ),
        ),
      );
      expect(find.text('Discoveries'), findsNothing);
      await tester.tap(find.text('Achievements'));
      await tester.pumpAndSettle();
      expect(find.text('Discoveries'), findsOneWidget);
      expect(find.text('Coins'), findsOneWidget);
      await tester.tap(find.byTooltip('Close achievements'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Play the Game'));
      await tester.tap(find.text('Play the Game'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('dashboard-video'), skipOffstage: false),
        findsNothing,
      );
      expect(find.text('Levels 1–6'), findsOneWidget);
      expect(store.journey!.completed, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('map pages cover all 25 quests without changing progress', (
    tester,
  ) async {
    final store = createStore();
    await tester.pumpWidget(MaterialApp(home: JourneyMapScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.text('Levels 1–6'), findsOneWidget);
    for (var page = 0; page < 4; page++) {
      final next = find.byTooltip('Next levels');
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pumpAndSettle();
    }
    expect(find.text('Levels 25–25'), findsOneWidget);
    expect(find.text('25'), findsOneWidget);
    expect(store.journey!.currentDayId, 'm1.a.d1');
    expect(store.journey!.completed, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
