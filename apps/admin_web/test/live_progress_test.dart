import 'dart:async';
import 'package:admin_web/features/students/students_page.dart';
import 'package:admin_web/providers/admin_providers.dart';
import 'package:edulearn_core/edulearn_core.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Supabase roster retains the complete saved mobile summary', () {
    final student = studentFromSupabase({
      'id':'s', 'name':'Learner', 'class_id':'c', 'student_number':'001',
      'classes':{'grade_level':4},
      'student_progress':{'summary':{
        'currentDayId':'g4.q1.c1.d2', 'quarter':1, 'discoveries':3,
        'completedDays':1, 'totalDays':20, 'xp':55,
        'explorationClues':2, 'explorerLessons':1,
      }},
    });
    expect(student.completedDays, 1);
    expect(student.xp, 55);
    expect(student.gameSummary['currentDayId'], 'g4.q1.c1.d2');
    expect(student.gameSummary['explorationClues'], 2);
  });

  testWidgets('an open roster displays newly earned rewards without navigation', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final progress = StreamController<List<Student>>.broadcast();
    await tester.pumpWidget(ProviderScope(overrides: [
      studentsProvider.overrideWith((ref) => progress.stream),
      classesProvider.overrideWith((ref) => Stream.value(const [
        ClassRoom(id:'c', teacherId:'t', gradeLevel:4, section:'A', subject:'AP'),
      ])),
      teachersProvider.overrideWith((ref) => Stream.value(const <Teacher>[])),
    ], child: MaterialApp(theme:AppTheme.light(), home: const Scaffold(body:AdminStudentsPage()))));
    Student student(int xp, int coins, int collectibles, String day) => Student(
      id:'s', name:'Learner', classId:'c', gradeLevel:4,
      xp:xp, coins:coins, collectibles:collectibles,
      completedDays:day.endsWith('d2') ? 1 : 0, totalDays:20,
      gameSummary:{'currentDayId':day,'quarter':1,'discoveries':xp == 10 ? 1 : 3},
    );
    progress.add([student(10, 1, 0, 'g4.q1.c1.d1')]);
    await tester.pumpAndSettle();
    expect(find.textContaining('10 XP / 1 coins / 0 collectibles'), findsOneWidget);
    expect(find.textContaining('g4.q1.c1.d1'), findsOneWidget);
    progress.add([student(55, 4, 2, 'g4.q1.c1.d2')]);
    await tester.pumpAndSettle();
    expect(find.textContaining('55 XP / 4 coins / 2 collectibles'), findsOneWidget);
    expect(find.textContaining('g4.q1.c1.d2'), findsOneWidget);
    expect(find.textContaining('g4.q1.c1.d1'), findsNothing);
    expect(find.textContaining('10 XP / 1 coins / 0 collectibles'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    unawaited(progress.close());
  });
}

