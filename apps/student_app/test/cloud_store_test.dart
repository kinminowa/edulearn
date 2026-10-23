import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:edulearn/core/student_store.dart';
import 'package:edulearn/features/journey/curriculum.dart';
import 'package:edulearn/features/village/reward_catalog.dart';

class RemoteFixture implements AuthoritativeProgressRepository {
  Map<String, dynamic>? persisted;
  Map<String, dynamic>? response;
  Exception? failure;
  final calls = <String>[];
  int rawWrites = 0;
  @override
  Future<Map<String, dynamic>?> load() async => persisted;
  @override
  Future<void> save(Map<String, dynamic> data) async {
    rawWrites++;
    throw StateError('Raw writes forbidden');
  }

  @override
  Future<Map<String, dynamic>> applyAction(
    String action,
    Map<String, dynamic> payload,
  ) async {
    calls.add(action);
    if (failure != null) throw failure!;
    return response!;
  }
}

void main() {
  final curriculum = Curriculum.fromJson(
    jsonDecode(File('assets/village/curriculum.json').readAsStringSync()),
  );
  final catalog = RewardCatalog.fromJson(
    jsonDecode(File('assets/village/rewards.json').readAsStringSync()),
  );
  StudentStore create(RemoteFixture repo) =>
      StudentStore(repo, curriculum: curriculum, catalog: catalog);
  test(
    'cloud actions apply server state without writing client snapshots',
    () async {
      final repo = RemoteFixture();
      final store = create(repo);
      await store.restore();
      repo.response = {
        'state': {...store.snapshot, 'name': 'Ana', 'characterId': 'gabriela'},
        'correct': null,
      };
      await store.chooseCharacter('gabriela');
      expect(store.characterId, 'gabriela');
      expect(store.name, 'Ana');
      expect(repo.calls, ['chooseCharacter']);
      expect(repo.rawWrites, 0);
    },
  );
  test(
    'failed remote actions never award progress or fall back to device storage',
    () async {
      final repo = RemoteFixture()..failure = Exception('Offline');
      final store = create(repo);
      await store.restore();
      final before = jsonEncode(store.snapshot);
      await expectLater(
        store.answerLearning(curriculum.interactions.first.id, 0),
        throwsException,
      );
      expect(jsonEncode(store.snapshot), before);
      expect(repo.rawWrites, 0);
      await expectLater(store.finish(1), throwsStateError);
    },
  );
  test(
    'server answer result controls rewards and replay cannot accumulate stale state',
    () async {
      final repo = RemoteFixture();
      final store = create(repo);
      await store.restore();
      final snapshot = store.snapshot;
      repo.response = {'state': snapshot, 'correct': false};
      expect(
        await store.answerLearning(curriculum.interactions.first.id, 0),
        false,
      );
      expect(store.xp, 0);
      final journey = Map<String, dynamic>.from(snapshot['journey'])
        ..['claims'] = [curriculum.interactions.first.id];
      repo.response = {
        'state': {...snapshot, 'journey': journey},
        'correct': true,
      };
      await store.answerLearning(curriculum.interactions.first.id, 0);
      final xp = store.xp;
      await store.answerLearning(curriculum.interactions.first.id, 0);
      expect(store.xp, xp);
      expect(store.journey!.claims.length, 1);
      expect(repo.rawWrites, 0);
    },
  );
}
