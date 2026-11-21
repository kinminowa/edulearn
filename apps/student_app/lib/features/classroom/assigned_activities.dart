import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/firebase_backend.dart';
import 'connected_classroom.dart' show classroomDate;

/// Amber rather than red for "Missing": a reminder, not an alarm, for 9–12 year olds.
const missingColor = Color(0xFFB45309);

/// "Review what you missed": short explanations for items the learner got
/// wrong. The server only shares them once the score is visible and no retake
/// is left. Shows nothing if feedback is unavailable or the request fails, so
/// it can never get in the way of the turned-in screen.
class MissedItems extends StatefulWidget {
  const MissedItems({super.key, required this.workId, this.load});
  final String workId;
  final Future<Map<String, dynamic>> Function(String workId)? load;
  @override
  State<MissedItems> createState() => _MissedItemsState();
}

class _MissedItemsState extends State<MissedItems> {
  List<Map<String, dynamic>> missed = const [];
  @override
  void initState() {
    super.initState();
    final load = widget.load ??
        (String id) => FirebaseBackend.call('getActivityFeedback', {'workId': id});
    load(widget.workId).then((r) {
      if (!mounted || r['available'] != true) return;
      setState(() => missed = [
            for (final m in (r['missed'] as List? ?? const [])) Map<String, dynamic>.from(m as Map),
          ]);
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (missed.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(top: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Review what you missed', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            for (final m in missed) ...[
              const SizedBox(height: 12),
              Text('${m['question']}', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('${m['explanation']}'),
            ],
          ],
        ),
      ),
    );
  }
}

class ActivityDetail extends StatelessWidget {
  const ActivityDetail({super.key, required this.item});
  final Map<String, dynamic> item;
  @override
  Widget build(BuildContext context) {
    final done = item['submitted'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Assignment details')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: CircleAvatar(
              radius: 26,
              child: Icon(Icons.assignment_outlined),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            '${item['title']}',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 12),
          Text(
            '${item['points'] ?? 0} points · ${item['dueAt'] == null ? 'No due date' : 'Due ${classroomDate(item['dueAt'])}'}',
          ),
          const Divider(height: 32),
          SelectableText(
            '${item['instructions'] ?? item['description'] ?? ''}',
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Your work',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      Text(
                        '${item['status'] ?? 'Assigned'}',
                        style: TextStyle(
                          color: item['status'] == 'Missing'
                              ? missingColor
                              : const Color(0xFF116B50),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (item['score'] != null)
                    Text(
                      '${item['score']} / ${item['maxScore']} points',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  if (done && ((item['attemptsAllowed'] as num?) ?? 1) > 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Attempt ${item['attemptsUsed']} of ${item['attemptsAllowed']} · your best score counts',
                      ),
                    ),
                  if ('${item['feedback'] ?? ''}'.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'Teacher feedback',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    Text('${item['feedback']}'),
                  ],
                  if (!done) ...[
                    Text(
                      item['type'] == 'activity'
                          ? 'Write your response, then turn it in to your teacher.'
                          : 'Complete every question, then turn in your answers.',
                    ),
                    if (item['timeLimitMinutes'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          'Timed work: ${item['timeLimitMinutes']} minutes. The timer starts when you tap Start. Leaving does not pause it.',
                        ),
                      ),
                    if (item['status'] == 'Missing')
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          item['allowLate'] == true
                              ? 'This is past due. Your teacher allows late work.'
                              : 'The deadline has passed. Ask your teacher to extend it.',
                        ),
                      ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed:
                        !done &&
                            item['status'] == 'Missing' &&
                            item['allowLate'] != true
                        ? null
                        : () async {
                            if (!done && item['timeLimitMinutes'] != null) {
                              final start = await showDialog<bool>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Start timed work?'),
                                  content: Text(
                                    'You have ${item['timeLimitMinutes']} minutes from your first start. The timer keeps running if you leave. If already started, this resumes the same attempt.',
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Not yet'),
                                    ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 48),
                                      ),
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Start / continue'),
                                    ),
                                  ],
                                ),
                              );
                              if (start != true || !context.mounted) return;
                            }
                            await Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => StudentActivityScreen(
                                  workId: item['id'] as String,
                                ),
                              ),
                            );
                            if (context.mounted) Navigator.pop(context);
                          },
                    child: Text(
                      done
                          ? 'View submission'
                          : item['timeLimitMinutes'] == null
                          ? 'Open your work'
                          : 'Start / continue activity',
                    ),
                  ),
                  if (done && item['canRetake'] == true) ...[
                    const SizedBox(height: 12),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                      onPressed: () async {
                        final again = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: const Text('Try again?'),
                            content: Text(
                              'This starts attempt ${((item['attemptsUsed'] as num?) ?? 1) + 1} of ${item['attemptsAllowed']}. Your best score is kept.'
                              '${item['timeLimitMinutes'] == null ? '' : ' You have ${item['timeLimitMinutes']} minutes, and the timer keeps running if you leave.'}',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: const Text('Not now'),
                              ),
                              FilledButton(
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 48),
                                ),
                                onPressed: () => Navigator.pop(context, true),
                                child: const Text('Start'),
                              ),
                            ],
                          ),
                        );
                        if (again != true || !context.mounted) return;
                        await Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => StudentActivityScreen(
                              workId: item['id'] as String,
                              retake: true,
                            ),
                          ),
                        );
                        if (context.mounted) Navigator.pop(context);
                      },
                      child: const Text('Try again'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AssignedActivities extends StatefulWidget {
  const AssignedActivities({super.key});
  @override
  State<AssignedActivities> createState() => _AssignedActivitiesState();
}

class _AssignedActivitiesState extends State<AssignedActivities> {
  late Future<Map<String, dynamic>> items = load();
  Future<Map<String, dynamic>> load() =>
      FirebaseBackend.call('listStudentActivities', {});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Teacher activities'),
      actions: [
        IconButton(
          tooltip: 'Refresh activities',
          onPressed: () => setState(() => items = load()),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: FutureBuilder(
      future: items,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Activities could not load. Check your connection.'),
                TextButton(
                  onPressed: () => setState(() => items = load()),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final list = List<Map<String, dynamic>>.from(
          (snapshot.data!['items'] as List).map(
            (v) => Map<String, dynamic>.from(v as Map),
          ),
        );
        if (list.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Your teacher has not published a quiz, boss assessment or text activity yet.',
              ),
            ),
          );
        }
        return ListView(
          children: [
            for (final item in list)
              Card(
                child: ListTile(
                  leading: Icon(
                    item['type'] == 'boss'
                        ? Icons.shield_outlined
                        : Icons.quiz_outlined,
                  ),
                  title: Text('${item['title']}'),
                  subtitle: Text('${item['description']}'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ActivityDetail(item: item),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class StudentActivityScreen extends StatefulWidget {
  const StudentActivityScreen({
    super.key,
    required this.workId,
    this.retake = false,
  });
  final String workId;

  /// Start the next attempt of turned-in work (the server checks the limit).
  final bool retake;
  @override
  State<StudentActivityScreen> createState() => _ActivityState();
}

class _ActivityState extends State<StudentActivityScreen> {
  late Future<Map<String, dynamic>> activity = load();
  Future<Map<String, dynamic>> load() async {
    final work = await FirebaseBackend.call('beginStudentActivity', {
      'workId': widget.workId,
      if (widget.retake) 'retake': true,
    });
    if (work['submitted'] != true) {
      final deadline = work['deadline'] as num?;
      remainingAtOpen = deadline == null
          ? null
          : deadline.toInt() - (work['serverNow'] as num).toInt();
      clock.reset();
      clock.start();
      countdown?.cancel();
      if (remainingAtOpen != null) {
        countdown = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() {});
        });
      }
      final saved = (await SharedPreferences.getInstance()).getString(draftKey);
      if (saved != null && mounted) {
        try {
          final data = jsonDecode(saved) as Map;
          if (data['startedAt'] == work['startedAt']) {
            answers.addAll(
              (data['answers'] as Map).map(
                (k, v) => MapEntry(int.parse('$k'), v as Object),
              ),
            );
            text.text = data['text'] as String? ?? '';
          }
        } catch (_) {
          /* A damaged local draft must not block opening work. */
        }
      }
    }
    return work;
  }

  String get draftKey =>
      'classwork.draft.${FirebaseBackend.userId}.${widget.workId}';
  Timer? draftTimer;
  Timer? countdown;
  final clock = Stopwatch();
  int? remainingAtOpen;
  int? get remainingSeconds => remainingAtOpen == null
      ? null
      : ((remainingAtOpen! - clock.elapsedMilliseconds) / 1000).ceil().clamp(
          0,
          864000,
        );
  bool get expired => remainingSeconds == 0;
  int? attemptStartedAt;
  void saveDraft() {
    draftTimer?.cancel();
    final encoded = jsonEncode({
      'answers': answers.map((k, v) => MapEntry('$k', v)),
      'text': text.text,
      'startedAt': attemptStartedAt,
    });
    draftTimer = Timer(const Duration(milliseconds: 250), () async {
      try {
        await (await SharedPreferences.getInstance()).setString(
          draftKey,
          encoded,
        );
      } catch (_) {
        if (mounted) {
          setState(
            () => message =
                'The draft could not be saved on this device. Keep this screen open until you turn in.',
          );
        }
      }
    });
  }

  final answers = <int, Object>{};
  final text = TextEditingController();
  bool saving = false;
  String? message;
  Map<String, dynamic>? result;
  @override
  void dispose() {
    countdown?.cancel();
    clock.stop();
    // Flush pending edits when navigating away instead of dropping a last keystroke.
    if (draftTimer?.isActive == true) {
      draftTimer?.cancel();
      final encoded = jsonEncode({
        'answers': answers.map((k, v) => MapEntry('$k', v)),
        'text': text.text,
        'startedAt': attemptStartedAt,
      });
      SharedPreferences.getInstance().then(
        (p) => p.setString(draftKey, encoded),
      );
    }
    text.dispose();
    super.dispose();
  }

  Future<void> submit(Map<String, dynamic> work) async {
    if (saving || expired) return;
    final questions = work['questions'] as List;
    if (work['type'] == 'activity' && text.text.trim().isEmpty) {
      setState(() => message = 'Write your response before turning in.');
      return;
    }
    if (work['type'] != 'activity' &&
        (answers.length != questions.length ||
            answers.values.any((v) => v is String && v.trim().isEmpty))) {
      setState(() => message = 'Please answer every question first.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Turn in your work?'),
        content: const Text(
          'Your teacher will receive your answers. You cannot edit them after turning in.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep working'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Turn in'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      saving = true;
      message = null;
    });
    try {
      final response = await FirebaseBackend.call('submitStudentActivity', {
        'workId': widget.workId,
        'answers': List.generate(questions.length, (i) => answers[i]),
        'textResponse': text.text,
      });
      draftTimer?.cancel();
      try {
        await (await SharedPreferences.getInstance()).remove(draftKey);
      } catch (_) {
        /* The server receipt remains authoritative. */
      }
      if (mounted) setState(() => result = response);
    } catch (e) {
      if (mounted) {
        setState(
          () => message = '${backendMessage(e)} Your answers are still here.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Widget submitted(Map<String, dynamic> data) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle, size: 64, color: Colors.green),
          const Text(
            'Turned in',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
          ),
          Text(
            data['score'] == null
                ? 'Your teacher will review your work or share your score.'
                : ((data['attemptsUsed'] as num?) ?? 1) > 1 &&
                      data['attemptScore'] != null
                ? 'This attempt: ${data['attemptScore']} / ${data['maxScore']} · Best: ${data['score']} / ${data['maxScore']}'
                : 'Score: ${data['score']} / ${data['maxScore']}',
          ),
          const Text(
            'Your teacher can see this submission. Reopening will show the saved result.',
          ),
          if ('${data['feedback'] ?? ''}'.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Teacher feedback: ${data['feedback']}'),
            ),
          if (data['score'] != null) MissedItems(workId: widget.workId),
          const SizedBox(height: 20),
          OutlinedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Back to assignment'),
          ),
        ],
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Learning activity')),
    body: result != null
        ? submitted(result!)
        : FutureBuilder(
            future: activity,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'This activity could not open. Please check with your teacher.',
                      ),
                      TextButton(
                        onPressed: () => setState(() => activity = load()),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final work = snapshot.data!;
              if (work['submitted'] == true) return submitted(work);
              attemptStartedAt = (work['startedAt'] as num?)?.toInt();
              final questions = List<Map<String, dynamic>>.from(
                (work['questions'] as List).map(
                  (v) => Map<String, dynamic>.from(v as Map),
                ),
              );
              return ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    '${work['title']}',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text('${work['instructions']}'),
                  const SizedBox(height: 12),
                  const Text(
                    'Your draft stays on this device until you turn in. It will reopen with this account.',
                  ),
                  if (remainingSeconds != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        expired
                            ? 'Time is up. Ask your teacher for help.'
                            : 'Time remaining: ${remainingSeconds! ~/ 60}:${(remainingSeconds! % 60).toString().padLeft(2, '0')}',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: expired ? Colors.red.shade700 : null,
                        ),
                      ),
                    ),
                  if (work['timeLimitMinutes'] != null)
                    Text(
                      'Time limit: ${work['timeLimitMinutes']} minutes from first opening. The server checks this limit.',
                    ),
                  const SizedBox(height: 16),
                  if (work['type'] == 'activity')
                    TextField(
                      controller: text,
                      enabled: !saving,
                      onChanged: (_) => saveDraft(),
                      maxLines: 8,
                      maxLength: 10000,
                      decoration: const InputDecoration(
                        labelText: 'Your response',
                      ),
                    ),
                  for (var i = 0; i < questions.length; i++)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${i + 1}. ${questions[i]['text']}'),
                            if (questions[i]['type'] == 'shortAnswer')
                              TextFormField(
                                initialValue: answers[i] as String?,
                                maxLength: 1000,
                                enabled: !saving,
                                decoration: const InputDecoration(
                                  labelText: 'Your answer',
                                ),
                                onChanged: (v) {
                                  answers[i] = v;
                                  saveDraft();
                                },
                              )
                            else
                              RadioGroup<int>(
                                groupValue: answers[i] as int?,
                                onChanged: (value) {
                                  if (saving || value == null) return;
                                  setState(() => answers[i] = value);
                                  saveDraft();
                                },
                                child: Column(
                                  children: [
                                    for (
                                      var n = 0;
                                      n <
                                          (questions[i]['choices'] as List)
                                              .length;
                                      n++
                                    )
                                      RadioListTile<int>(
                                        value: n,
                                        enabled: !saving,
                                        title: Text(
                                          '${questions[i]['choices'][n]}',
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (message != null)
                    Text(
                      message!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  FilledButton(
                    onPressed: saving || expired ? null : () => submit(work),
                    child: Text(saving ? 'Turning in…' : 'Turn in'),
                  ),
                ],
              );
            },
          ),
  );
}
