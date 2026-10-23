import 'package:flutter/material.dart';
import '../../data/student_app_repository.dart';
import 'chapter_gates.dart';

/// Teacher-authored evidence and questions layer over the grade's baseline.
class QuestPlanPanel extends StatefulWidget {
  const QuestPlanPanel({super.key, required this.repo, required this.classId});
  final StudentAppRepository repo;
  final String classId;
  @override
  State<QuestPlanPanel> createState() => _QuestPlanPanelState();
}

class _QuestPlanPanelState extends State<QuestPlanPanel> {
  late Future<Map<String, dynamic>> request = load();
  Future<Map<String, dynamic>> load() =>
      widget.repo.call('getClassQuestPlan', {'classId': widget.classId});
  bool saving = false;
  String? message;

  Future<void> edit(
    Map<String, dynamic> plan,
    Map<String, dynamic> mission,
  ) async {
    final q = Map<String, dynamic>.from(mission['question'] as Map);
    if (['match', 'order'].contains(q['type'])) {
      await showDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(
            q['type'] == 'match' ? 'Matching activity' : 'Ordering activity',
          ),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Text(
                '${mission['context']}\n\n${q['prompt']}\n\n${q['explanation']}\n\nThis structured activity belongs to the school course sequence. Choice questions can be adapted in this panel.',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Done'),
            ),
          ],
        ),
      );
      return;
    }
    final answerCount = (q['answers'] as List).length;
    final fields = [
      mission['context'],
      q['prompt'],
      ...q['answers'] as List,
      q['explanation'],
    ].map((v) => TextEditingController(text: v as String)).toList();
    final form = GlobalKey<FormState>();
    var correct = q['correctIndex'] as int;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, update) => AlertDialog(
          title: const Text('Adapt quest to your lesson'),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Form(
                key: form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Use lesson evidence and clear feedback. Keep student names and personal details out of questions.',
                    ),
                    const SizedBox(height: 12),
                    for (var n = 0; n < fields.length; n++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextFormField(
                          controller: fields[n],
                          maxLength: n == 0 || n == fields.length - 1
                              ? 1600
                              : n == 1
                              ? 400
                              : 240,
                          minLines: n == 0 || n == fields.length - 1 ? 3 : 1,
                          maxLines: n == 0 || n == fields.length - 1 ? 5 : 2,
                          decoration: InputDecoration(
                            labelText: [
                              'Lesson evidence / context',
                              'Question',
                              for (var k = 0; k < answerCount; k++)
                                'Answer ${String.fromCharCode(65 + k)}',
                              'Feedback after a correct answer',
                            ][n],
                          ),
                          validator: (v) =>
                              v == null || v.trim().isEmpty ? 'Required' : null,
                        ),
                      ),
                    DropdownButtonFormField<int>(
                      initialValue: correct,
                      decoration: const InputDecoration(
                        labelText: 'Correct answer',
                      ),
                      items: [
                        for (var n = 0; n < answerCount; n++)
                          DropdownMenuItem(
                            value: n,
                            child: Text(String.fromCharCode(65 + n)),
                          ),
                      ],
                      onChanged: (v) => update(() => correct = v!),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) Navigator.pop(dialog, true);
              },
              child: const Text('Publish revision'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true && mounted) {
      setState(() {
        saving = true;
        message = null;
      });
      try {
        final catalog = plan['catalog'] as Map;
        final edits = <Map<String, dynamic>>[];
        for (final v in catalog['markahan']['venues'] as List) {
          for (final d in v['days'] as List) {
            for (final i in d['interactions'] as List) {
              final isEdited = i['id'] == mission['id'];
              final existing = i['question'] as Map;
              if (['match', 'order'].contains(existing['type'])) continue;
              edits.add({
                'id': i['id'],
                'context': isEdited ? fields[0].text : i['context'],
                'prompt': isEdited ? fields[1].text : existing['prompt'],
                'answers': isEdited
                    ? fields
                          .sublist(2, 2 + answerCount)
                          .map((c) => c.text)
                          .toList()
                    : existing['answers'],
                'correctIndex': isEdited ? correct : existing['correctIndex'],
                'explanation': isEdited
                    ? fields.last.text
                    : existing['explanation'],
              });
            }
          }
        }
        await widget.repo.call('publishClassQuestPlan', {
          'classId': widget.classId,
          'revision': plan['revision'],
          'edits': edits,
        });
        if (mounted) {
          setState(() {
            request = load();
            message =
                'Revision published. Existing students keep their current quest version.';
          });
        }
      } catch (_) {
        if (mounted) {
          setState(
            () => message =
                'Could not publish. Check that answers differ, then reload if another teacher session changed the plan.',
          );
        }
      } finally {
        if (mounted) setState(() => saving = false);
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 350));
    for (final c in fields) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: request,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Card(
          child: ListTile(
            title: const Text('Quest plan could not load'),
            trailing: TextButton(
              onPressed: () => setState(() => request = load()),
              child: const Text('Retry'),
            ),
          ),
        );
      }
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final plan = snapshot.data!, catalog = plan['catalog'] as Map;
      final venues = catalog['markahan']['venues'] as List;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Grade ${catalog['gradeLevel']} • Four-quarter quest plan',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    catalog['schemaVersion'] == 4
                        ? 'School AP6 sequence, A.Y. 2025–2026: 24 topics across four quarters. Original practice activities require teacher review against your full lessons.'
                        : 'DepEd-based practice missions for teacher review. Adapt the evidence, question and feedback to your school lessons. These starter missions do not cover every competency.',
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Published changes apply to students who have not opened this course yet. Existing students keep their pinned version so answers, progress and rewards stay consistent.',
                  ),
                  if (saving) const LinearProgressIndicator(),
                  if (message != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(message!),
                    ),
                  for (final v in venues)
                    ExpansionTile(
                      title: Text('Quarter ${v['quarter']} • ${v['title']}'),
                      children: [
                        for (final d in v['days'] as List)
                          ListTile(
                            title: Text(d['title'] as String),
                            subtitle: Text(d['objective'] as String),
                            trailing: IconButton(
                              tooltip: 'Adapt mission',
                              onPressed: saving
                                  ? null
                                  : () => edit(
                                      plan,
                                      Map<String, dynamic>.from(
                                        d['interactions'][0] as Map,
                                      ),
                                    ),
                              icon: const Icon(Icons.edit_outlined),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          ChapterGates(
            repo: widget.repo,
            classId: widget.classId,
            venues: [
              for (final v in venues)
                {
                  'id': v['id'] as String,
                  'title': 'Quarter ${v['quarter']} • ${v['title']}',
                },
            ],
          ),
        ],
      );
    },
  );
}
