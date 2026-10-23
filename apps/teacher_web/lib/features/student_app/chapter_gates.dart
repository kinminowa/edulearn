import 'package:flutter/material.dart';
import '../../data/student_app_repository.dart';

class ChapterGates extends StatelessWidget {
  const ChapterGates({
    super.key,
    required this.repo,
    required this.classId,
    this.venues,
  });
  final StudentAppRepository repo;
  final String classId;
  final List<Map<String, String>>? venues;
  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: repo.chapterGates(classId),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text(
          'Chapter locks could not load. Retry by reopening this class.',
        );
      }
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final gates = {
        for (final doc in snapshot.data!.docs)
          doc.id: doc.data()['locked'] == true,
      };
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chapter access',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Manual locks apply to student learning actions immediately. Unlocking preserves prerequisite progression.',
              ),
              for (final venue
                  in venues ??
                      [
                        for (final code in ['a', 'b', 'c', 'd', 'e'])
                          {
                            'id': 'm1.$code',
                            'title': 'Chapter ${code.toUpperCase()}',
                          },
                      ])
                SwitchListTile(
                  title: Text(venue['title']!),
                  subtitle: Text(
                    gates[venue['id']] == true
                        ? 'Locked by teacher'
                        : 'Available when prerequisites are complete',
                  ),
                  value: gates[venue['id']] == true,
                  onChanged: (locked) async {
                    try {
                      await repo.call('setChapterGate', {
                        'classId': classId,
                        'venueId': venue['id'],
                        'locked': locked,
                      });
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Chapter access could not be saved. Please retry.',
                            ),
                          ),
                        );
                      }
                    }
                  },
                ),
            ],
          ),
        ),
      );
    },
  );
}
