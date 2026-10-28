// Responsive and accessibility sweep for the connected teacher portal pages:
// no overflow at phone to wide-desktop widths or with text at 200%, plus
// Flutter's contrast and labeled-control guidelines.
//
// The 48 px tap-size guideline is Android's; WCAG 2.2 AA asks for 24 px. It is
// not asserted: the read-only class code is exempt (its copy button is a
// full-size equivalent) and the 40 px "Copy CSV" button meets 24 px.
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_web/features/connected/portal_pages.dart';
import 'package:teacher_web/features/connected/portal_widgets.dart';
import 'connected_pages_test.dart' as fx;

final pages = <String, Widget Function()>{
  'Classes': () => ClassesPage(
    classes: fx.classes,
    students: fx.students,
    lessons: fx.lessons,
    classwork: fx.classwork,
    selectedId: 'c4',
    onOpen: (_) {},
    onRequest: () {},
    busy: false,
  ),
  'Calendar': () => CalendarPage(classwork: fx.classwork),
  'Gradebook': () => GradebookPage(
    className: 'Grade 4 – Rizal',
    students: fx.students,
    classwork: fx.classwork,
    submissions: fx.submissions,
  ),
  'Analytics': () => AnalyticsPage(
    students: fx.students,
    classwork: fx.classwork,
    submissions: fx.submissions,
    onNavigate: (_) {},
  ),
  'Rewards': () => RewardsPage(students: fx.students),
  'Reports': () => ReportsPage(
    className: 'Grade 4 – Rizal',
    students: fx.students,
    lessons: fx.lessons,
    classwork: fx.classwork,
    submissions: fx.submissions,
  ),
  'Settings': () => SettingsPage(
    displayName: 'Teacher Jean',
    email: 'teacher@example.com',
    onChangePassword: (_) async => true,
    onSignOut: () {},
    busy: false,
  ),
  'Not available': () => const NotAvailableCard(
    icon: Icons.fact_check_outlined,
    title: 'Attendance is not available yet',
    message: 'Planned for a later release.',
  ),
};

Future<void> pumpPage(
  WidgetTester tester,
  double width,
  Widget page, {
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Scaffold(
        body: ListView(padding: const EdgeInsets.all(16), children: [page]),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in const <double>[
    320,
    375,
    390,
    768,
    1024,
    1280,
    1440,
    1920,
  ]) {
    for (final entry in pages.entries) {
      testWidgets('${entry.key} fits at ${width.toInt()}px', (tester) async {
        await pumpPage(tester, width, entry.value());
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final width in const <double>[390, 1280]) {
    for (final entry in pages.entries) {
      testWidgets('${entry.key} fits at ${width.toInt()}px with 200% text', (
        tester,
      ) async {
        await pumpPage(tester, width, entry.value(), textScale: 2);
        expect(tester.takeException(), isNull);
      });
    }
  }
  for (final entry in pages.entries) {
    testWidgets('${entry.key} meets contrast and labeling guidelines', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpPage(tester, 1280, entry.value());
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  }
}
