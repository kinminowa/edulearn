import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/rendering.dart';
import 'dart:ui' as ui;
import 'package:edulearn/core/theme.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/journey_map.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  testWidgets('Q3 preview shows five spaced levels and the saved marker', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final data = jsonDecode(
      File('assets/village/grade_quests.json').readAsStringSync(),
    );
    final curriculum = Curriculum.fromJson(
      (data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == 6),
    );
    final store = StudentStore(MemoryRepository(), curriculum: curriculum);
    final sequence = curriculum.days.toList();
    for (final day in sequence.take(51)) {
      store.journey!.completed.add(day.id);
      store.journey!.claims.addAll(day.interactions.map((i) => i.id));
    }
    store.journey!.currentDayId = sequence[51].id;
    final boundary = GlobalKey();
    await tester.runAsync(() async {
      await ui.loadFontFromList(
        File(
          'C:/flutter/bin/cache/artifacts/material_fonts/roboto-regular.ttf',
        ).readAsBytesSync(),
        fontFamily: 'Roboto',
      );
      await ui.loadFontFromList(
        File('assets/fonts/Montserrat-Variable.ttf').readAsBytesSync(),
        fontFamily: 'Montserrat',
      );
      await ui.loadFontFromList(
        File('assets/fonts/Baloo-Regular.ttf').readAsBytesSync(),
        fontFamily: 'Baloo',
      );
      await ui.loadFontFromList(
        File(
          'C:/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytesSync(),
        fontFamily: 'MaterialIcons',
      );
    });
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: eduTheme().copyWith(
            textTheme: eduTheme().textTheme.apply(fontFamily: 'Roboto'),
          ),
          home: JourneyMapScreen(store: store),
        ),
      ),
    );
    await tester.runAsync(() async {
      await precacheImage(
        const AssetImage('assets/images/q3-themepark-whole-map-v001.png'),
        boundary.currentContext!,
      );
      await precacheImage(
        AssetImage(store.character.markerAsset),
        boundary.currentContext!,
      );
    });
    await tester.pumpAndSettle();
    expect(find.textContaining('Q3 · C1'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'Quest \d+, Venue Q3')),
      findsNWidgets(5),
    );
    expect(find.textContaining('Levels 51–55'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.runAsync(() async {
      final image =
          await (boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '../../../EduLearn-Q3-five-level-preview.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
    expect(store.journey!.currentDayId, sequence[51].id);
  });

  testWidgets(
    'quarter entry supports five-level Next and Previous without changing saved progress',
    (tester) async {
      final data = jsonDecode(
        File('assets/village/grade_quests.json').readAsStringSync(),
      );
      final curriculum = Curriculum.fromJson(
        (data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == 6),
      );
      for (final quarter in [2, 3, 4]) {
        final venue = curriculum.venues.firstWhere(
          (v) => v.data['quarter'] == quarter,
        );
        final store = StudentStore(MemoryRepository(), curriculum: curriculum);
        final before = store.journey!.toJson();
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
        expect(find.textContaining('Q$quarter · C1'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(r'Quest \d+, Venue Q')),
          findsNWidgets(5),
        );
        await tester.ensureVisible(find.byTooltip('Next levels'));
        await tester.tap(find.byTooltip('Next levels'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Q$quarter · C2'), findsOneWidget);
        expect(
          find.text(
            'Levels ${quarter == 2
                ? 31
                : quarter == 3
                ? 56
                : 91}–${quarter == 2
                ? 35
                : quarter == 3
                ? 60
                : 95}',
          ),
          findsOneWidget,
        );
        await tester.ensureVisible(find.byTooltip('Previous levels'));
        await tester.tap(find.byTooltip('Previous levels'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Q$quarter · C1'), findsOneWidget);
        expect(store.journey!.toJson(), before);
      }
    },
  );
}
