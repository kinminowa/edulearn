import 'dart:async';
import 'package:admin_web/features/students/students_page.dart';
import 'package:admin_web/providers/admin_providers.dart';
import 'package:edulearn_core/edulearn_core.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
    Student student(int xp, int coins, int collectibles) => Student(
      id:'s', name:'Learner', classId:'c', gradeLevel:4,
      xp:xp, coins:coins, collectibles:collectibles,
    );
    progress.add([student(10, 1, 0)]);
    await tester.pumpAndSettle();
    expect(find.textContaining('10 XP / 1 coins / 0 collectibles'), findsOneWidget);
    progress.add([student(55, 4, 2)]);
    await tester.pumpAndSettle();
    expect(find.textContaining('55 XP / 4 coins / 2 collectibles'), findsOneWidget);
    expect(find.textContaining('10 XP / 1 coins / 0 collectibles'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    unawaited(progress.close());
  });
}

