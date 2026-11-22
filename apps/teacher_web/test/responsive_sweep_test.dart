// Audit 2026-11-22: every screen added since build 34, at phone to desktop widths and with
// 200% text. A layout overflow is reported by Flutter as an exception, which fails the test.
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_web/features/connected/ai_quiz_dialog.dart';
import 'package:teacher_web/features/connected/answer_review_dialog.dart';
import 'package:teacher_web/features/connected/class_insights_panel.dart';
import 'package:teacher_web/features/connected/lesson_draft_dialog.dart';
import 'package:teacher_web/features/connected/portal_live_pages.dart';

import 'ai_quiz_test.dart' show FakeApi;
import 'ai_review_test.dart' show FakeLessons, FakeReviews;
import 'class_insights_test.dart' show FakeInsights;

const widths = [320.0, 390.0, 768.0, 1024.0, 1366.0, 1440.0];

Future<void> pump(WidgetTester tester, double width, double scale, Widget child) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: MediaQuery(
      data: MediaQueryData(size: Size(width, 1800), textScaler: TextScaler.linear(scale)),
      child: Scaffold(body: child),
    ),
  ));
  await tester.pumpAndSettle();
}

Map<String, dynamic> sheet(String day) => {
      'day': day,
      'today': day,
      'savedAt': null,
      'pending': 1,
      'students': [
        {
          'id': 's1', 'name': 'Andrea Santos Dela Cruz', 'studentNumber': '2026-001', 'status': 'present', 'remark': '',
          'confirmed': false, 'source': 'quest', 'questDayId': 'pcc6.q1.c1.d1', 'activeThatDay': true,
          'week': [for (var i = 0; i < 7; i++) {'day': day, 'status': i == 6 ? 'present' : null, 'confirmed': false}],
        },
      ],
    };

void main() {
  for (final scale in const [1.0, 2.0]) {
    for (final width in widths) {
      final tag = '${width.toInt()}px, ${(scale * 100).round()}% text';

      testWidgets('AI quiz dialog setup and review fit at $tag', (tester) async {
        await pump(tester, width, scale, AiQuizDialog(classId: 'c1', api: FakeApi()));
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Paste text'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first,
            'Luzon is the largest island group and Manila is the capital city. Visayas is in the middle.');
        await tester.tap(find.text('Generate draft'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Review AI draft'), findsOneWidget);
      });

      testWidgets('Smart lesson dialog fits at $tag', (tester) async {
        await pump(tester, width, scale, LessonDraftDialog(classId: 'c1', api: FakeLessons()));
        await tester.tap(find.text('Paste text'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first,
            'Luzon is the largest island group and Manila is the capital city. Visayas is in the middle of the country.');
        await tester.tap(find.text('Draft lesson'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('Answer review queue fits at $tag', (tester) async {
        await pump(tester, width, scale,
            AnswerReviewDialog(classId: 'c1', studentNames: const {'s1': 'Ana Cruz', 's2': 'Ben Reyes'}, api: FakeReviews()));
        expect(tester.takeException(), isNull);
      });

      testWidgets('Class insights panel fits at $tag', (tester) async {
        await pump(tester, width, scale,
            SingleChildScrollView(child: ClassInsightsPanel(classId: 'c1', api: FakeInsights(), onRemedialQuiz: (_, _) {})));
        await tester.tap(find.text('Generate weekly summary'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });

      testWidgets('Attendance with a pending quest mark fits at $tag', (tester) async {
        await pump(tester, width, scale, ListView(children: [
          AttendancePage(
            className: 'Grade 6 – Rizal',
            initialDay: DateTime(2026, 11, 22),
            loadSheet: (d) async => sheet(d),
            saveSheet: (_, _) async {},
            confirmAll: (_) async => 1,
            errorText: (e) => '$e',
          ),
        ]));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
