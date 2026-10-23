import 'package:flutter/material.dart';
import '../../core/student_store.dart';
import '../../core/theme.dart';

class ExplorerJournalScreen extends StatelessWidget {
  const ExplorerJournalScreen({super.key, required this.store});
  final StudentStore store;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Explorer journal')),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final days = store.curriculum!.days
            .where(
              (d) => (d.data['adventure']?['clues'] as List? ?? []).any(
                (c) => store.explorationClues.contains(c['id']),
              ),
            )
            .toList();
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              '${store.explorationClues.length} lesson clues discovered',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 12),
            const Text(
              'Your discoveries are saved with your learning progress. Complete a clue set to earn its explorer stamp.',
            ),
            if (days.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 30),
                child: Text(
                  'Find the glowing lesson books in any quarter to start your journal.',
                ),
              ),
            for (final day in days) ...[
              const SizedBox(height: 20),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  (day.data['adventure']['clues'] as List).every(
                        (c) => store.explorationClues.contains(c['id']),
                      )
                      ? Icons.workspace_premium
                      : Icons.explore_outlined,
                  color: forest,
                ),
                title: Text(day.title),
                subtitle: Text(store.curriculum!.venue(day.venueId).code),
              ),
              for (final clue in day.data['adventure']['clues'] as List)
                if (store.explorationClues.contains(clue['id']))
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            clue['title'] as String,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 8),
                          Text(clue['body'] as String),
                        ],
                      ),
                    ),
                  ),
            ],
          ],
        );
      },
    ),
  );
}
