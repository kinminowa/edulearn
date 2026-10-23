import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/journey/journey_progress.dart';
import 'package:edulearn/features/village/reward_catalog.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  final c = Curriculum.fromJson(
    jsonDecode(File('assets/village/curriculum.json').readAsStringSync()),
  );
  Future<void> solve(StudentStore s) async {
    for (final i in s.journey!.currentDay.interactions) {
      await s.answerLearning(i.id, i.correctIndex);
    }
  }

  test(
    'Curriculum has 25 day slots, only Venue A playable, unique context-specific activities',
    () {
      expect(c.days.length, 25);
      expect(c.venues.where((v) => v.playable).length, 1);
      expect(c.venues.first.days.every((d) => d.interactions.isNotEmpty), true);
      expect(
        c.interactions.map((i) => i.id).toSet().length,
        c.interactions.length,
      );
    },
  );
  test('Locked day/venue cannot be selected or rewarded', () async {
    final s = StudentStore(MemoryRepository(), curriculum: c);
    await expectLater(s.selectDay('m1.a.d2'), throwsStateError);
    await expectLater(s.selectDay('m1.b.d1'), throwsStateError);
    final i = c.day('m1.a.d2').interactions.first;
    await expectLater(s.answerLearning(i.id, i.correctIndex), throwsStateError);
    await expectLater(s.completeDay(), throwsStateError);
    expect(s.journey!.claims, isEmpty);
  });
  test(
    'Wrong answer grants nothing; correct replay cannot duplicate a reward',
    () async {
      final s = StudentStore(MemoryRepository(), curriculum: c),
          i = c.interactions.first;
      expect(
        await s.answerLearning(i.id, (i.correctIndex + 1) % i.answers.length),
        false,
      );
      expect(s.xp, 0);
      await s.answerLearning(i.id, i.correctIndex);
      await s.answerLearning(i.id, i.correctIndex);
      expect(s.xp, i.grants['xp']);
      expect(s.journey!.completed, isEmpty);
    },
  );
  test(
    'Every day completes sequentially; transitions persist; B unlocks without a fake world',
    () async {
      final repo = MemoryRepository();
      var s = StudentStore(repo, curriculum: c);
      for (var n = 1; n <= 5; n++) {
        expect(s.journey!.currentDay.number, n);
        await solve(s);
        await s.completeDay();
        expect(s.journey!.completed.length, n);
        s = StudentStore(repo, curriculum: c);
        await s.restore();
        if (n < 5) {
          expect(s.journey!.pending, {
            'from': 'm1.a.d$n',
            'to': 'm1.a.d${n + 1}',
          });
          expect(s.journey!.currentDay.number, n);
          await expectLater(s.selectDay('m1.a.d1'), throwsStateError);
          await s.arriveDay('m1.a.d${n + 1}');
        }
      }
      expect(s.journey!.venueComplete('m1.a'), true);
      expect(s.journey!.venueUnlocked('m1.b'), true);
      expect(s.journey!.unlocked('m1.b.d1'), true);
      expect(s.journey!.unlocked('m1.b.d2'), false);
      await expectLater(s.selectDay('m1.b.d1'), throwsStateError);
      expect(s.journey!.balance('xp'), c.total('xp'));
    },
  );
  test(
    'Failed question/finish/arrival writes do not move the persisted state',
    () async {
      final repo = MemoryRepository(),
          s = StudentStore(MemoryRepository(), curriculum: c);
      final tracked = StudentStore(repo, curriculum: c),
          i = c.interactions.first;
      repo.fail = true;
      await expectLater(
        tracked.answerLearning(i.id, i.correctIndex),
        throwsStateError,
      );
      expect(tracked.xp, 0);
      repo.fail = false;
      await solve(tracked);
      repo.fail = true;
      await expectLater(tracked.completeDay(), throwsStateError);
      expect(tracked.journey!.pending, isNull);
      expect(tracked.journey!.completed, isEmpty);
      repo.fail = false;
      await tracked.completeDay();
      repo.fail = true;
      await expectLater(tracked.arriveDay('m1.a.d2'), throwsStateError);
      expect(tracked.journey!.currentDay.number, 1);
      expect(tracked.journey!.pending, isNotNull);
      expect(s.xp, 0);
    },
  );
  test(
    'Old preview progress and character survive migration and new saves',
    () async {
      final old = RewardCatalog.fromJson(
        jsonDecode(File('assets/village/rewards.json').readAsStringSync()),
      );
      final repo = MemoryRepository()
        ..data = {
          'name': 'Ana',
          'characterId': 'gabriela',
          'completed': [1],
          'claims': [old.rewards.first.id],
          'villageLevel': 1,
        };
      final s = StudentStore(repo, curriculum: c, catalog: old);
      await s.restore();
      expect(s.xp, 110);
      expect(s.journey!.currentDay.number, 1);
      expect(s.journey!.completed, isEmpty);
      await solve(s);
      await s.chooseCharacter('andres');
      await s.enter('Ana');
      final restored = StudentStore(repo, curriculum: c, catalog: old);
      await restored.restore();
      expect(restored.characterId, 'andres');
      expect(restored.journey!.claims.length, 2);
      expect(restored.xp, 140);
    },
  );
  test('Restore discards stale IDs and unsupported future-day completions', () {
    final p = JourneyProgress.restore(c, {
      'currentDayId': 'm1.a.d5',
      'claims': ['missing', ...c.day('m1.a.d5').interactions.map((i) => i.id)],
      'completed': ['m1.a.d5'],
      'pending': {'from': 'missing', 'to': 'm1.a.d5'},
    });
    expect(p.currentDayId, 'm1.a.d1');
    expect(p.claims, isEmpty);
    expect(p.completed, isEmpty);
    expect(p.pending, isNull);
  });
  test('Public curriculum does not expose answer keys', () {
    for (final day in c.venues.first.publicData['days']) {
      for (final i in day['interactions']) {
        expect((i['question'] as Map).containsKey('correctIndex'), false);
        expect((i['question'] as Map).containsKey('explanation'), false);
      }
    }
  });
  test(
    'A future venue uses its own environment and starts from the journey map',
    () async {
      final raw =
          jsonDecode(File('assets/village/curriculum.json').readAsStringSync())
              as Map<String, dynamic>;
      final a = raw['markahan']['venues'][0], b = raw['markahan']['venues'][1];
      b['playable'] = true;
      b['environment'] = {
        'model': 'venues/b/world.glb',
        'navigation': 'venues/b/navigation.json',
        'mapImage': 'b.png',
      };
      b['days'] = jsonDecode(
        jsonEncode(a['days']).replaceAll('m1.a.', 'm1.b.'),
      );
      final expanded = Curriculum.fromJson(raw);
      final s = StudentStore(MemoryRepository(), curriculum: expanded);
      for (var n = 1; n <= 5; n++) {
        await solve(s);
        await s.completeDay();
        if (n < 5) await s.arriveDay('m1.a.d${n + 1}');
      }
      expect(s.journey!.pending, isNull);
      expect(s.journey!.venueUnlocked('m1.b'), true);
      await s.selectDay('m1.b.d1');
      expect(
        s.journey!.currentVenue.data['environment']['model'],
        'venues/b/world.glb',
      );
      expect(
        s.journey!.currentDay.interactions.every((i) => i.dayId == 'm1.b.d1'),
        true,
      );
    },
  );
}
