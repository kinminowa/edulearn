import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/village/reward_catalog.dart';
import 'progress_test.dart' show MemoryRepository;

void main() {
  final catalog = RewardCatalog.fromJson(
    jsonDecode(File('assets/village/rewards.json').readAsStringSync()),
  );
  test(
    'Incorrect answers cannot award a discovery; retry and duplicate are safe',
    () async {
      final s = StudentStore(MemoryRepository(), catalog: catalog);
      final r = catalog.rewards.first;
      expect(
        await s.answer(r.id, (r.correctIndex + 1) % r.answers.length),
        false,
      );
      expect(s.claims, isEmpty);
      expect(s.xp, 0);
      expect(await s.answer(r.id, r.correctIndex), true);
      await s.answer(r.id, r.correctIndex);
      expect(s.claims, {r.id});
      expect(s.xp, 10);
      expect(s.balance('coins'), 1);
    },
  );
  test(
    'Discoveries can be collected in any order; level unlock persists',
    () async {
      final repo = MemoryRepository();
      final s = StudentStore(repo, catalog: catalog);
      await expectLater(s.advanceVillage(), throwsStateError);
      final locked = catalog.forLevel(2).first;
      await expectLater(
        s.answer(locked.id, locked.correctIndex),
        throwsStateError,
      );
      for (final r in catalog.forLevel(1).reversed) {
        await s.answer(r.id, r.correctIndex);
      }
      expect(s.villageComplete, true);
      await s.advanceVillage();
      await s.chooseCharacter('melchora');
      await s.enter('Ana');
      final restored = StudentStore(repo, catalog: catalog);
      await restored.restore();
      expect(restored.villageLevel, 2);
      expect(restored.claims.length, 6);
      expect(restored.xp, 60);
      expect(restored.characterId, 'melchora');
    },
  );
  test('Failed storage never opens a chest or awards XP', () async {
    final repo = MemoryRepository()..fail = true;
    final s = StudentStore(repo, catalog: catalog);
    final r = catalog.rewards.first;
    await expectLater(s.answer(r.id, r.correctIndex), throwsStateError);
    expect(s.claims, isEmpty);
    expect(s.xp, 0);
    repo.fail = false;
    await s.answer(r.id, r.correctIndex);
    expect(s.xp, 10);
  });
  test('A saved level without prerequisite discoveries is clamped', () async {
    final repo = MemoryRepository()
      ..data = {
        'villageLevel': 2,
        'claims': ['unknown'],
      };
    final s = StudentStore(repo, catalog: catalog);
    await s.restore();
    expect(s.villageLevel, 1);
    expect(s.claims, isEmpty);
  });
  test(
    'Concurrent progress writes preserve both rewards and character changes',
    () async {
      final repo = MemoryRepository();
      final s = StudentStore(repo, catalog: catalog);
      final a = catalog.rewards[0], b = catalog.rewards[1];
      await Future.wait([
        s.answer(a.id, a.correctIndex),
        s.answer(b.id, b.correctIndex),
        s.chooseCharacter('gabriela'),
      ]);
      final restored = StudentStore(repo, catalog: catalog);
      await restored.restore();
      expect(restored.claims, {a.id, b.id});
      expect(restored.xp, 20);
      expect(restored.characterId, 'gabriela');
    },
  );
  test('Public reward data excludes the correct answer', () {
    expect(
      catalog.rewards.first.publicData['question'],
      isNot(contains('correctIndex')),
    );
  });
}
