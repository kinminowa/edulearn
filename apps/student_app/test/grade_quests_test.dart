import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/journey_progress.dart';

void main() {
  final tracks =
      jsonDecode(
            File('assets/village/grade_quests.json').readAsStringSync(),
          )['tracks']
          as List;
  test(
    'all grade tracks retain locks, four-quarter progress and rewards across restores',
    () {
      for (final data in tracks) {
        final c = Curriculum.fromJson(Map<String, dynamic>.from(data as Map));
        expect(c.gradeLevel, isIn([4, 5, 6]));
        expect(c.days.length, c.gradeLevel == 6 ? 120 : 20);
        var j = JourneyProgress(c);
        expect(() => j.select(c.days.elementAt(5).id), throwsStateError);
        for (final d in c.days) {
          if (j.currentDayId != d.id) j = j.select(d.id);
          for (final i in d.interactions) {
            j = j.answer(i.id, i.structured ? i.correctOrder : i.correctIndex);
          }
          j = j.finish();
          if (j.pending != null) j = j.arrive(j.pending!['to']!);
          j = JourneyProgress.restore(c, j.toJson());
        }
        expect(j.completed.length, c.days.length);
        expect(j.balance('xp'), c.total('xp'));
        expect(j.balance('collectibles'), c.total('collectibles'));
        expect(j.yearComplete, true);
      }
    },
  );
}
