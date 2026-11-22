import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_web/features/connected/portal_live_pages.dart';
import 'package:teacher_web/features/connected/portal_pages.dart';
import 'package:teacher_web/features/connected/portal_widgets.dart';

/// Workspace rows shaped like the `teacher_workspace` RPC result.
final classes = [
  {
    'id': 'c4',
    'grade_level': 4,
    'section': 'Rizal',
    'subject': 'Araling Panlipunan',
    'class_code': 'EDU-4RIZAL',
    'status': 'active',
  },
  {
    'id': 'c5',
    'grade_level': 5,
    'section': 'Bonifacio',
    'subject': 'Araling Panlipunan',
    'class_code': 'EDU-5BONI',
    'status': 'archived',
  },
];
Map<String, dynamic> summary(int done, int xp) => {
  'completedDays': done,
  'totalDays': 120,
  'xp': xp,
  'coins': xp ~/ 5,
  'collectibles': done ~/ 4,
  'discoveries': done,
  'characterId': 'andres',
  'quarterProgress': [
    {'quarter': 1, 'completedDays': done.clamp(0, 30), 'totalDays': 30},
    {'quarter': 2, 'completedDays': (done - 30).clamp(0, 30), 'totalDays': 30},
  ],
};
final students = [
  {
    'id': 's1',
    'class_id': 'c4',
    'name': 'Andrea Santos',
    'student_number': '2026-001',
    'summary': summary(42, 1250),
    'lessonReads': 6,
  },
  {
    'id': 's2',
    'class_id': 'c4',
    'name': 'Junia Rey',
    'student_number': '2026-002',
    'summary': summary(12, 300),
    'lessonReads': 2,
  },
  {
    'id': 's3',
    'class_id': 'c4',
    'name': 'Miguel Reyes',
    'student_number': '2026-003',
    'summary': <String, dynamic>{},
    'lessonReads': 0,
  },
];
final now = DateTime.now();
final classwork = [
  {
    'id': 'w1',
    'class_id': 'c4',
    'title': 'Mga Rehiyon ng Pilipinas – Quiz with a long title for wrapping',
    'type': 'quiz',
    'status': 'published',
    'points': 20,
    'due_at': now.add(const Duration(days: 1)).toUtc().toIso8601String(),
    'created_at': '2026-10-01T00:00:00Z',
  },
  {
    'id': 'w2',
    'class_id': 'c4',
    'title': 'Anyong Lupa reflection',
    'type': 'activity',
    'status': 'published',
    'points': 10,
    'due_at': now.subtract(const Duration(days: 5)).toUtc().toIso8601String(),
    'created_at': '2026-10-02T00:00:00Z',
  },
  {
    'id': 'w3',
    'class_id': 'c4',
    'title': 'Draft boss battle',
    'type': 'boss',
    'status': 'draft',
    'points': 50,
    'due_at': null,
    'created_at': '2026-10-03T00:00:00Z',
  },
];
final submissions = [
  {
    'id': 'x1',
    'work_id': 'w1',
    'student_id': 's1',
    'score': 18,
    'max_score': 20,
    'status': 'returned',
  },
  {
    'id': 'x2',
    'work_id': 'w1',
    'student_id': 's2',
    'score': 11,
    'max_score': 20,
    'status': 'returned',
  },
  {
    'id': 'x3',
    'work_id': 'w2',
    'student_id': 's1',
    'score': null,
    'max_score': 10,
    'status': 'pending',
  },
];
final lessons = [
  {'id': 'l1', 'class_id': 'c4', 'title': 'Klima', 'status': 'published'},
];

Future<void> pumpPage(WidgetTester tester, Size size, Widget page) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: ListView(padding: const EdgeInsets.all(16), children: [page]),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final pages = <String, Widget Function()>{
    'Classes': () => ClassesPage(
      classes: classes,
      students: students,
      lessons: lessons,
      classwork: classwork,
      selectedId: 'c4',
      onOpen: (_) {},
      onRequest: () {},
      busy: false,
    ),
    'Calendar': () => CalendarPage(classwork: classwork),
    'Gradebook': () => GradebookPage(
      className: 'Grade 4 – Rizal',
      students: students,
      classwork: classwork,
      submissions: submissions,
    ),
    'Analytics': () => AnalyticsPage(
      students: students,
      classwork: classwork,
      submissions: submissions,
      onNavigate: (_) {},
    ),
    'Rewards': () => RewardsPage(students: students),
    'Reports': () => ReportsPage(
      className: 'Grade 4 – Rizal',
      students: students,
      lessons: lessons,
      classwork: classwork,
      submissions: submissions,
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
  for (final size in const [Size(1280, 900), Size(390, 844)]) {
    for (final entry in pages.entries) {
      testWidgets('${entry.key} lays out at ${size.width.toInt()}px', (
        tester,
      ) async {
        await pumpPage(tester, size, entry.value());
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('gradebook shows averages, descriptors and missing work', (
    tester,
  ) async {
    await pumpPage(tester, const Size(1280, 900), pages['Gradebook']!());
    // Andrea: 18/20 = 90% on the only scored work → Outstanding.
    expect(find.text('90%'), findsWidgets);
    expect(find.text('Outstanding'), findsOneWidget);
    // Junia: 11/20 = 55% → highlighted as below expectations.
    expect(find.text('Did not meet expectations'), findsOneWidget);
    // Drafts never appear as gradebook columns.
    expect(find.textContaining('Draft boss battle'), findsNothing);
  });

  testWidgets('settings rejects short or mismatched passwords', (tester) async {
    var saved = '';
    await pumpPage(
      tester,
      const Size(1280, 900),
      SettingsPage(
        displayName: 'Teacher Jean',
        email: null,
        onChangePassword: (p) async {
          saved = p;
          return true;
        },
        onSignOut: () {},
        busy: false,
      ),
    );
    // Only the password card's fields (the profile card has a bio field too).
    final fields = find.descendant(
      of: find.ancestor(of: find.text('Change password'), matching: find.byType(SectionCard)),
      matching: find.byType(TextField),
    );
    await tester.enterText(fields.at(0), 'short');
    await tester.tap(find.text('Save password'));
    await tester.pump();
    expect(find.text('Use at least 8 characters.'), findsOneWidget);
    await tester.enterText(fields.at(0), 'longenough1');
    await tester.enterText(fields.at(1), 'different1');
    await tester.tap(find.text('Save password'));
    await tester.pump();
    expect(find.text('The two passwords do not match.'), findsOneWidget);
    await tester.enterText(fields.at(1), 'longenough1');
    await tester.tap(find.text('Save password'));
    await tester.pumpAndSettle();
    expect(saved, 'longenough1');
  });

  test('CSV escapes commas, quotes and new lines', () {
    expect(
      csvOf([
        ['a,b', 'say "hi"', 'x\ny', 3],
      ]),
      '"a,b","say ""hi""","x\ny",3',
    );
  });

  Map<String, dynamic> sheetFor(String day) => {
    'day': day,
    'today': day,
    'savedAt': null,
    'students': [
      {
        'id': 's1',
        'name': 'Andrea Santos',
        'studentNumber': '2026-001',
        'status': 'late',
        'remark': 'Bus',
        'confirmed': true,
        'source': 'teacher',
        'activeThatDay': true,
        'week': [
          for (var i = 0; i < 5; i++) {'day': day, 'status': null},
        ],
      },
      {
        'id': 's2',
        'name': 'Junia Rey',
        'studentNumber': '2026-002',
        // Completed that day's quest: Present — pending until the teacher confirms.
        'status': 'present',
        'remark': '',
        'confirmed': false,
        'source': 'quest',
        'questDayId': 'q1-d3',
        'activeThatDay': true,
        'week': const [],
      },
      {
        'id': 's3',
        'name': 'Miguel Reyes',
        'studentNumber': '2026-003',
        'status': null,
        'remark': '',
        'activeThatDay': false,
        'week': const [],
      },
    ],
  };

  for (final size in const [Size(1280, 900), Size(390, 844)]) {
    testWidgets('Attendance lays out at ${size.width.toInt()}px', (
      tester,
    ) async {
      await pumpPage(
        tester,
        size,
        AttendancePage(
          className: 'Grade 4 – Rizal',
          initialDay: DateTime(2026, 10, 28),
          loadSheet: (d) async => sheetFor(d),
          saveSheet: (_, _) async {},
          errorText: (e) => '$e',
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Wednesday, Oct 28'), findsOneWidget);
    });
    testWidgets('Reminders lays out at ${size.width.toInt()}px', (
      tester,
    ) async {
      await pumpPage(
        tester,
        size,
        RemindersPage(
          students: students,
          classwork: classwork,
          submissions: submissions,
          loadHistory: () async => [
            {
              'id': 'r1',
              'student_id': 's2',
              'work_id': 'w1',
              'message': 'Please finish the quiz.',
              'created_at': '2026-10-27T01:00:00Z',
            },
          ],
          send: (_, _, _) async => 1,
          errorText: (e) => '$e',
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('Please finish the quiz.'), findsOneWidget);
    });
  }

  testWidgets(
    'quest marks show as pending, nothing is auto-final, and saving confirms only marked students',
    (tester) async {
      List<Map<String, dynamic>>? saved;
      await pumpPage(
        tester,
        const Size(1280, 900),
        AttendancePage(
          className: 'Grade 4 – Rizal',
          initialDay: DateTime(2026, 10, 31), // weekends are attendance days too (daily quests)
          loadSheet: (d) async => sheetFor(d),
          saveSheet: (_, records) async => saved = records,
          confirmAll: (_) async => 1,
          errorText: (e) => '$e',
        ),
      );
      expect(find.text('Saturday, Oct 31'), findsOneWidget);
      expect(find.text('1 pending confirmation'), findsOneWidget);
      expect(find.text('Confirmed'), findsOneWidget);
      expect(find.text('Present — pending confirmation · completed quest q1-d3'), findsOneWidget);
      expect(find.text('2026-003'), findsOneWidget, reason: 'Miguel did not play and stays unmarked');
      expect(find.text('Confirm all pending (1)'), findsOneWidget);
      await tester.tap(find.text('Save attendance'));
      await tester.pumpAndSettle();
      expect(saved, [
        {'studentId': 's1', 'status': 'late', 'remark': 'Bus'},
        {'studentId': 's2', 'status': 'present', 'remark': ''},
      ]);
    },
  );

  testWidgets('Confirm all pending calls the server; a live update reloads the sheet', (tester) async {
    final confirmed = <String>[];
    var loads = 0;
    Widget page(Object revision) => AttendancePage(
          className: 'Grade 4 – Rizal',
          initialDay: DateTime(2026, 10, 30),
          loadSheet: (d) async {
            loads++;
            return sheetFor(d);
          },
          saveSheet: (_, _) async {},
          confirmAll: (d) async {
            confirmed.add(d);
            return 1;
          },
          revision: revision,
          errorText: (e) => '$e',
        );
    await pumpPage(tester, const Size(1280, 900), page(1));
    await tester.tap(find.text('Confirm all pending (1)'));
    await tester.pumpAndSettle();
    expect(confirmed, ['2026-10-30']);
    final before = loads;
    await pumpPage(tester, const Size(1280, 900), page(2));
    expect(loads, greaterThan(before), reason: 'new live data reloads the sheet without a page reload');
  });

  testWidgets('each attendance remark field is named after its student', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(
      tester,
      const Size(1280, 900),
      AttendancePage(
        className: 'Grade 4 – Rizal',
        initialDay: DateTime(2026, 10, 28),
        loadSheet: (d) async => sheetFor(d),
        saveSheet: (_, _) async {},
        errorText: (e) => '$e',
      ),
    );
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));
    final names = [
      for (var i = 0; i < 3; i++) tester.getSemantics(fields.at(i)).label,
    ];
    expect(names[0], startsWith('Remark for Andrea Santos'));
    expect(names[1], startsWith('Remark for Junia Rey'));
    expect(names[2], startsWith('Remark for Miguel Reyes'));
    semantics.dispose();
  });

  testWidgets(
    'reminders need students and a message, then send to the chosen group',
    (tester) async {
      (List<String>, String, String?)? sent;
      await pumpPage(
        tester,
        const Size(1280, 1400),
        RemindersPage(
          students: students,
          classwork: classwork,
          submissions: submissions,
          loadHistory: () async => [],
          send: (ids, text, work) async {
            sent = (ids, text, work);
            return ids.length;
          },
          errorText: (e) => '$e',
        ),
      );
      await tester.tap(find.text('Send reminder'));
      await tester.pump();
      expect(find.text('Choose at least one student.'), findsOneWidget);
      // Andrea turned in both published items; Junia and Miguel did not.
      await tester.tap(find.text('Missing work (2)'));
      await tester.pump();
      await tester.enterText(
        find.byType(TextField),
        'Please open EduLearn today.',
      );
      await tester.tap(find.text('Send to 2 students'));
      await tester.pumpAndSettle();
      expect(sent!.$1.toSet(), {'s2', 's3'});
      expect(sent!.$2, 'Please open EduLearn today.');
      expect(sent!.$3, isNull);
    },
  );

  test('attendance "today" is the Asia/Manila date, weekends included', () {
    // 17:00 UTC Saturday is already 01:00 Sunday in Manila.
    expect(isoDay(manilaToday(DateTime.utc(2026, 11, 21, 17))), '2026-11-22');
    expect(isoDay(manilaToday(DateTime.utc(2026, 11, 21, 3))), '2026-11-21');
  });

  testWidgets("attendance opens on the server's Manila day and steps through weekends", (tester) async {
    final asked = <String>[];
    await pumpPage(
      tester,
      const Size(1280, 900),
      AttendancePage(
        className: 'Grade 4 – Rizal',
        loadSheet: (d) async {
          asked.add(d);
          return {...sheetFor(d), 'today': '2026-11-22'};
        },
        saveSheet: (_, _) async {},
        errorText: (e) => '$e',
      ),
    );
    expect(find.text('Sunday, Nov 22'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous day'));
    await tester.pumpAndSettle();
    expect(find.text('Saturday, Nov 21'), findsOneWidget);
    expect(asked.last, '2026-11-21');
  });
}
