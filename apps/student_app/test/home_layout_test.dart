import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/core/theme.dart';
import 'package:edulearn/core/firebase_backend.dart';
import 'package:edulearn/features/onboarding/student_session.dart';
import 'package:edulearn/features/home/home.dart';
import 'package:edulearn/features/home/home_focus_scene.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  for (final size in [
    const Size(320, 568),
    const Size(360, 640),
    const Size(390, 844),
  ]) {
    testWidgets('Connected Home preserves clear character space at $size', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final data = jsonDecode(
        File('assets/village/grade_quests.json').readAsStringSync(),
      );
      final store =
          StudentStore(
              MemoryRepository(),
              curriculum: Curriculum.fromJson(
                (data['tracks'] as List).firstWhere(
                  (t) => t['gradeLevel'] == 6,
                ),
              ),
            )
            ..name = 'DEMO6'
            ..characterId = 'andres';
      await tester.pumpWidget(
        MaterialApp(
          theme: eduTheme(),
          home: StudentSession(
            enrollment: const StudentEnrollment(
              'class',
              'student',
              'DEMO6',
              'Grade 6 Demo 6',
            ),
            signOut: () async {},
            child: HomeScreen(
              store: store,
              companion: const SizedBox.expand(
                key: ValueKey('mock-companion'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Grade 6 Demo 6'), findsNothing);
      expect(find.textContaining('Connected to your class'), findsNothing);
      expect(
        find.text('Learning progress · 0/120 gameplay levels'),
        findsOneWidget,
      );
      expect(
        tester
            .getTopLeft(
              find.textContaining('Magandang araw', findRichText: true),
            )
            .dy,
        lessThan(90),
      );
      final gabay = tester.getRect(find.text('Gabay · Learning companion'));
      final adventure = tester.getRect(find.text('Your next adventure'));
      final classroom = tester.getRect(
        find.text('Classroom · Lessons & classwork'),
      );
      expect(
        tester
            .getSize(find.byKey(const ValueKey('home-character-area')))
            .height,
        greaterThan(130),
      );
      expect(adventure.top, greaterThan(gabay.bottom));
      expect(classroom.top, greaterThan(adventure.bottom + 12));
      expect(tester.takeException(), isNull);
      // The center of the normal companion opens focus; the named Back exits.
      await tester.tap(find.byKey(const ValueKey('home-character-area')));
      await tester.pumpAndSettle();
      expect(find.byType(HomeFocusScene), findsOneWidget);
      expect(find.text('360° · Drag to rotate'), findsNothing);
      expect(find.byTooltip('Rotate character left'), findsOneWidget);
      expect(find.byTooltip('Rotate character right'), findsOneWidget);
      // A backdrop message no longer exits focus; only Back does.
      tester
          .widget<HomeFocusScene>(find.byType(HomeFocusScene))
          .onBackdropTap();
      await tester.pumpAndSettle();
      expect(find.byType(HomeFocusScene), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeFocusScene), findsNothing);
      final navigator = Navigator.of(tester.element(find.byType(HomeScreen)));
      navigator.push<void>(
        MaterialPageRoute(
          builder: (_) => const Scaffold(body: Text('Other route')),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('mock-companion'), skipOffstage: false),
        findsNothing,
      );
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('mock-companion')), findsOneWidget);
      expect(tester.takeException(), isNull);
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
