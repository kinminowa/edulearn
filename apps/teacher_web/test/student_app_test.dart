import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:teacher_web/data/student_app_repository.dart';
import 'package:teacher_web/features/student_app/student_app_page.dart';
import 'package:teacher_web/features/student_app/quest_plan_panel.dart';

class _Functions extends Fake implements FirebaseFunctions {}

class _Repository extends StudentAppRepository {
  _Repository() : super(FakeFirebaseFirestore(), _Functions(), 'teacher');
  final requests = <Map<String, dynamic>>[];
  late final Future<void> _ready = _seed();

  Future<void> _seed() async {
    await db.doc('classes/class-1').set({'name': 'Rizal', 'active': true});
    await db.doc('classes/class-1/students/student-1').set({
      'uid': 'student-auth',
      'studentNumber': 'S-001',
      'displayName': 'Ana',
      'summary': {
        'currentDayId': 'm1.a.d2',
        'completedDays': 1,
        'totalDays': 25,
        'xp': 30,
        'coins': 2,
        'collectibles': 1,
      },
    });
    await db.doc('classes/class-1/lessons/lesson-1').set({
      'title': 'Teacher PDF',
      'status': 'published',
    });
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _snapshot(String path) async* {
    await _ready;
    yield await db.collection(path).get();
  }

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> chapterGates(String classId) =>
      _snapshot('classes/$classId/chapterGates');
  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> guardianReports() =>
      _snapshot('guardianReports');
  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> classes() => _snapshot('classes');
  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> students(String classId) =>
      _snapshot('classes/$classId/students');
  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> lessons(String classId) =>
      _snapshot('classes/$classId/lessons');
  @override
  Future<Map<String, dynamic>> call(
    String name,
    Map<String, dynamic> data,
  ) async {
    requests.add({'name': name, ...data});
    if (name == 'getClassQuestPlan') {
      return {
        'catalog': jsonDecode(
          File(
            '../student_app/assets/village/grade_quests.json',
          ).readAsStringSync(),
        )['tracks'][0],
        'revision': 0,
      };
    }
    return {'lessonId': 'new-lesson'};
  }
}

void main() {
  testWidgets(
    'teacher can adapt a grade mission and publish a revision without changing grade or rewards',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _Repository();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: QuestPlanPanel(repo: repo, classId: 'class-1'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Grade 4 • Four-quarter quest plan'), findsOneWidget);
      await tester.tap(find.byType(ExpansionTile).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Adapt mission').first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'Evidence from our school lesson.',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Which answer follows our lesson?',
      );
      await tester.ensureVisible(find.text('Publish revision'));
      await tester.tap(find.text('Publish revision'));
      await tester.pumpAndSettle();
      final request = repo.requests
          .where((r) => r['name'] == 'publishClassQuestPlan')
          .single;
      expect(request['classId'], 'class-1');
      expect(request['revision'], 0);
      final edits = request['edits'] as List;
      expect(edits.length, 120);
      expect(edits.first['prompt'], 'Which answer follows our lesson?');
      expect(edits.first.containsKey('grants'), false);
      expect(request.containsKey('gradeLevel'), false);
      expect(
        find.text(
          'Revision published. Existing students keep their current quest version.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  test('game stage labels are distinct from assignment completion', () {
    expect(gameStageLabel('m1.a.d2'), 'Level 2');
    expect(gameStageLabel('m1.b.d1'), 'Level 6');
    expect(gameStageLabel(null), 'Not started');
    expect(gameStageLabel('g6.q3.a.d4'), 'Grade 6 · Quarter 3 · Mission 4');
    expect(gameStageLabel('g4.q1.c2.d1'), 'Grade 4 · Q1 · Chapter 2 · Day 1');
    expect(gameStageLabel('g5.q4.c7.d5'), 'Grade 5 · Q4 · Chapter 7 · Day 5');
    expect(gameStageLabel('pcc6.q3.c2.d4'), 'Grade 6 · Q3 · Chapter 2 · Day 4');
  });
  testWidgets(
    'teacher sees connected roster, game totals and published manuscripts',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 2200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repo = _Repository();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [studentAppRepositoryProvider.overrideWithValue(repo)],
          child: const MaterialApp(home: Scaffold(body: StudentAppPage())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rizal'), findsOneWidget);
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Level 2'), findsOneWidget);
      expect(find.text('1/25'), findsOneWidget);
      expect(find.text('Teacher PDF'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Write lesson'),
        600,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Write lesson'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.enterText(find.byType(TextFormField).at(0), 'AP lesson');
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'Published class lesson.',
      );
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(
        repo.requests.where((r) => r['name'] == 'publishTextLesson').single,
        {
          'name': 'publishTextLesson',
          'classId': 'class-1',
          'title': 'AP lesson',
          'body': 'Published class lesson.',
        },
      );
      expect(tester.takeException(), isNull);
    },
  );
}
