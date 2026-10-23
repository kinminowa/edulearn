import 'package:flutter/material.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';
import 'journey_map.dart';

class QuarterJourneysScreen extends StatelessWidget {
  const QuarterJourneysScreen({super.key, required this.store});
  final StudentStore store;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final c = store.curriculum!, j = store.journey!;
      final currentQuarter = j.currentVenue.data['quarter'] ?? 1;
      return Scaffold(
        backgroundColor: const Color(0xFFF8F5E9),
        appBar: AppBar(title: Text('Grade ${c.gradeLevel} • Mga Markahan')),
        body: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Card(
              color: forest,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      j.yearComplete
                          ? Icons.emoji_events_rounded
                          : Icons.explore_outlined,
                      color: gold,
                      size: 38,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      j.yearComplete
                          ? 'Apat na markahan, natapos!'
                          : 'Ang iyong paglalakbay',
                      style: const TextStyle(
                        fontFamily: 'Baloo',
                        fontSize: 27,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      j.yearComplete
                          ? 'Nakamit mo ang AP Explorer badge. Balikan ang mga aralin at ipagpatuloy ang paglilingkod sa kapuwa.'
                          : '${j.completed.length}/${c.days.length} araw • ${c.venues.length} kabanata',
                      style: const TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: j.completed.length / c.days.length,
                      color: gold,
                      backgroundColor: Colors.white24,
                    ),
                  ],
                ),
              ),
            ),
            if (c.schoolSequence)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Batay sa SAS AP6, A.Y. 2025–2026. Mga gawaing pagsasanay na kailangang suriin ng guro.',
                ),
              ),
            for (final q in c.quarterNumbers)
              Builder(
                builder: (context) {
                  final chapters = c.quarterVenues(q).toList();
                  final completed = chapters
                      .where((v) => j.venueComplete(v.id))
                      .length;
                  final unlocked = j.venueUnlocked(chapters.first.id);
                  final title =
                      chapters.first.data['quarterTitle'] as String? ??
                      chapters.first.title;
                  final image =
                      chapters.first.data['environment']?['mapImage']
                          as String?;
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    margin: const EdgeInsets.only(top: 14),
                    child: Column(
                      children: [
                        if (image != null)
                          Image.asset(
                            image,
                            height: 140,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox(
                              height: 70,
                              child: Center(
                                child: Icon(Icons.landscape_outlined),
                              ),
                            ),
                          ),
                        ExpansionTile(
                          key: ValueKey('quarter-$q'),
                          initiallyExpanded: q == currentQuarter,
                          leading: Icon(
                            j.quarterComplete(q)
                                ? Icons.verified_rounded
                                : unlocked
                                ? Icons.map_outlined
                                : Icons.lock_outline,
                            color: forest,
                          ),
                          title: Text(
                            'Markahan $q',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              color: forest,
                            ),
                          ),
                          subtitle: Text(
                            '$title\n$completed/${chapters.length} kabanata',
                          ),
                          children: [
                            for (final v in chapters)
                              ListTile(
                                leading: Icon(
                                  j.venueComplete(v.id)
                                      ? Icons.check_circle
                                      : j.venueUnlocked(v.id)
                                      ? Icons.play_circle_outline
                                      : Icons.lock_outline,
                                  color: forest,
                                ),
                                title: Text(v.title),
                                subtitle: Text(
                                  '${v.days.where((d) => j.completed.contains(d.id)).length}/${v.days.length} araw',
                                ),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: !j.venueUnlocked(v.id)
                                    ? null
                                    : () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) => JourneyMapScreen(
                                            store: store,
                                            venueId: v.id,
                                          ),
                                        ),
                                      ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      );
    },
  );
}
