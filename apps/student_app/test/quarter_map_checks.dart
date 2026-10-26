import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/journey_map.dart';
import 'package:edulearn/features/journey/gameplay_paths.dart';
import 'progress_test.dart' show MemoryRepository;

StudentStore quarterStore() {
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

Future<void> checkQuarterMap(WidgetTester tester, int quarter) async {
  final store = quarterStore();
  final c = store.curriculum!;
  addTearDown(store.dispose);
  final days = c.days.toList();
  final first = days.indexWhere(
    (d) => c.venue(d.venueId).data['quarter'] == quarter,
  );
  for (final day in days.take(first + 1)) {
    store.journey!.completed.add(day.id);
    store.journey!.claims.addAll(day.interactions.map((i) => i.id));
  }
  store.journey!.currentDayId = days[first + 1].id;
  final before = jsonEncode(store.journey!.toJson());
  await tester.pumpWidget(MaterialApp(home: JourneyMapScreen(store: store)));
  await tester.pumpAndSettle();
  expect(find.text('Markahan $quarter'), findsOneWidget);
  final paths = GamePathPage(c, quarter, 0);
  expect(
    find.text(
      'Levels ${paths.number(paths.levels.first)}–${paths.number(paths.levels.last)}',
    ),
    findsOneWidget,
  );
  for (final day in paths.levels) {
    expect(find.byKey(ValueKey('path-stop-${day.id}')), findsOneWidget);
  }
  final images = tester
      .widgetList<Image>(find.byType(Image))
      .map((i) => i.image)
      .whereType<AssetImage>();
  expect(images.any((i) => i.assetName == store.character.markerAsset), isTrue);
  expect(jsonEncode(store.journey!.toJson()), before);
  expect(tester.takeException(), isNull);
}

Future<void> checkQuarterPaging(WidgetTester tester) async {
  for (final quarter in [2, 3, 4]) {
    final store = quarterStore();
    final c = store.curriculum!;
    final venue = c.venues.firstWhere((v) => v.data['quarter'] == quarter);
    final before = jsonEncode(store.journey!.toJson());
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyMapScreen(
          key: ValueKey(quarter),
          store: store,
          venueId: venue.id,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Markahan $quarter'), findsOneWidget);
    final next = GamePathPage(c, quarter, 1);
    await tester.tap(find.byTooltip('Next levels'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Levels ${next.number(next.levels.first)}–${next.number(next.levels.last)}',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Previous levels'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(
        ValueKey('path-stop-${GamePathPage(c, quarter, 0).levels.first.id}'),
      ),
      findsOneWidget,
    );
    expect(jsonEncode(store.journey!.toJson()), before);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  }
}
