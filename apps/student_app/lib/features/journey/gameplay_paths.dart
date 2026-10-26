import 'curriculum.dart';
import 'journey_progress.dart';

/// A page of playable levels on the quarter's existing physical path stops.
/// Saved level IDs, content, unlock rules and rewards remain authoritative.
class GamePathPage {
  GamePathPage(this.curriculum, this.quarter, int requestedPage)
    : all = curriculum.quarterVenues(quarter).expand((v) => v.days).toList() {
    page = requestedPage.clamp(0, pageCount - 1);
  }
  final Curriculum curriculum;
  final int quarter;
  final List<LearningDay> all;
  late final int page;
  int get stopCount => quarter <= 2 ? 5 : 7;
  int get pageCount => (all.length / stopCount).ceil();
  List<LearningDay> get levels =>
      all.skip(page * stopCount).take(stopCount).toList();
  int number(LearningDay day) =>
      curriculum.days.toList().indexWhere((d) => d.id == day.id) + 1;
  static int containing(Curriculum c, int quarter, String dayId) {
    final all = c.quarterVenues(quarter).expand((v) => v.days).toList();
    final index = all.indexWhere((d) => d.id == dayId);
    return index < 0 ? 0 : index ~/ (quarter <= 2 ? 5 : 7);
  }
}

/// Crosses internal content groups only within the same Markahan.
/// Existing pending walking transitions still use their original arrival flow.
LearningDay? nextQuarterGameLevel(JourneyProgress progress) {
  if (progress.pending != null ||
      !progress.completed.contains(progress.currentDayId)) {
    return null;
  }
  final c = progress.curriculum;
  final next = c.next(progress.currentDay);
  if (next == null ||
      c.venue(next.venueId).data['quarter'] !=
          progress.currentVenue.data['quarter'] ||
      !c.venue(next.venueId).playable ||
      !progress.unlocked(next.id)) {
    return null;
  }
  return next;
}
