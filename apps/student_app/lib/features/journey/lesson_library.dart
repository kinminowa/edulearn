import 'package:flutter/material.dart';
import '../../core/student_store.dart';
import '../gabay/gabay_context.dart';
import '../gabay/gabay_hub.dart';
import 'curriculum.dart';
import 'journey_map.dart';
import 'gameplay_paths.dart';

bool canPlayLesson(StudentStore store, LearningDay day) =>
    store.journey!.unlocked(day.id) &&
    store.curriculum!.venue(day.venueId).playable &&
    (store.journey!.pending == null || day.id == store.journey!.currentDayId);

Future<void> openLessonGame(
  BuildContext context,
  StudentStore store,
  LearningDay day,
) => Navigator.push<void>(
  context,
  MaterialPageRoute(
    builder: (_) => JourneyMapScreen(
      store: store,
      venueId: day.venueId,
      initialDayId: day.id,
    ),
  ),
);

/// Gameplay briefs from the pinned game catalog. Teacher manuscripts stay in Classroom.
class LessonLibraryScreen extends StatelessWidget {
  const LessonLibraryScreen({super.key, required this.store});
  final StudentStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFBFE3B4),
    appBar: AppBar(
      title: const Text('Gameplay paths'),
      backgroundColor: const Color(0xFFBFE3B4),
    ),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final c = store.curriculum!, j = store.journey!;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${j.completed.length}/${c.days.length} gameplay levels completed',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: j.completed.length / c.days.length,
              color: const Color(0xFF1E6B2E),
              backgroundColor: Colors.white,
            ),
            const SizedBox(height: 12),
            const Text(
              'Play unlocked levels to complete discoveries and save game progress. Teacher-uploaded manuscript lessons are in Classroom.',
            ),
            for (final q in c.quarterNumbers)
              Card(
                child: ExpansionTile(
                  key: ValueKey('lesson-quarter-$q'),
                  initiallyExpanded: q == j.currentVenue.data['quarter'],
                  title: Text('Quarter $q'),
                  subtitle: Text(
                    '${q <= 2 ? 5 : 7} path stops · ${c.quarterVenues(q).expand((v) => v.days).length} gameplay levels',
                  ),
                  children: [
                    for (
                      var page = 0;
                      page < GamePathPage(c, q, 0).pageCount;
                      page++
                    )
                      ExpansionTile(
                        key: ValueKey('game-path-page-$q-$page'),
                        initiallyExpanded:
                            page ==
                            GamePathPage.containing(c, q, j.currentDayId),
                        title: Text(
                          'Levels ${GamePathPage(c, q, page).number(GamePathPage(c, q, page).levels.first)}–${GamePathPage(c, q, page).number(GamePathPage(c, q, page).levels.last)}',
                        ),
                        subtitle: Text(
                          '${GamePathPage(c, q, page).levels.where((d) => j.completed.contains(d.id)).length}/${GamePathPage(c, q, page).levels.length} gameplay levels completed',
                        ),
                        children: [
                          for (final day in GamePathPage(c, q, page).levels)
                            ListTile(
                              key: ValueKey('lesson-${day.id}'),
                              leading: Icon(
                                j.completed.contains(day.id)
                                    ? Icons.check_circle
                                    : j.unlocked(day.id)
                                    ? Icons.play_circle_outline
                                    : Icons.lock_outline,
                                color: const Color(0xFF1E6B2E),
                              ),
                              title: Text(
                                'Level ${c.days.toList().indexWhere((d) => d.id == day.id) + 1} · ${day.title}',
                              ),
                              subtitle: Text(j.status(day.id)),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push<void>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => LessonDetailScreen(
                                    store: store,
                                    dayId: day.id,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );
}

class LessonDetailScreen extends StatelessWidget {
  const LessonDetailScreen({
    super.key,
    required this.store,
    required this.dayId,
    this.onPlay,
  });
  final StudentStore store;
  final String dayId;
  final ValueChanged<LearningDay>? onPlay;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final c = store.curriculum!,
          day = c.day(dayId),
          guide = GabayContext(store, day);
      final chapter = c.venue(day.venueId);
      return Scaffold(
        backgroundColor: const Color(0xFFBFE3B4),
        appBar: AppBar(
          title: Text(
            'Level ${c.days.toList().indexWhere((d) => d.id == dayId) + 1} · Markahan ${chapter.data['quarter'] ?? 1}',
          ),
          backgroundColor: const Color(0xFFBFE3B4),
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(day.title, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text(
              day.objective,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(guide.reading),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Discoveries in this game level',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            for (final i in day.interactions)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  store.journey!.claims.contains(i.id)
                      ? Icons.check_circle
                      : Icons.explore_outlined,
                ),
                title: Text(i.data['label'] as String? ?? i.kind),
                subtitle: Text(i.data['question']['prompt'] as String),
              ),
            const SizedBox(height: 12),
            FilledButton.icon(
              key: const ValueKey('play-lesson'),
              onPressed: canPlayLesson(store, day)
                  ? () {
                      if (onPlay != null) {
                        onPlay!(day);
                      } else {
                        openLessonGame(context, store, day);
                      }
                    }
                  : null,
              icon: const Icon(Icons.play_arrow),
              label: Text(
                store.journey!.completed.contains(dayId)
                    ? 'Replay this level'
                    : 'Play this level',
              ),
            ),
            if (!canPlayLesson(store, day))
              const Text(
                'Complete the preceding gameplay levels first, or return to your active transition.',
              ),
            OutlinedButton.icon(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      GabayHubScreen(store: store, initialDayId: dayId),
                ),
              ),
              icon: const Icon(Icons.record_voice_over),
              label: const Text('Gabay for this level'),
            ),
          ],
        ),
      );
    },
  );
}
