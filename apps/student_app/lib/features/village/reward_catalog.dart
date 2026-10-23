import 'dart:convert';
import 'package:flutter/services.dart';

class DiscoveryReward {
  DiscoveryReward.fromJson(Map<String, dynamic> data)
    : id = data['id'] as String,
      level = data['level'] as int,
      label = data['label'] as String,
      x = (data['position']['x'] as num).toDouble(),
      z = (data['position']['z'] as num).toDouble(),
      radius = (data['radius'] as num).toDouble(),
      prompt = data['question']['prompt'] as String,
      answers = List<String>.from(data['question']['answers'] as List),
      correctIndex = data['question']['correctIndex'] as int,
      grants = Map<String, int>.from(data['grants'] as Map) {
    if (id.isEmpty ||
        level < 1 ||
        answers.length < 2 ||
        correctIndex < 0 ||
        correctIndex >= answers.length ||
        radius <= 0 ||
        grants.values.any((v) => v < 0)) {
      throw FormatException('Invalid reward: $id');
    }
  }
  final String id, label, prompt;
  final int level, correctIndex;
  final double x, z, radius;
  final List<String> answers;
  final Map<String, int> grants;
  Map<String, dynamic> get publicData => {
    'id': id,
    'label': label,
    'position': {'x': x, 'z': z},
    'radius': radius,
    'question': {'prompt': prompt, 'answers': answers},
    'grants': grants,
  };
}

class RewardCatalog {
  RewardCatalog.fromJson(Map<String, dynamic> data)
    : rewards = (data['rewards'] as List)
          .map((e) => DiscoveryReward.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      levels = (data['levels'] as List)
          .map((e) => Map<String, dynamic>.from(e))
          .toList() {
    if (rewards.map((r) => r.id).toSet().length != rewards.length) {
      throw const FormatException('Duplicate reward IDs');
    }
    for (final l in levels) {
      if ((l['required'] as int) < 1 ||
          (l['required'] as int) > forLevel(l['id'] as int).length) {
        throw const FormatException('Invalid level threshold');
      }
    }
  }
  final List<DiscoveryReward> rewards;
  final List<Map<String, dynamic>> levels;
  static Future<RewardCatalog> load() async => RewardCatalog.fromJson(
    jsonDecode(await rootBundle.loadString('assets/village/rewards.json'))
        as Map<String, dynamic>,
  );
  DiscoveryReward? find(String id) {
    for (final r in rewards) {
      if (r.id == id) return r;
    }
    return null;
  }

  List<DiscoveryReward> forLevel(int level) =>
      rewards.where((r) => r.level == level).toList();
  int required(int level) =>
      levels.firstWhere((l) => l['id'] == level)['required'] as int;
  int get lastLevel =>
      levels.map((l) => l['id'] as int).reduce((a, b) => a > b ? a : b);
}
