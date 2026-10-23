import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/student_app_repository.dart';
import '../../providers/core_providers.dart';
import '../classes/widgets/class_dialogs.dart' show showRequestClassDialog;
import 'quest_plan_panel.dart';
import 'reopen_attempt_dialog.dart';
import 'guardian_reports.dart';
import 'package:go_router/go_router.dart';
import '../../app/routes.dart';

final studentAppRepositoryProvider = Provider.autoDispose<StudentAppRepository>(
  (ref) => StudentAppRepository(
    ref.watch(firestoreProvider),
    ref.watch(functionsProvider),
    ref.watch(uidProvider),
  ),
);

class StudentAppPage extends ConsumerStatefulWidget {
  const StudentAppPage({super.key, this.classId});
  final String? classId;
  @override
  ConsumerState<StudentAppPage> createState() => _StudentAppPageState();
}

class _StudentAppPageState extends ConsumerState<StudentAppPage> {
  late String? selected = widget.classId;
  bool busy = false;
  String? message;
  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() => message = 'Could not complete this action: $e');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<List<String>?> ask(String title, List<String> labels) async {
    final controllers = labels.map((_) => TextEditingController()).toList();
    final form = GlobalKey<FormState>();
    final result = await showDialog<List<String>>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < labels.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      controller: controllers[i],
                      maxLines: labels[i] == 'Lesson text' ? 5 : 1,
                      decoration: InputDecoration(labelText: labels[i]),
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(
                  dialog,
                  controllers.map((c) => c.text.trim()).toList(),
                );
              }
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    // Wait for the dialog's reverse transition before releasing its fields.
    await Future<void>.delayed(const Duration(milliseconds: 350));
    for (final controller in controllers) {
      controller.dispose();
    }
    return result;
  }

  Future<void> code(
    StudentAppRepository repo,
    String classId,
    String number,
    String name,
  ) async {
    final result = await repo.issueCode(classId, number, name);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Student join code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Student number: ${result['studentNumber']}'),
            const SizedBox(height: 12),
            SelectableText(
              result['code'] as String,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            const Text(
              'Valid for 7 days. Give this personal code only to this student. Reissuing a code invalidates their previous code.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.watch(studentAppRepositoryProvider);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text('Student App', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 8),
        const Text(
          'Manage enrollment, publish manuscripts and monitor game progress. Assignment grades remain separate.',
        ),
        const SizedBox(height: 16),
        if (busy) const LinearProgressIndicator(),
        if (message != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: SelectableText(message!),
          ),
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: repo.classes(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Text(
                'Teacher access is not ready. Ask the project owner to approve this account and connect the shared backend.',
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final classes = snapshot.data!.docs
                .where(
                  (d) =>
                      d.data()['active'] != false &&
                      d.data()['status'] != 'archived',
                )
                .toList();
            final classId = classes.any((d) => d.id == selected)
                ? selected
                : classes.isEmpty
                ? null
                : classes.first.id;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (classes.isNotEmpty)
                      SizedBox(
                        width: 320,
                        child: DropdownButtonFormField<String>(
                          initialValue: classId,
                          key: ValueKey(classId),
                          decoration: const InputDecoration(labelText: 'Class'),
                          items: [
                            for (final c in classes)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text(
                                  (c.data()['name'] ??
                                          'Grade ${c.data()['gradeLevel']} – ${c.data()['section']}')
                                      .toString(),
                                ),
                              ),
                          ],
                          onChanged: busy
                              ? null
                              : (v) => setState(() => selected = v),
                        ),
                      ),
                    // Classes are official: an administrator approves the
                    // request and issues the class code.
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => showRequestClassDialog(context),
                      icon: const Icon(Icons.add),
                      label: const Text('Request New Class'),
                    ),
                  ],
                ),
                if (classId == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Request a class to begin. It appears here once an administrator approves it.',
                    ),
                  ),
                if (classId != null) ...[
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Android classroom',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Your students see Stream, Classwork and People in the app. Published announcements appear in Stream. Quizzes, Friday Boss assessments and text-response activities appear in Classwork. Returned grades and private feedback appear on the student’s work.',
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'PDF / TXT manuscripts appear as Materials. Classwork lessons sync when saved; use Sync Classwork lessons below to retry. File/photo activity submissions and class comments are not available in the Android app yet.',
                          ),
                          const SizedBox(height: 16),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () =>
                                    context.go(Routes.stream(classId: classId)),
                                icon: const Icon(Icons.dynamic_feed_outlined),
                                label: const Text('Open Stream'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => context.go(
                                  Routes.classwork(classId: classId),
                                ),
                                icon: const Icon(Icons.assignment_outlined),
                                label: const Text('Manage Classwork'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => context.go(
                                  Routes.submissions(classId: classId),
                                ),
                                icon: const Icon(Icons.fact_check_outlined),
                                label: const Text('Review submissions'),
                              ),
                              OutlinedButton.icon(
                                onPressed: busy
                                    ? null
                                    : () async {
                                        final done =
                                            await showReopenAttemptDialog(
                                              context,
                                              repo,
                                              classId,
                                            );
                                        if (done != null && mounted) {
                                          setState(() => message = done);
                                        }
                                      },
                                icon: const Icon(Icons.restart_alt),
                                label: const Text('Reopen an attempt'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  QuestPlanPanel(
                    key: ValueKey('quests-$classId'),
                    repo: repo,
                    classId: classId,
                  ),
                  GuardianReports(repo: repo, classId: classId),
                  const SizedBox(height: 20),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      FilledButton.icon(
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                final values = await ask('Add student', [
                                  'Student name',
                                  'Student number',
                                ]);
                                if (values != null) {
                                  await code(
                                    repo,
                                    classId,
                                    values[1],
                                    values[0],
                                  );
                                }
                              }),
                        icon: const Icon(Icons.person_add_outlined),
                        label: const Text('Add student & issue code'),
                      ),
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                final result = await repo.call(
                                  'importClassRoster',
                                  {'classId': classId},
                                );
                                if (mounted) {
                                  setState(
                                    () => message =
                                        '${result['imported']} roster entries linked. Existing game progress was preserved.',
                                  );
                                }
                              }),
                        child: const Text('Import existing roster'),
                      ),
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                final files = await FilePicker.platform
                                    .pickFiles(
                                      type: FileType.custom,
                                      allowedExtensions: ['pdf', 'txt'],
                                      withData: true,
                                    );
                                if (files == null) return;
                                final file = files.files.single;
                                final values = await ask('Publish manuscript', [
                                  'Lesson title',
                                ]);
                                if (values == null) return;
                                if (file.bytes == null) {
                                  throw StateError('Could not read file.');
                                }
                                await repo.upload(
                                  classId,
                                  values[0],
                                  file.extension?.toLowerCase() == 'pdf'
                                      ? 'application/pdf'
                                      : 'text/plain',
                                  file.bytes!,
                                );
                                if (mounted) {
                                  setState(
                                    () => message =
                                        'Manuscript published to this class.',
                                  );
                                }
                              }),
                        child: const Text('Upload PDF / TXT'),
                      ),
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                final values = await ask(
                                  'Publish text lesson',
                                  ['Lesson title', 'Lesson text'],
                                );
                                if (values == null) return;
                                await repo.call('publishTextLesson', {
                                  'classId': classId,
                                  'title': values[0],
                                  'body': values[1],
                                });
                                if (mounted) {
                                  setState(
                                    () => message =
                                        'Text lesson published to this class.',
                                  );
                                }
                              }),
                        child: const Text('Write lesson'),
                      ),
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => run(() async {
                                final result = await repo.syncLessons(classId);
                                if (mounted) setState(() => message = result);
                              }),
                        child: const Text('Sync Classwork lessons'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Live game progress',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Text(
                    'Only connected students appear here. Device-only tester progress is not uploaded.',
                  ),
                  StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: repo.students(classId),
                    builder: (context, students) {
                      if (students.hasError) {
                        return const Text('Could not load this class roster.');
                      }
                      if (!students.hasData) {
                        return const LinearProgressIndicator();
                      }
                      if (students.data!.docs.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(20),
                          child: Text(
                            'No students yet. Import the class roster or add a student.',
                          ),
                        );
                      }
                      return SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columns: [
                            for (final label in [
                              'Student',
                              'Number',
                              'Stage',
                              'Completed',
                              'XP',
                              'Coins',
                              'Collectibles',
                              'Last game activity',
                              'Enrollment',
                            ])
                              DataColumn(label: Text(label)),
                          ],
                          rows: [
                            for (final doc in students.data!.docs)
                              _studentRow(repo, classId, doc.data()),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Student manuscripts',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Text(
                    'Published PDF and UTF-8 TXT files up to 10 MB are readable in the student Classroom. Individually assigned Classwork stays private and is not copied to the whole class.',
                  ),
                  StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: repo.lessons(classId),
                    builder: (context, lessons) {
                      if (lessons.hasError) {
                        return const Text('Could not load manuscripts.');
                      }
                      if (!lessons.hasData) {
                        return const LinearProgressIndicator();
                      }
                      final published = lessons.data!.docs
                          .where((d) => d.data()['status'] == 'published')
                          .toList();
                      if (published.isEmpty) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('No published manuscripts yet.'),
                        );
                      }
                      return Column(
                        children: [
                          for (final lesson in published)
                            ListTile(
                              leading: const Icon(Icons.menu_book_outlined),
                              title: Text(lesson.data()['title'].toString()),
                              subtitle: Text(
                                lesson.data()['sourceClassworkId'] != null
                                    ? 'From Classwork'
                                    : 'Published to student app',
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  DataRow _studentRow(
    StudentAppRepository repo,
    String classId,
    Map<String, dynamic> data,
  ) {
    final summary = Map<String, dynamic>.from(data['summary'] as Map? ?? {});
    final joined = data['uid'] != null;
    final time = data['lastActiveAt'];
    final values = [
      data['displayName'] ?? 'Student',
      data['studentNumber'] ?? '',
      joined ? gameStageLabel(summary['currentDayId']) : 'Not joined',
      '${summary['completedDays'] ?? 0}/${summary['totalDays'] ?? 25}',
      summary['xp'] ?? 0,
      summary['coins'] ?? 0,
      summary['collectibles'] ?? 0,
      time is Timestamp
          ? time.toDate().toLocal().toString().split('.').first
          : '—',
    ];
    return DataRow(
      cells: [
        for (final (index, value) in values.indexed)
          DataCell(
            Tooltip(
              message: index == 3
                  ? (summary['quarterProgress'] as List? ?? [])
                        .map(
                          (q) =>
                              'Q${q['quarter']}: ${q['completedDays']}/${q['totalDays']} days',
                        )
                        .join('\n')
                  : '',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(value.toString()),
                  if (index == 3 && summary['yearComplete'] == true)
                    const Padding(
                      padding: EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.emoji_events,
                        color: Colors.amber,
                        size: 20,
                      ),
                    ),
                ],
              ),
            ),
          ),
        DataCell(
          TextButton(
            onPressed: busy
                ? null
                : () => run(
                    () => code(
                      repo,
                      classId,
                      data['studentNumber'] as String,
                      (data['displayName'] as String?) ?? 'Student',
                    ),
                  ),
            child: const Text('Issue new code'),
          ),
        ),
      ],
    );
  }
}
