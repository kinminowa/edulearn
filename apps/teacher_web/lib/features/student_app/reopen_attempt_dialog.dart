import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../data/student_app_repository.dart';

/// Student App → "Reopen an attempt". Before turn-in it clears a stuck attempt
/// (timer ran out, or the questions changed after the student started); after a
/// quiz turn-in it gives the student one more attempt. Returns a status message.
Future<String?> showReopenAttemptDialog(
  BuildContext context,
  StudentAppRepository repo,
  String classId,
) => showDialog<String>(
  context: context,
  builder: (_) => _ReopenAttemptDialog(repo: repo, classId: classId),
);

class _ReopenAttemptDialog extends StatefulWidget {
  const _ReopenAttemptDialog({required this.repo, required this.classId});
  final StudentAppRepository repo;
  final String classId;
  @override
  State<_ReopenAttemptDialog> createState() => _ReopenAttemptDialogState();
}

class _ReopenAttemptDialogState extends State<_ReopenAttemptDialog> {
  late final Future<
    (
      List<QueryDocumentSnapshot<Map<String, dynamic>>>,
      List<QueryDocumentSnapshot<Map<String, dynamic>>>,
    )
  >
  options = _load();
  String? workId, studentId;
  bool busy = false;
  String? error;

  Future<
    (
      List<QueryDocumentSnapshot<Map<String, dynamic>>>,
      List<QueryDocumentSnapshot<Map<String, dynamic>>>,
    )
  >
  _load() async {
    final db = widget.repo.db;
    final work = await db
        .collection('classwork')
        .where('teacherId', isEqualTo: widget.repo.uid)
        .where('classId', isEqualTo: widget.classId)
        .get();
    final students = await db
        .collection('students')
        .where('teacherId', isEqualTo: widget.repo.uid)
        .where('classId', isEqualTo: widget.classId)
        .get();
    // Only work students do in the app: quizzes, Friday Boss and text activities.
    final inApp = work.docs.where((d) {
      final w = d.data();
      return w['status'] == 'published' &&
          (['quiz', 'boss'].contains(w['type']) ||
              (w['type'] == 'activity' && w['submissionType'] == 'text'));
    }).toList();
    return (inApp, students.docs);
  }

  Future<void> reopen(String studentName) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.repo.call('reopenStudentAttempt', {
        'workId': workId,
        'studentId': studentId,
      });
      if (!mounted) return;
      Navigator.pop(
        context,
        result['extraAttempt'] == true
            ? '$studentName can try this once more.'
            : '$studentName can start this again.',
      );
    } catch (e) {
      if (mounted) {
        setState(() => error = e is FirebaseException ? e.message : '$e');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Reopen an attempt'),
    content: SizedBox(
      width: 440,
      child: FutureBuilder(
        future: options,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text('Could not load this class’s classwork.');
          }
          if (!snapshot.hasData) return const LinearProgressIndicator();
          final (work, students) = snapshot.data!;
          if (work.isEmpty) {
            return const Text(
              'No published quizzes, Friday Boss assessments or text activities in this class.',
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Use this when a student’s timer ran out, or you edited the questions after they started. If the quiz is already turned in, the student gets one more attempt (their best score counts).',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: workId,
                decoration: const InputDecoration(labelText: 'Classwork'),
                items: [
                  for (final w in work)
                    DropdownMenuItem(
                      value: w.id,
                      child: Text('${w.data()['title']}'),
                    ),
                ],
                onChanged: busy ? null : (v) => setState(() => workId = v),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: studentId,
                decoration: const InputDecoration(labelText: 'Student'),
                items: [
                  for (final s in students)
                    DropdownMenuItem(
                      value: s.id,
                      child: Text('${s.data()['name']}'),
                    ),
                ],
                onChanged: busy ? null : (v) => setState(() => studentId = v),
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FutureBuilder(
        future: options,
        builder: (context, snapshot) => FilledButton(
          onPressed:
              busy || workId == null || studentId == null || !snapshot.hasData
              ? null
              : () => reopen(
                  '${snapshot.data!.$2.firstWhere((s) => s.id == studentId).data()['name']}',
                ),
          child: Text(busy ? 'Reopening…' : 'Reopen'),
        ),
      ),
    ],
  );
}
