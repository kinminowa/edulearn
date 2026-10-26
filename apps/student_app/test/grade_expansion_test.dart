import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/home/characters.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/journey_progress.dart';
import 'package:edulearn/features/journey/gameplay_paths.dart';
import 'package:edulearn/features/journey/chapter_preview_map.dart';
import 'package:edulearn/features/journey/journey_map.dart';
import 'progress_test.dart' show MemoryRepository;

Map<String, dynamic> gradeData(int grade) => Map<String, dynamic>.from(
  (jsonDecode(
            File('assets/village/grade_quests.json').readAsStringSync(),
          )['tracks']
          as List)
      .firstWhere((t) => t['gradeLevel'] == grade),
);

void main() {
  for (final grade in [4, 5]) {
    testWidgets('Grade $grade uses the same journey map component as Grade 6', (
      tester,
    ) async {
      final store = StudentStore(
        MemoryRepository(),
        curriculum: Curriculum.fromJson(gradeData(grade)),
      );
      await tester.pumpWidget(
        MaterialApp(home: JourneyMapScreen(store: store)),
      );
      await tester.pump();
      expect(find.byType(ChapterPreviewMap), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    });
    test(
      'Grade $grade: all 120 levels appear exactly once in the shared quarter paths',
      () {
        final c = Curriculum.fromJson(gradeData(grade)), seen = <String>[];
        expect(c.gradeLevel, grade);
        for (final q in [1, 2, 3, 4]) {
          final first = GamePathPage(c, q, 0);
          expect(first.all.length, [25, 25, 35, 35][q - 1]);
          for (var page = 0; page < first.pageCount; page++) {
            for (final day in GamePathPage(c, q, page).levels) {
              expect(day.data['gradeLevel'], grade);
              expect(GamePathPage.containing(c, q, day.id), page);
              seen.add(day.id);
            }
          }
        }
        expect(seen, c.days.map((d) => d.id).toList());
        expect(seen.toSet().length, 120);
      },
    );
    test(
      'Grade $grade: all characters save and restore without changing the grade catalog',
      () async {
        for (final character in HomeCharacter.all) {
          final repo = MemoryRepository(),
              c = Curriculum.fromJson(gradeData(grade));
          final store = StudentStore(repo, curriculum: c);
          await store.chooseCharacter(character.id);
          final restored = StudentStore(repo, curriculum: c);
          await restored.restore();
          expect(restored.characterId, character.id);
          expect(
            restored.character.gameplayModelUrl,
            contains('/${character.id}'),
          );
          expect(restored.curriculum!.gradeLevel, grade);
          expect(restored.journey!.currentDayId, c.days.first.id);
        }
      },
    );
    test(
      'Grade $grade: validated starter credit survives restore and cannot bypass new prerequisites',
      () {
        final data = gradeData(grade),
            venues = data['markahan']['venues'] as List;
        final oldDays = venues
            .where((v) => v['chapter'] == 1)
            .expand((v) => v['days'] as List)
            .toList();
        final done = oldDays.map((d) => d['id'] as String).toList();
        final claims = oldDays
            .expand((d) => d['interactions'] as List)
            .map((i) => i['id'] as String)
            .toList();
        data['progressRetention'] = {'completed': done, 'claims': claims};
        final c = Curriculum.fromJson(data), firstNew = c.days.elementAt(5);
        final progress = JourneyProgress.restore(c, {
          'currentDayId': firstNew.id,
          'completed': done,
          'claims': claims,
        });
        expect(progress.completed.toSet(), done.toSet());
        expect(progress.claims.toSet(), claims.toSet());
        expect(progress.currentDayId, firstNew.id);
        expect(progress.unlocked(firstNew.id), isTrue);
        final laterNew = c.days.last;
        expect(progress.unlocked(laterNew.id), isFalse);
        expect(() => progress.select(laterNew.id), throwsStateError);
        expect(progress.yearComplete, isFalse);
        final twice = JourneyProgress.restore(c, progress.toJson());
        expect(twice.toJson(), progress.toJson());
        // Arbitrary future completions still fail without a trusted retention list.
        final ordinary = Curriculum.fromJson(gradeData(grade));
        final forged = JourneyProgress.restore(ordinary, {
          'currentDayId': laterNew.id,
          'completed': done,
          'claims': claims,
        });
        expect(forged.completed.length, 5);
      },
    );
    testWidgets(
      'Grade $grade: native map exposes the correct first level and locks unearned levels',
      (tester) async {
        final store = StudentStore(
          MemoryRepository(),
          curriculum: Curriculum.fromJson(gradeData(grade)),
        );
        String? selected;
        await tester.pumpWidget(
          MaterialApp(
            home: ChapterPreviewMap(
              store: store,
              opening: false,
              onEnter: (day) => selected = day.id,
              onBack: () {},
              enable3d: false,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final first = store.curriculum!.days.first;
        await tester.tap(find.byKey(ValueKey('path-stop-${first.id}')));
        await tester.pump();
        expect(selected, first.id);
        final second = store.curriculum!.days.elementAt(1);
        expect(
          tester
              .widget<OutlinedButton>(
                find.byKey(ValueKey('path-stop-${second.id}')),
              )
              .onPressed,
          isNull,
        );
      },
    );
  }
}
