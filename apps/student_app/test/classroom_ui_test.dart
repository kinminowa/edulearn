import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/core/theme.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/classroom/connected_classroom.dart';
import 'package:edulearn/features/classroom/assigned_activities.dart';
import 'package:edulearn/features/home/quest_dashboard.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  StudentStore store() => StudentStore(
    MemoryRepository(),
    curriculum: Curriculum.fromJson(
      jsonDecode(File('assets/village/curriculum.json').readAsStringSync()),
    ),
  );
  Map<String, dynamic> overview() => {
    'className': 'Grade 4 - Rizal',
    'subject': 'Araling Panlipunan',
    'teacherName': 'Ms. Reyes',
    'studentName': 'Ana Learner',
    'studentNumber': 'S-001',
    'announcements': [
      {
        'id': 'post',
        'title': 'Welcome learners',
        'body': 'Read the class material.',
        'postedAt': 1,
      },
    ],
    'materials': [
      {
        'id': 'lesson',
        'title': 'Our islands',
        'body': 'Luzon, Visayas, Mindanao',
        'postedAt': 2,
        'contentType': 'text/plain',
      },
    ],
    'items': [
      {
        'id': 'quiz',
        'title': 'Island quiz',
        'type': 'quiz',
        'status': 'Assigned',
        'description': 'Learn geography',
        'submitted': false,
        'points': 5,
        'timeLimitMinutes': 10,
      },
    ],
  };
  testWidgets(
    'connected classroom filters real work and opens details without starting a timed attempt',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: eduTheme(),
          home: ConnectedClassroom(
            store: store(),
            load: () async => overview(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Grade 4 - Rizal'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Welcome learners'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Welcome learners'), findsOneWidget);
      await tester.tap(find.text('Classwork'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Our islands');
      await tester.pumpAndSettle();
      expect(find.text('Our islands'), findsNWidgets(2));
      expect(find.text('Island quiz'), findsNothing);
      await tester.enterText(find.byType(TextField), '');
      await tester.ensureVisible(find.text('Materials'));
      await tester.tap(find.text('Materials'));
      await tester.pumpAndSettle();
      expect(find.text('Island quiz'), findsNothing);
      await tester.ensureVisible(find.text('All'));
      await tester.tap(find.text('All'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Island quiz'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityDetail), findsOneWidget);
      expect(find.text('Your work'), findsOneWidget);
      expect(find.textContaining('timer starts'), findsOneWidget);
      expect(find.byType(StudentActivityScreen), findsNothing);
      await tester.ensureVisible(find.text('Start / continue activity'));
      await tester.tap(find.text('Start / continue activity'));
      await tester.pumpAndSettle();
      expect(find.text('Start timed work?'), findsOneWidget);
      await tester.tap(find.text('Not yet'));
      await tester.pumpAndSettle();
      expect(find.byType(StudentActivityScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'people shows own enrollment and retries failed classroom loads',
    (tester) async {
      var attempts = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: ConnectedClassroom(
            store: store(),
            load: () async {
              if (attempts++ == 0) throw Exception('offline');
              return overview();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('People'));
      await tester.pumpAndSettle();
      expect(find.text('Ana Learner (you)'), findsOneWidget);
      expect(find.text('Ms. Reyes'), findsOneWidget);
      expect(find.textContaining('details are private'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('change notice and resume refresh without losing an in-flight update', (tester) async {
    final signals = StreamController<void>.broadcast();
    var current = overview();
    var loads = 0;
    Completer<Map<String, dynamic>>? pending;
    await tester.pumpWidget(MaterialApp(home: ConnectedClassroom(
      store: store(),
      updateSignals: signals.stream,
      load: () {
        loads++;
        return pending?.future ?? Future.value(current);
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('Grade 4 - Rizal'), findsOneWidget);
    pending = Completer<Map<String, dynamic>>();
    signals.add(null);
    await tester.pump();
    current = {...current, 'className': 'Grade 4 - Updated'};
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    pending.complete(overview());
    pending = null;
    await tester.pumpAndSettle();
    expect(find.text('Grade 4 - Updated'), findsOneWidget);
    expect(loads, 3, reason: 'initial, event, then queued resume read');
    await signals.close();
  });
  testWidgets('revoked classroom clears previously displayed data', (tester) async {
    var revoked = false;
    await tester.pumpWidget(MaterialApp(home: ConnectedClassroom(
      store: store(),
      load: () async {
        if (revoked) throw const BackendFailure('42501', 'Class access is inactive.');
        return overview();
      },
    )));
    await tester.pumpAndSettle();
    expect(find.text('Grade 4 - Rizal'), findsOneWidget);
    revoked = true;
    await tester.tap(find.byTooltip('Refresh classroom'));
    await tester.pumpAndSettle();
    expect(find.text('Grade 4 - Rizal'), findsNothing);
    expect(find.text('Try again'), findsOneWidget);
  });
  testWidgets(
    'dashboard avatar opens profile with actual saved name and progress',
    (tester) async {
      final learner = store();
      await learner.enter('Ana Learner');
      await tester.pumpWidget(
        MaterialApp(
          home: QuestDashboard(store: learner, background: const SizedBox()),
        ),
      );
      await tester.tap(find.byTooltip('Open profile'));
      await tester.pumpAndSettle();
      expect(find.text('My profile'), findsOneWidget);
      expect(find.text('Ana Learner'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Days completed'),
        200,
        scrollable: find
            .descendant(
              of: find.byType(ListView).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      expect(find.text('Days completed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
