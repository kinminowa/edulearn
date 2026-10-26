import 'dart:convert';
import 'package:flutter/services.dart';

class LearningInteraction {
  LearningInteraction(this.data, this.dayId) {
    final q = data['question'] as Map<String, dynamic>;
    if (!['choice', 'match', 'order'].contains(questionType) ||
        !['npc', 'object', 'chest'].contains(kind) ||
        answers.length < 2 ||
        correctIndex < 0 ||
        correctIndex >= answers.length ||
        radius <= 0 ||
        grants.values.any((n) => n < 0) ||
        (q['prompt'] as String).isEmpty) {
      throw FormatException('Invalid interaction $id');
    }
  }
  final Map<String, dynamic> data;
  final String dayId;
  String get id => data['id'] as String;
  String get kind => data['kind'] as String;
  double get x => (data['position']['x'] as num).toDouble();
  double get z => (data['position']['z'] as num).toDouble();
  double get radius => (data['radius'] as num).toDouble();
  int get correctIndex => data['question']['correctIndex'] as int;
  String get questionType => data['question']['type'] as String? ?? 'choice';
  bool get structured => questionType != 'choice';
  List<int> get correctOrder =>
      List<int>.from(data['question']['correctOrder'] as List? ?? []);
  bool checkResponse(Object response) {
    if (structured) {
      if (response is! List ||
          response.length != answers.length ||
          response.any((n) => n is! int || n < 0 || n >= answers.length) ||
          response.toSet().length != response.length) {
        throw ArgumentError('Choose every item exactly once');
      }
      if (correctOrder.length != answers.length) {
        throw StateError('The answer must be checked by the server');
      }
      return List.generate(
        response.length,
        (n) => response[n] == correctOrder[n],
      ).every((v) => v);
    }
    if (response is! int || response < 0 || response >= answers.length) {
      throw ArgumentError('Invalid answer');
    }
    return response == correctIndex;
  }

  List<String> get answers => List<String>.from(data['question']['answers']);
  Map<String, int> get grants => Map<String, int>.from(data['grants']);
  Map<String, dynamic> get publicData => {
    ...data,
    'dayId': dayId,
    'question': {
      'type': questionType,
      'prompt': data['question']['prompt'],
      'answers': answers,
      if (data['question']['prompts'] != null)
        'prompts': data['question']['prompts'],
    },
  };
}

class LearningDay {
  LearningDay(this.data, this.venueId)
    : interactions = (data['interactions'] as List)
          .map(
            (e) => LearningInteraction(
              Map<String, dynamic>.from(e),
              data['id'] as String,
            ),
          )
          .toList();
  final Map<String, dynamic> data;
  final String venueId;
  final List<LearningInteraction> interactions;
  String get id => data['id'] as String;
  String get title => data['title'] as String;
  String get objective => data['objective'] as String;
  int get number => data['number'] as int;
  Map<String, dynamic> get publicData => {
    ...data,
    'venueId': venueId,
    'interactions': interactions.map((i) => i.publicData).toList(),
  };
}

class LessonVenue {
  LessonVenue(this.data)
    : days = (data['days'] as List)
          .map(
            (e) =>
                LearningDay(Map<String, dynamic>.from(e), data['id'] as String),
          )
          .toList();
  final Map<String, dynamic> data;
  final List<LearningDay> days;
  String get id => data['id'] as String;
  String get title => data['title'] as String;
  String get code => data['code'] as String;
  bool get playable => data['playable'] == true;
  Map<String, dynamic> get publicData => {
    ...data,
    'days': days.map((d) => d.publicData).toList(),
  };
}

class Curriculum {
  Curriculum.fromJson(Map<String, dynamic> data)
    : schoolSequence = data['schemaVersion'] == 4,
      expandedCourse = data['courseExpansion'] is Map,
      retainedCompleted = Set<String>.from(
        data['progressRetention']?['completed'] as List? ?? [],
      ),
      retainedClaims = Set<String>.from(
        data['progressRetention']?['claims'] as List? ?? [],
      ),
      trackId = data['trackId'] as String?,
      gradeLevel = data['gradeLevel'] as int?,
      title = data['markahan']['title'] as String,
      topic = data['markahan']['topic'] as String,
      venues = (data['markahan']['venues'] as List)
          .map((e) => LessonVenue(Map<String, dynamic>.from(e)))
          .toList() {
    if ((!schoolSequence &&
            !expandedCourse &&
            venues.length != (trackId == null ? 5 : 4)) ||
        venues.isEmpty ||
        venues.any((v) => v.days.length != 5)) {
      throw const FormatException(
        'A markahan requires five venues, each with five days',
      );
    }
    final ids = [
      ...venues.map((v) => v.id),
      ...days.map((d) => d.id),
      ...interactions.map((i) => i.id),
    ];
    if (ids.toSet().length != ids.length) {
      throw const FormatException('Curriculum IDs must be unique');
    }
    for (final v in venues) {
      for (var n = 0; n < 5; n++) {
        final day = v.days[n];
        if (day.number != n + 1) {
          throw const FormatException('Days must be ordered 1–5');
        }
        if (v.playable &&
            (v.data['environment'] == null ||
                day.interactions.isEmpty ||
                day.data['entry'] == null ||
                day.data['destination'] == null ||
                day.data['frontierZ'] == null)) {
          throw FormatException('Incomplete playable day ${day.id}');
        }
      }
    }
  }
  final String title, topic;
  final String? trackId;
  final bool schoolSequence;
  final bool expandedCourse;
  // Migration credits come from the authenticated pinned catalog, never a client action.
  final Set<String> retainedCompleted, retainedClaims;
  final int? gradeLevel;
  final List<LessonVenue> venues;
  List<int> get quarterNumbers =>
      venues.map((v) => (v.data['quarter'] as int?) ?? 1).toSet().toList()
        ..sort();
  Iterable<LessonVenue> quarterVenues(int quarter) =>
      venues.where((v) => (v.data['quarter'] ?? 1) == quarter);
  Iterable<LearningDay> get days => venues.expand((v) => v.days);
  Iterable<LearningInteraction> get interactions =>
      days.expand((d) => d.interactions);
  LearningDay day(String id) => days.firstWhere((d) => d.id == id);
  LessonVenue venue(String id) => venues.firstWhere((v) => v.id == id);
  LearningInteraction interaction(String id) =>
      interactions.firstWhere((i) => i.id == id);
  LearningDay? next(LearningDay day) {
    final ordered = days.toList();
    final index = ordered.indexOf(day);
    return index < ordered.length - 1 ? ordered[index + 1] : null;
  }

  int total(String type) =>
      interactions.fold(0, (n, i) => n + (i.grants[type] ?? 0));
  static Future<Curriculum> load() async => Curriculum.fromJson(
    jsonDecode(await rootBundle.loadString('assets/village/curriculum.json'))
        as Map<String, dynamic>,
  );
  static Future<Curriculum> loadGrade(int grade) async {
    final data =
        jsonDecode(
              await rootBundle.loadString('assets/village/grade_quests.json'),
            )
            as Map<String, dynamic>;
    return Curriculum.fromJson(
      Map<String, dynamic>.from(
        (data['tracks'] as List).firstWhere((t) => t['gradeLevel'] == grade)
            as Map,
      ),
    );
  }
}
