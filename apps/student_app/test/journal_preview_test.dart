import 'flutter_sdk_fonts.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/theme.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/explorer_journal.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  testWidgets('capture actual journal with illustrative collected clues', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final c = Curriculum.fromJson(
      (jsonDecode(
                File('assets/village/grade_quests.json').readAsStringSync(),
              )['tracks']
              as List)
          .firstWhere((t) => t['gradeLevel'] == 6),
    );
    final store = StudentStore(MemoryRepository(), curriculum: c);
    for (final clue in c.days.first.data['adventure']['clues']) {
      await store.collectEvidence(clue['id']);
    }
    final boundary = GlobalKey();
    await tester.runAsync(() async {
      await ui.loadFontFromList(
        await flutterSdkFont('roboto-regular.ttf'),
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
        await flutterSdkFont('MaterialIcons-Regular.otf'),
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
          home: ExplorerJournalScreen(store: store),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image =
          await (boundary.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File(
        '../../../EduLearn-explorer-journal-preview.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      image.dispose();
    });
  });
}
