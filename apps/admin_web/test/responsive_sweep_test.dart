// Audit 2026-11-22: admin screens added since build 34, from phone to desktop and with 200%
// text. A layout overflow is reported by Flutter as an exception, which fails the test.
import 'package:admin_web/features/reports/automated_reports_panel.dart';
import 'package:admin_web/features/teachers/teacher_csv_dialog.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'automation_test.dart' show FakeReports;

Future<void> pump(WidgetTester tester, double width, double scale, Widget child) async {
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      theme: AppTheme.light(),
      home: MediaQuery(
        data: MediaQueryData(size: Size(width, 2400), textScaler: TextScaler.linear(scale)),
        child: Scaffold(body: child),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  for (final scale in const [1.0, 2.0]) {
    for (final width in const [320.0, 390.0, 768.0, 1024.0, 1366.0, 1440.0]) {
      final tag = '${width.toInt()}px, ${(scale * 100).round()}% text';
      testWidgets('School reports fit at $tag', (tester) async {
        await pump(tester, width, scale, SingleChildScrollView(child: AutomatedReportsPanel(api: FakeReports(), open: (_) async {})));
        expect(tester.takeException(), isNull);
      });
      testWidgets('Teacher CSV import fits at $tag', (tester) async {
        await pump(tester, width, scale, TeacherCsvDialog(existingEmails: const {}, create: (n, e) async => (emailed: true, message: null)));
        await tester.enterText(find.byType(TextField), 'name,email\nRosa Dizon Santos,rosa.dizon.santos@school.edu.ph\nBad,not-an-email');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
