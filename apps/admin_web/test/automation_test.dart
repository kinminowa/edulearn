import 'dart:convert';
import 'dart:typed_data';

import 'package:admin_web/features/reports/automated_reports_panel.dart';
import 'package:admin_web/features/teachers/teacher_csv.dart';
import 'package:admin_web/features/teachers/teacher_csv_dialog.dart';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeReports implements SchoolReportsApi {
  FakeReports({this.fail = false, this.empty = false});
  bool fail, empty;
  var generated = 0;
  final stored = <String, Uint8List>{};
  @override
  Future<List<Map<String, dynamic>>> latest() async => fail
      ? throw Exception('offline')
      : empty
          ? []
          : [
        for (final (kind, cols, rows) in [
          ('top_performers', ['Rank', 'Learner', 'Class', 'Game XP'], [
            [1, 'Ana Cruz', '6 – A', 320],
            [2, 'Ben Reyes', '6 – A', 90],
          ]),
          ('weekly_activity', ['Class', 'Teacher', 'Learners'], [
            ['6 – A', 'Rosa Dizon', 3],
          ]),
          ('inactive_users', ['Type', 'Name', 'Class / email', 'Last activity'], [
            ['Learner', 'Cara Reyes', '6 – A', 'Never'],
          ]),
        ])
          {
            'kind': kind, 'period_start': '2026-11-15', 'period_end': '2026-11-21', 'generated_by': 'schedule',
            'data': {'columns': cols, 'rows': rows},
          },
        {'kind': 'weekly_activity', 'period_start': '2026-11-08', 'period_end': '2026-11-14', 'generated_by': 'schedule',
          'data': {'columns': ['Old'], 'rows': []}},
            ];
  @override
  Future<void> generateNow() async => generated++;
  @override
  Future<String> store(Uint8List bytes, String fileName, String contentType) async {
    stored[fileName] = bytes;
    return 'https://example.invalid/$fileName';
  }
}

void main() {
  test('teacher CSV: header optional, invalid, duplicate and existing rows are flagged', () {
    final rows = parseTeacherCsv(
      'Full Name,Email Address\n'
      'Rosa Dizon,ROSA@school.edu.ph\n'
      '"Santos, Ana",ana@school.edu.ph\n'
      'No Email,\n'
      'Rosa Again,rosa@school.edu.ph\n'
      'Old Teacher,old@school.edu.ph\n'
      ',nameless@school.edu.ph\n',
      existingEmails: {'OLD@school.edu.ph'},
    );
    expect([for (final r in rows) r.problem], [
      null, null, 'Invalid email', 'Duplicate in this file', 'Already a teacher — skipped', 'Missing name',
    ]);
    expect(rows[0].email, 'rosa@school.edu.ph');
    expect(rows[1].name, 'Santos, Ana');
    expect(parseTeacherCsv('Juan Cruz,juan@school.edu.ph').single.ok, isTrue, reason: 'no header row');
  });

  testWidgets('teacher CSV import creates valid rows, reports failures and retries only those', (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final calls = <String>[];
    var failOnce = true;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: TeacherCsvDialog(
            existingEmails: const {'old@school.edu.ph'},
            create: (name, email) async {
              calls.add(email);
              if (email.startsWith('ana') && failOnce) {
                failOnce = false;
                throw Exception('Network error');
              }
              return (emailed: true, message: null);
            },
          ),
        ),
      ),
    ));
    await tester.enterText(find.byType(TextField), 'name,email\nRosa Dizon,rosa@school.edu.ph\nAna Santos,ana@school.edu.ph\nOld,old@school.edu.ph');
    await tester.pumpAndSettle();
    expect(find.text('2 ready · 1 need attention'), findsOneWidget);
    await tester.tap(find.text('Create 2 teacher accounts'));
    await tester.pumpAndSettle();
    expect(calls, ['rosa@school.edu.ph', 'ana@school.edu.ph']);
    expect(find.text('Network error'), findsOneWidget);
    await tester.tap(find.text('Retry 1 failed'));
    await tester.pumpAndSettle();
    expect(calls, ['rosa@school.edu.ph', 'ana@school.edu.ph', 'ana@school.edu.ph'], reason: 'created rows are not repeated');
    expect(find.text('Created · password link emailed'), findsNWidgets(2));
  });

  testWidgets('automated reports: newest week shown; Excel and PDF downloads are real files', (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = FakeReports();
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: AutomatedReportsPanel(api: api, open: (u) async => opened.add(u)))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Week: Nov 15, 2026 – Nov 21, 2026'), findsOneWidget);
    expect(find.text('Built automatically'), findsOneWidget);
    expect(find.text('Weekly activity'), findsOneWidget);
    expect(find.text('Ana Cruz'), findsOneWidget);
    expect(find.text('Old'), findsNothing, reason: 'only the newest week');

    await tester.tap(find.text('Download Excel'));
    await tester.pumpAndSettle();
    final xlsx = api.stored.entries.single;
    expect(xlsx.key, endsWith('.xlsx'));
    final zip = ZipDecoder().decodeBytes(xlsx.value);
    String file(String name) => utf8.decode(zip.findFile(name)!.content as List<int>);
    expect(file('xl/workbook.xml'), allOf(contains('Weekly activity'), contains('Top performers'), contains('Inactive users')));
    final top = file('xl/worksheets/sheet2.xml');
    expect(top, contains('Ana Cruz'));
    expect(top, contains('<v>320</v>'), reason: 'numbers stay numbers');

    await tester.tap(find.text('Download PDF'));
    await tester.pumpAndSettle();
    final pdf = api.stored.entries.firstWhere((e) => e.key.endsWith('.pdf')).value;
    expect(ascii.decode(pdf.sublist(0, 5)), '%PDF-');
    expect(opened.length, 2);

    await tester.tap(find.text('Build reports now'));
    await tester.pumpAndSettle();
    expect(api.generated, 1);
  });

  testWidgets('reports: error state retries; empty state explains the Monday schedule', (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = FakeReports(fail: true);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: AutomatedReportsPanel(api: api)))));
    await tester.pumpAndSettle();
    expect(find.textContaining('could not be loaded'), findsOneWidget);
    api
      ..fail = false
      ..empty = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No reports yet'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Download Excel')).onPressed, isNull,
        reason: 'nothing to download yet');
  });

  testWidgets('reports fit a phone screen as cards, without overflow', (tester) async {
    tester.view.physicalSize = const Size(360, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: AutomatedReportsPanel(api: FakeReports())))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(DataTable), findsNothing);
    expect(find.text('Ana Cruz'), findsOneWidget);
  });

  test('download links ask Storage for an attachment with the file name', () {
    expect(downloadLink('https://x.supabase.co/storage/v1/object/sign/school-reports/a/b.pdf?token=abc', 'week.pdf'),
        'https://x.supabase.co/storage/v1/object/sign/school-reports/a/b.pdf?token=abc&download=week.pdf');
  });
}
