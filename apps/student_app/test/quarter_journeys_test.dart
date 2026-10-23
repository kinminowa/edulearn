import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/quarter_journeys.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  final data =
      (jsonDecode(
                File('assets/village/grade_quests.json').readAsStringSync(),
              )['tracks']
              as List)
          .firstWhere((t) => t['gradeLevel'] == 6);
  final c = Curriculum.fromJson(Map<String, dynamic>.from(data as Map));
  testWidgets(
    'quarter chooser shows the school course and locks later chapters',
    (tester) async {
      final s = StudentStore(MemoryRepository(), curriculum: c);
      await tester.pumpWidget(
        MaterialApp(home: QuarterJourneysScreen(store: s)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Grade 6 • Mga Markahan'), findsOneWidget);
      expect(find.text('0/120 araw • 24 kabanata'), findsOneWidget);
      final locked = find.widgetWithText(
        ListTile,
        'Pagsibol ng Kamalayang Nasyonalismo',
      );
      expect(tester.widget<ListTile>(locked).onTap, isNull);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'completion badge is visible only after all four quarters are complete',
    (tester) async {
      final repo = MemoryRepository()
        ..data = {
          'name': 'Learner',
          'characterId': 'rizal',
          'journey': {
            'currentDayId': c.days.last.id,
            'claims': c.interactions.map((i) => i.id).toList(),
            'completed': c.days.map((d) => d.id).toList(),
            'pending': null,
          },
        };
      final s = StudentStore(repo, curriculum: c);
      await s.restore();
      await tester.pumpWidget(
        MaterialApp(home: QuarterJourneysScreen(store: s)),
      );
      await tester.pumpAndSettle();
      expect(s.journey!.yearComplete, true);
      expect(find.text('Apat na markahan, natapos!'), findsOneWidget);
      expect(find.textContaining('AP Explorer badge'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
