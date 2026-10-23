import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/explorer_journal.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  final c = Curriculum.fromJson(
    Map<String, dynamic>.from(
      (jsonDecode(
                File('assets/village/grade_quests.json').readAsStringSync(),
              )['tracks']
              as List)
          .firstWhere((t) => t['gradeLevel'] == 6),
    ),
  );
  testWidgets(
    'evidence saves atomically and restores in journal without changing lesson rewards',
    (tester) async {
      final repo = MemoryRepository(),
          store = StudentStore(MemoryRepository(), curriculum: c);
      final saved = StudentStore(repo, curriculum: c);
      final clue = c.days.first.data['adventure']['clues'][0];
      final before = saved.journey!.toJson();
      repo.fail = true;
      await expectLater(saved.collectEvidence(clue['id']), throwsStateError);
      expect(saved.explorationClues, isEmpty);
      repo.fail = false;
      await saved.collectEvidence(clue['id']);
      await saved.collectEvidence(clue['id']);
      expect(saved.journey!.toJson(), before);
      expect(saved.explorationClues.length, 1);
      await saved.chooseCharacter('gabriela');
      final restored = StudentStore(repo, curriculum: c);
      await restored.restore();
      expect(restored.explorationClues, {clue['id']});
      await expectLater(
        restored.collectEvidence(
          c.days.elementAt(1).data['adventure']['clues'][0]['id'],
        ),
        throwsStateError,
      );
      await tester.pumpWidget(
        MaterialApp(home: ExplorerJournalScreen(store: restored)),
      );
      expect(find.text(clue['body']), findsOneWidget);
      expect(find.text('1 lesson clues discovered'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(home: ExplorerJournalScreen(store: store)),
      );
      expect(find.textContaining('Find the glowing'), findsOneWidget);
    },
  );
}
