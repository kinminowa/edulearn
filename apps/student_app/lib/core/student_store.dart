import 'dart:convert';
import 'characters.dart';
import '../features/journey/curriculum.dart';
import '../features/journey/journey_progress.dart';
import '../features/village/reward_catalog.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract interface class ProgressRepository {
  Future<Map<String, dynamic>?> load();
  Future<void> save(Map<String, dynamic> data);
}

abstract interface class AuthoritativeProgressRepository
    implements ProgressRepository {
  Future<Map<String, dynamic>> applyAction(
    String action,
    Map<String, dynamic> payload,
  );
}

class LocalProgressRepository implements ProgressRepository {
  LocalProgressRepository({this.trackId});
  final String? trackId;
  String get _key =>
      trackId == null ? 'edulearn.preview.v1' : 'edulearn.preview.$trackId';
  @override
  Future<Map<String, dynamic>?> load() async {
    final value = (await SharedPreferences.getInstance()).getString(_key);
    if (value == null) return null;
    return jsonDecode(value) as Map<String, dynamic>;
  }

  @override
  Future<void> save(Map<String, dynamic> data) async {
    final ok = await (await SharedPreferences.getInstance()).setString(
      _key,
      jsonEncode(data),
    );
    if (!ok) throw StateError('Unable to save progress');
  }
}

class StudentStore extends ChangeNotifier {
  StudentStore(this.repository, {this.catalog, this.curriculum})
    : journey = curriculum == null ? null : JourneyProgress(curriculum);
  final Curriculum? curriculum;
  final Set<String> _explorationClues = {};
  Set<String> get explorationClues => Set.unmodifiable(_explorationClues);
  Future<void> collectEvidence(String id) => _serialize(() async {
    final day = journey!.currentDay;
    final clues = day.data['adventure']?['clues'] as List? ?? [];
    if (journey!.pending != null ||
        !journey!.unlocked(day.id) ||
        !clues.any((c) => c['id'] == id)) {
      throw StateError('This lesson clue is unavailable.');
    }
    if (await _remote('collectEvidence', {'id': id}) != null) return;
    final next = {..._explorationClues, id};
    await repository.save({...snapshot, 'explorationClues': next.toList()});
    _explorationClues.add(id);
    notifyListeners();
  });
  String? lastLearningExplanation;
  Map<String, dynamic> _hints = {};
  int get hintsRemaining {
    final refill = _hints['refillAt'] as num?;
    if (refill != null && DateTime.now().millisecondsSinceEpoch >= refill) {
      return 3;
    }
    return (_hints['remaining'] as num?)?.toInt() ?? 3;
  }

  DateTime? get hintsRefillAt => _hints['refillAt'] is num
      ? DateTime.fromMillisecondsSinceEpoch((_hints['refillAt'] as num).toInt())
      : null;
  List<int> eliminatedAnswers(String id) =>
      List<int>.from((_hints['eliminated'] as Map?)?[id] as List? ?? const []);
  List<Map<String, dynamic>> revealedHints(String id) => [
    for (final r in ((_hints['revealed'] as Map?)?[id] as List? ?? const []))
      Map<String, dynamic>.from(r as Map),
  ];
  Future<int> useHint(String id) => _serialize(() async {
    final remote = await _remote('useHint', {'id': id});
    if (remote != null) {
      return ((_hints['lastHint'] as Map)['eliminatedIndex'] as num?)
              ?.toInt() ??
          -1;
    }
    final interaction = curriculum!.interaction(id);
    if (journey!.pending != null ||
        interaction.dayId != journey!.currentDayId ||
        !journey!.unlocked(interaction.dayId) ||
        journey!.claims.contains(id)) {
      throw StateError('Hint unavailable for this activity.');
    }
    if (hintsRemaining == 0) {
      throw StateError('Hints replenish twelve hours after first use.');
    }
    if (interaction.structured) {
      final reveals = revealedHints(id);
      final slot = List.generate(
        interaction.answers.length,
        (n) => n,
      ).where((n) => !reveals.any((r) => r['slot'] == n));
      if (slot.isEmpty) {
        throw StateError(
          'All available hints for this activity are already shown',
        );
      }
      final reveal = {
        'slot': slot.first,
        'answerIndex': interaction.correctOrder[slot.first],
      };
      final next = {
        ..._hints,
        'remaining': hintsRemaining - 1,
        'refillAt': hintsRemaining == 3
            ? DateTime.now()
                  .add(const Duration(hours: 12))
                  .millisecondsSinceEpoch
            : _hints['refillAt'],
        'revealed': {
          ...?_hints['revealed'] as Map?,
          id: [...reveals, reveal],
        },
        'lastHint': {'id': id, ...reveal},
      };
      await repository.save({...snapshot, 'hints': next});
      _hints = next;
      notifyListeners();
      return -1;
    }
    final used = eliminatedAnswers(id);
    final wrong = List.generate(
      interaction.answers.length,
      (i) => i,
    ).where((i) => i != interaction.correctIndex && !used.contains(i));
    if (wrong.isEmpty) {
      throw StateError('All hints for this question are already shown.');
    }
    final index = wrong.first;
    final next = <String, dynamic>{
      ..._hints,
      'remaining': hintsRemaining - 1,
      'refillAt': hintsRemaining == 3
          ? DateTime.now().add(const Duration(hours: 12)).millisecondsSinceEpoch
          : _hints['refillAt'],
      'eliminated': {
        ...?_hints['eliminated'] as Map?,
        id: [...used, index],
      },
      'lastHint': {'id': id, 'eliminatedIndex': index},
    };
    await repository.save({...snapshot, 'hints': next});
    _hints = next;
    notifyListeners();
    return index;
  });
  JourneyProgress? journey;
  Future<T> _commitJourney<T>(JourneyProgress proposed, T result) async {
    await repository.save({...snapshot, 'journey': proposed.toJson()});
    journey = proposed;
    notifyListeners();
    return result;
  }

  Future<void> selectDay(String id) => _serialize(() async {
    if (await _remote('selectDay', {'id': id}) != null) return;
    await _commitJourney(journey!.select(id), null);
  });
  Future<bool> answerLearning(String id, Object choice) => _serialize(() async {
    final remote = await _remote('answerLearning', {
      'id': id,
      'choice': choice,
    });
    if (remote != null) {
      lastLearningExplanation = remote['explanation'] as String?;
      return remote['correct'] == true;
    }
    final proposed = journey!.answer(id, choice);
    final correct = curriculum!.interaction(id).checkResponse(choice);
    return correct ? _commitJourney(proposed, true) : Future.value(false);
  });
  Future<void> completeDay() => _serialize(() async {
    if (await _remote('completeDay', {}) != null) return;
    await _commitJourney(journey!.finish(), null);
  });
  Future<void> arriveDay(String id) => _serialize(() async {
    if (await _remote('arriveDay', {'id': id}) != null) return;
    await _commitJourney(journey!.arrive(id), null);
  });
  final RewardCatalog? catalog;
  final Set<String> _claims = {};
  Set<String> get claims => Set.unmodifiable(_claims);
  int villageLevel = 1;
  bool _claiming = false;
  int balance(String type) =>
      _claims.fold(0, (n, id) => n + (catalog?.find(id)?.grants[type] ?? 0));
  int get discoveries =>
      catalog
          ?.forLevel(villageLevel)
          .where((r) => _claims.contains(r.id))
          .length ??
      0;
  bool get villageComplete =>
      catalog != null && discoveries >= catalog!.required(villageLevel);
  Map<String, dynamic> get explorationData => {
    'explorationClues': _explorationClues.toList(),
    'hints': _hints,
    'claims': _claims.toList(),
    'villageLevel': villageLevel,
    'ownedCharacters': ownedCharacters.toList(),
    if (journey != null) 'journey': journey!.toJson(),
  };
  Map<String, dynamic> get snapshot => {
    'name': name,
    'characterId': characterId,
    'completed': _completed.toList(),
    ...explorationData,
  };
  Future<bool> _answer(String id, int answer) async {
    final remote = await _remote('answer', {'id': id, 'choice': answer});
    if (remote != null) return remote['correct'] == true;
    final reward = catalog?.find(id);
    if (reward == null || reward.level != villageLevel) {
      throw StateError('Reward unavailable');
    }
    if (_claims.contains(id)) return true;
    if (answer != reward.correctIndex) return false;
    if (_claiming) throw StateError('Please wait for the current save');
    _claiming = true;
    try {
      await repository.save({
        ...snapshot,
        'claims': {..._claims, id}.toList(),
      });
      _claims.add(id);
      notifyListeners();
      return true;
    } finally {
      _claiming = false;
    }
  }

  Future<void> _advanceVillage() async {
    if (await _remote('advanceVillage', {}) != null) return;
    if (!villageComplete || villageLevel >= catalog!.lastLevel) {
      throw StateError('Level unavailable');
    }
    await repository.save({...snapshot, 'villageLevel': villageLevel + 1});
    villageLevel++;
    notifyListeners();
  }

  Future<void> _pendingWrite = Future.value();
  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = _pendingWrite.then((_) => action());
    _pendingWrite = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<void> enter(String value) => _serialize(() => _enter(value));
  Future<void> chooseCharacter(String id) =>
      _serialize(() => _chooseCharacter(id));
  Future<void> finish(int level) => _serialize(() => _finish(level));
  Future<bool> answer(String id, int answer) =>
      _serialize(() => _answer(id, answer));
  Future<void> advanceVillage() => _serialize(_advanceVillage);
  final ProgressRepository repository;
  String name = '';
  String? characterId;
  final Set<String> _ownedCharacters = {};

  /// Characters this student has already used. They stay selectable after the
  /// student switches away, levels up, or changes grade.
  Set<String> get ownedCharacters => {
    LearningCharacter.defaultId,
    ..._ownedCharacters,
    ?characterId,
  };
  LearningCharacter get character =>
      LearningCharacter.find(characterId) ??
      LearningCharacter.find(LearningCharacter.defaultId)!;
  final Set<int> _completed = {};
  Set<int> get completed => Set.unmodifiable(_completed);
  int get xp =>
      _completed.length * 100 + balance('xp') + (journey?.balance('xp') ?? 0);
  int get nextLevel => (_completed.length + 1).clamp(1, 5);
  Future<void> restore() async {
    final data = await repository.load();
    _restoreData(data);
  }

  Future<Map<String, dynamic>?> _remote(
    String action,
    Map<String, dynamic> payload,
  ) async {
    final target = repository;
    if (target is! AuthoritativeProgressRepository) return null;
    final result = await target.applyAction(action, {
      ...payload,
      if (curriculum?.trackId != null) '_trackId': curriculum!.trackId,
    });
    _restoreData(Map<String, dynamic>.from(result['state'] as Map));
    return result;
  }

  void _restoreData(Map<String, dynamic>? data) {
    final knownClues =
        curriculum?.days
            .expand(
              (d) => (d.data['adventure']?['clues'] as List? ?? []).map(
                (c) => c['id'] as String,
              ),
            )
            .toSet() ??
        <String>{};
    _explorationClues
      ..clear()
      ..addAll(
        (data?['explorationClues'] as List? ?? []).whereType<String>().where(
          knownClues.contains,
        ),
      );
    _hints = data?['hints'] is Map
        ? Map<String, dynamic>.from(data!['hints'] as Map)
        : {};
    _claims.clear();
    _completed.clear();
    if (curriculum != null) {
      journey = JourneyProgress.restore(
        curriculum!,
        data?['journey'] is Map
            ? Map<String, dynamic>.from(data!['journey'])
            : null,
      );
    }
    _claims.addAll(
      (data?['claims'] as List? ?? []).whereType<String>().where(
        (id) => catalog?.find(id) != null,
      ),
    );
    final savedLevel = data?['villageLevel'] as int? ?? 1;
    villageLevel = 1;
    while (catalog != null &&
        villageLevel < savedLevel &&
        villageLevel < catalog!.lastLevel &&
        villageComplete) {
      villageLevel++;
    }
    name = data?['name'] as String? ?? '';
    characterId = LearningCharacter.find(data?['characterId'] as String?)?.id;
    _ownedCharacters
      ..clear()
      ..addAll(
        (data?['ownedCharacters'] as List? ?? []).whereType<String>().where(
          (id) => LearningCharacter.find(id) != null,
        ),
      );
    _completed.addAll(
      (data?['completed'] as List? ?? []).whereType<int>().where(
        (i) => i >= 1 && i <= 5,
      ),
    );
    notifyListeners();
  }

  Future<void> _enter(String value) async {
    if (await _remote('setName', {'name': value}) != null) return;
    final nextName = value.trim();
    if (nextName.isEmpty) throw ArgumentError('Name is required');
    await repository.save({
      ...explorationData,
      'name': nextName,
      'completed': _completed.toList(),
      'characterId': characterId,
    });
    name = nextName;
    notifyListeners();
  }

  Future<void> _chooseCharacter(String id) async {
    if (await _remote('chooseCharacter', {'id': id}) != null) return;
    if (LearningCharacter.find(id) == null) {
      throw ArgumentError('Unknown character');
    }
    await repository.save({
      ...explorationData,
      'ownedCharacters': {...ownedCharacters, id}.toList(),
      'name': name,
      'completed': _completed.toList(),
      'characterId': id,
    });
    _ownedCharacters.add(id);
    characterId = id;
    notifyListeners();
  }

  Future<void> _finish(int level) async {
    if (repository is AuthoritativeProgressRepository) {
      throw StateError('Complete learning activities to finish a cloud level.');
    }
    if (level < 1 || level > nextLevel || level > 5) {
      throw StateError('Level is locked');
    }
    final next = {..._completed, level};
    await repository.save({
      ...explorationData,
      'name': name,
      'completed': next.toList(),
      'characterId': characterId,
    });
    _completed.add(level);
    notifyListeners();
  }
}
