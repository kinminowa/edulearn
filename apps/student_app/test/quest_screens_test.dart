import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'dart:ui' as ui;
import 'package:edulearn/core/theme.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/home/quest_dashboard.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/journey_map.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  testWidgets('Q2 preview shows five spaced levels and the saved marker', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final data=jsonDecode(File('assets/village/grade_quests.json').readAsStringSync());
    final curriculum=Curriculum.fromJson((data['tracks'] as List).firstWhere((t)=>t['gradeLevel']==6));
    final store=StudentStore(MemoryRepository(),curriculum:curriculum);
    final sequence=curriculum.days.toList();
    for(final day in sequence.take(26)) {
      store.journey!.completed.add(day.id);
      store.journey!.claims.addAll(day.interactions.map((i)=>i.id));
    }
    store.journey!.currentDayId=sequence[26].id;
    final boundary=GlobalKey();
    await tester.runAsync(() async {
      await ui.loadFontFromList(File('C:/flutter/bin/cache/artifacts/material_fonts/roboto-regular.ttf').readAsBytesSync(),fontFamily:'Roboto');
      await ui.loadFontFromList(File('assets/fonts/Montserrat-Variable.ttf').readAsBytesSync(),fontFamily:'Montserrat');
      await ui.loadFontFromList(File('assets/fonts/Baloo-Regular.ttf').readAsBytesSync(),fontFamily:'Baloo');
      await ui.loadFontFromList(File('C:/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync(),fontFamily:'MaterialIcons');
    });
    await tester.pumpWidget(RepaintBoundary(key:boundary,child:MaterialApp(debugShowCheckedModeBanner:false,theme:eduTheme().copyWith(textTheme:eduTheme().textTheme.apply(fontFamily:'Roboto')),home:JourneyMapScreen(store:store))));
    await tester.runAsync(() async {
      await precacheImage(const AssetImage('assets/images/q2-whole-map-v002.png'),boundary.currentContext!);
      await precacheImage(AssetImage(store.character.markerAsset),boundary.currentContext!);
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Q2 · C1'),findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'Quest \d+, Venue Q2')),findsNWidgets(5));
    expect(find.textContaining('Levels 26–30'),findsOneWidget);
    expect(tester.takeException(),isNull);
    await tester.runAsync(() async {
      final image=await (boundary.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio:2);
      final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
      File('../../../EduLearn-Q2-five-level-preview.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
    expect(store.journey!.currentDayId,sequence[26].id);
  });
  testWidgets('school course keeps Next and Previous on the winding map through Q4', (tester) async {
    final data = jsonDecode(File('assets/village/grade_quests.json').readAsStringSync());
    final curriculum = Curriculum.fromJson((data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == 6));
    final store = StudentStore(MemoryRepository(), curriculum: curriculum);
    await tester.pumpWidget(MaterialApp(home: JourneyMapScreen(store: store)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Q1 · C1'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await tester.ensureVisible(find.byTooltip('Next levels'));
      await tester.tap(find.byTooltip('Next levels'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Q2 · C1'), findsOneWidget);
    final backgrounds = tester.widgetList<Image>(find.byType(Image)).map((i) => i.image).whereType<AssetImage>().map((i) => i.assetName);
    expect(backgrounds.any((s) => s.contains('q2-whole-map-v002')), isTrue);
    for (var i = 0; i < 12; i++) {
      await tester.tap(find.byTooltip('Next levels'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Q4 · C1'), findsOneWidget);
    expect(store.journey!.claims, isEmpty);
    expect(store.journey!.currentDayId, curriculum.days.first.id);
    await tester.tap(find.byTooltip('Previous levels'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Q3 · C7'), findsOneWidget);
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
          home: QuestDashboard(store: store, background: const SizedBox()),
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

