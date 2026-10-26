import 'curriculum.dart';

/// Pure curriculum state. Store commits a proposed replacement only after storage succeeds.
class JourneyProgress {
  JourneyProgress(this.curriculum) : currentDayId = curriculum.days.first.id;
  final Curriculum curriculum;
  String currentDayId;
  final Set<String> claims = {};
  final Set<String> completed = {};
  Map<String, String>? pending;
  LearningDay get currentDay => curriculum.day(currentDayId);
  LessonVenue get currentVenue => curriculum.venue(currentDay.venueId);
  int balance(String type) => claims.fold(
    0,
    (n, id) => n + (curriculum.interaction(id).grants[type] ?? 0),
  );
  bool venueComplete(String id) =>
      curriculum.venue(id).days.every((d) => completed.contains(d.id));
  bool quarterComplete(int quarter) =>
      curriculum.quarterVenues(quarter).every((v) => venueComplete(v.id));
  bool get yearComplete =>
      curriculum.quarterNumbers.length == 4 &&
      curriculum.quarterNumbers.every(quarterComplete);
  bool venueUnlocked(String id) {
    final index = curriculum.venues.indexWhere((v) => v.id == id);
    return index >= 0 &&
        curriculum.venues.take(index).every((v) => venueComplete(v.id));
  }

  bool unlocked(String id) {
    if (curriculum.retainedCompleted.contains(id) && completed.contains(id)) {
      return true;
    }
    final day = curriculum.day(id);
    final venue = curriculum.venue(day.venueId);
    return venueUnlocked(venue.id) &&
        (day.number == 1 || completed.contains(venue.days[day.number - 2].id));
  }

  bool readyToComplete(String id) =>
      curriculum.day(id).interactions.isNotEmpty &&
      curriculum.day(id).interactions.every((i) => claims.contains(i.id));
  String status(String id) => completed.contains(id)
      ? 'completed'
      : !unlocked(id)
      ? 'locked'
      : currentDayId == id
      ? 'current'
      : 'available';
  double frontier(String venueId) => curriculum
      .venue(venueId)
      .days
      .where((d) => unlocked(d.id))
      .map((d) => (d.data['frontierZ'] as num).toDouble())
      .reduce((a, b) => a < b ? a : b);
  Map<String, dynamic> toJson() => {
    'version': 2,
    'currentDayId': currentDayId,
    'claims': claims.toList(),
    'completed': completed.toList(),
    'pending': pending,
  };
  JourneyProgress copy() => JourneyProgress(curriculum)
    ..currentDayId = currentDayId
    ..claims.addAll(claims)
    ..completed.addAll(completed)
    ..pending = pending == null ? null : Map.of(pending!);
  JourneyProgress select(String id) {
    final day = curriculum.day(id);
    if (pending != null ||
        !unlocked(id) ||
        !curriculum.venue(day.venueId).playable) {
      throw StateError('Day unavailable');
    }
    return copy()..currentDayId = id;
  }

  JourneyProgress answer(String id, Object choice) {
    final i = curriculum.interaction(id);
    if (pending != null || i.dayId != currentDayId || !unlocked(i.dayId)) {
      throw StateError('Interaction is locked');
    }
    final result = copy();
    if (i.checkResponse(choice)) result.claims.add(id);
    return result;
  }

  JourneyProgress finish() {
    if (pending != null || !readyToComplete(currentDayId)) {
      throw StateError('Complete the discoveries first');
    }
    final result = copy()..completed.add(currentDayId);
    final next = curriculum.next(currentDay);
    if (next != null &&
        next.venueId == currentDay.venueId &&
        curriculum.venue(next.venueId).playable) {
      result.pending = {'from': currentDayId, 'to': next.id};
    }
    return result;
  }

  JourneyProgress arrive(String id) {
    if (pending?['to'] != id) throw StateError('Unexpected arrival');
    return copy()
      ..currentDayId = id
      ..pending = null;
  }

  static JourneyProgress restore(
    Curriculum curriculum,
    Map<String, dynamic>? data,
  ) {
    final p = JourneyProgress(curriculum);
    if (data == null) return p;
    final savedClaims = (data['claims'] as List? ?? [])
        .whereType<String>()
        .toSet();
    final savedCompleted = (data['completed'] as List? ?? [])
        .whereType<String>()
        .toSet();
    // Preserve only server-validated starter credits after insertion of new prerequisites.
    for (final day in curriculum.days) {
      p.claims.addAll(
        day.interactions
            .where(
              (i) =>
                  curriculum.retainedClaims.contains(i.id) &&
                  savedClaims.contains(i.id),
            )
            .map((i) => i.id),
      );
      if (curriculum.retainedCompleted.contains(day.id) &&
          savedCompleted.contains(day.id) &&
          p.readyToComplete(day.id)) {
        p.completed.add(day.id);
      }
    }
    // Validate in curriculum order, so forged/stale future unlocks do not skip prerequisites.
    for (final day in curriculum.days) {
      if (!curriculum.venue(day.venueId).playable || !p.unlocked(day.id)) {
        continue;
      }
      p.claims.addAll(
        day.interactions
            .where((i) => savedClaims.contains(i.id))
            .map((i) => i.id),
      );
      if (savedCompleted.contains(day.id) && p.readyToComplete(day.id)) {
        p.completed.add(day.id);
      }
    }
    final requested = data['currentDayId'];
    final candidates = curriculum.days
        .where((d) => p.unlocked(d.id) && curriculum.venue(d.venueId).playable)
        .toList();
    p.currentDayId = candidates.any((d) => d.id == requested)
        ? requested as String
        : candidates.last.id;
    if (data['pending'] is Map) {
      final pending = Map<String, dynamic>.from(data['pending']);
      final next = curriculum.next(p.currentDay);
      if (pending['from'] == p.currentDayId &&
          p.completed.contains(p.currentDayId) &&
          next?.id == pending['to'] &&
          curriculum.venue(next!.venueId).playable) {
        p.pending = {'from': p.currentDayId, 'to': next.id};
      }
    }
    return p;
  }
}
