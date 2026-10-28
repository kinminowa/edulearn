// Every admin page with sample data, at phone to desktop widths, with the
// portal's own text-size control at 100% and 200% (WCAG 1.4.4).
import 'package:admin_web/data/admin_session.dart';
import 'package:admin_web/features/auth/login_screen.dart';
import 'package:admin_web/features/classes/classes_page.dart';
import 'package:admin_web/features/dashboard/dashboard_page.dart';
import 'package:admin_web/features/reports/school_reports_page.dart';
import 'package:admin_web/features/requests/requests_page.dart';
import 'package:admin_web/features/settings/settings_page.dart';
import 'package:admin_web/features/students/students_page.dart';
import 'package:admin_web/features/teachers/teachers_page.dart';
import 'package:admin_web/providers/admin_providers.dart';
import 'package:admin_web/providers/core_providers.dart';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:edulearn_core/edulearn_core.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Never signs anyone in; the test sets the session's user directly.
class _SilentAuth implements FirebaseAuth {
  @override
  Stream<User?> idTokenChanges() => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final teachers = [
  const Teacher(uid: 't1', displayName: 'Jean Magallanes', email: 'jean@school.edu.ph', subject: 'Araling Panlipunan', gradeLevels: [4, 5]),
  const Teacher(uid: 't2', displayName: 'Mark Lester Compas with a long name', email: 'mark@school.edu.ph'),
];
final classes = [
  const ClassRoom(id: 'c4', teacherId: 't1', gradeLevel: 4, section: 'Rizal', classCode: 'EDU-4RIZAL', studentCount: 32, completionRate: .72, averageScore: 84),
  const ClassRoom(id: 'c5', teacherId: 't2', gradeLevel: 5, section: 'Bonifacio', classCode: 'EDU-5BONI', studentCount: 28, completionRate: .41, averageScore: 71),
];
final students = [
  const Student(id: 's1', name: 'Andrea Santos', classId: 'c4', gradeLevel: 4, studentNumber: '2026-001', questProgress: .5, averageScore: 88, missingCount: 1),
  const Student(id: 's2', name: 'Miguel Reyes', classId: 'c5', gradeLevel: 5, studentNumber: '2026-002', questProgress: .1, averageScore: 62, missingCount: 4),
];
final requests = [
  ClassRequest(id: 'r1', teacherId: 't1', gradeLevel: 6, section: 'Mabini', subject: 'Araling Panlipunan', note: 'New section this year', createdAt: DateTime(2026, 10, 20)),
];
final stats = [
  for (var m = 6; m <= 10; m++)
    MonthlyStat(month: DateTime(2026, m), completion: .1 * m - .4, averageScore: 70.0 + m, attendance: .9, missingWork: 12 - m),
];

final pages = <String, Widget Function()>{
  'Sign in': () => const AdminLoginScreen(),
  'Dashboard': () => const AdminDashboardPage(),
  'Teachers': () => const TeachersPage(),
  'Classes': () => const AdminClassesPage(),
  'Students': () => const AdminStudentsPage(),
  'Requests': () => const RequestsPage(),
  'Reports': () => const SchoolReportsPage(period: ReportPeriod.thisQuarter),
  'Settings': () => const SettingsPage(),
};

Future<void> pumpPage(WidgetTester tester, double width, Widget page) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session = AdminSession(_SilentAuth())
    ..user = const BackendAccount(uid: 'a1', email: 'admin@school.edu.ph', displayName: 'Admin Jean');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        adminSessionProvider.overrideWithValue(session),
        teachersProvider.overrideWith((ref) => Stream.value(teachers)),
        classesProvider.overrideWith((ref) => Stream.value(classes)),
        studentsProvider.overrideWith((ref) => Stream.value(students)),
        requestsProvider.overrideWith((ref) => Stream.value(requests)),
        adminsProvider.overrideWith((ref) => Stream.value(const [AdminUser(uid: 'a1', displayName: 'Admin Jean', email: 'admin@school.edu.ph')])),
        settingsProvider.overrideWith((ref) => Stream.value(const SchoolSettings(schoolName: 'Philippine Cultural College'))),
        monthlyStatsProvider.overrideWith((ref, _) => Stream.value(stats)),
      ],
      // Pages sit inside the shell's Scaffold in the app.
      child: MaterialApp(theme: AppTheme.light(), builder: TextSize.apply, home: Scaffold(body: page)),
    ),
  );
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => TextSize.scale.value = 1);
  for (final scale in const <double>[1, 2]) {
    for (final width in const <double>[320, 390, 768, 1280, 1920]) {
      for (final entry in pages.entries) {
        testWidgets('${entry.key} fits at ${width.toInt()}px, ${(scale * 100).round()}% text', (tester) async {
          TextSize.scale.value = scale;
          await pumpPage(tester, width, entry.value());
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
