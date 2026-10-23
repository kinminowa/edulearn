import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';

class MemoryRepository implements ProgressRepository {
  Map<String, dynamic>? data;
  bool fail = false;
  @override
  Future<Map<String, dynamic>?> load() async => data;
  @override
  Future<void> save(Map<String, dynamic> value) async {
    if (fail) throw StateError('Offline');
    data = value;
  }
}

void main() {
  test('Character choice persists through login and progress saves', () async {
    final repo = MemoryRepository();
    final store = StudentStore(repo);
    await store.enter('Ana');
    await store.chooseCharacter('gabriela');
    await store.finish(1);
    await store.enter('Ana');
    final restored = StudentStore(repo);
    await restored.restore();
    expect(restored.characterId, 'gabriela');
    expect(restored.character.modelAsset, contains('gabriela_updated_v1.glb'));
    expect(
      restored.character.homeModelAsset,
      contains('gabriela_updated_home_v1.glb'),
    );
    expect(restored.xp, 100);
  });
  test(
    'Invalid or failed selection does not replace the saved choice',
    () async {
      final repo = MemoryRepository();
      final store = StudentStore(repo);
      await store.chooseCharacter('andres');
      await expectLater(store.chooseCharacter('missing'), throwsArgumentError);
      repo.fail = true;
      await expectLater(store.chooseCharacter('melchora'), throwsStateError);
      expect(store.characterId, 'andres');
    },
  );
  test('Legacy progress without a character restores safely', () async {
    final repo = MemoryRepository()
      ..data = {
        'name': 'Juan',
        'completed': [1],
      };
    final store = StudentStore(repo);
    await store.restore();
    expect(store.characterId, isNull);
    expect(store.xp, 100);
  });
  test('Locked quests cannot award XP; replay never duplicates XP', () async {
    final store = StudentStore(MemoryRepository());
    await expectLater(store.finish(2), throwsStateError);
    await store.finish(1);
    await store.finish(1);
    expect(store.xp, 100);
    expect(store.nextLevel, 2);
  });
  test('Progress and name survive a new session', () async {
    final repo = MemoryRepository();
    final first = StudentStore(repo);
    await first.enter('  Juan  ');
    await first.finish(1);
    final restored = StudentStore(repo);
    await restored.restore();
    expect(restored.name, 'Juan');
    expect(restored.completed, {1});
  });
  test('A failed save does not advance the quest or grant rewards', () async {
    final repo = MemoryRepository()..fail = true;
    final store = StudentStore(repo);
    await expectLater(store.finish(1), throwsStateError);
    expect(store.xp, 0);
    expect(store.nextLevel, 1);
  });
}
