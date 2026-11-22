import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter/material.dart';

import 'ai_quiz_dialog.dart' show AiFailure;

/// Identification answers the AI was unsure about wait here for the teacher.
/// Confident AI decisions are already applied; the teacher can still reverse them.
abstract class AnswerReviewApi {
  Future<List<Map<String, dynamic>>> list(String classId);
  Future<Map<String, dynamic>> checkNow(String classId);
  Future<void> resolve(String reviewId, {required bool accept});
}

class SupabaseAnswerReviewApi implements AnswerReviewApi {
  const SupabaseAnswerReviewApi();
  @override
  Future<List<Map<String, dynamic>>> list(String classId) async {
    final rows = await EdulearnBackend.client
        .from('answer_reviews')
        .select('id,work_id,student_id,question,expected,response,points,status,ai_correct,confidence,rationale,created_at,classwork!inner(class_id,title)')
        .eq('classwork.class_id', classId)
        .order('created_at', ascending: false)
        .limit(100);
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  @override
  Future<Map<String, dynamic>> checkNow(String classId) async {
    try {
      final r = await EdulearnBackend.client.functions.invoke('ai-api', body: {'action': 'gradePending', 'classId': classId});
      return Map<String, dynamic>.from(r.data as Map);
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map ? details['message'] : null;
      throw AiFailure(message is String ? message : 'Could not check answers right now.');
    }
  }

  @override
  Future<void> resolve(String reviewId, {required bool accept}) async {
    try {
      await EdulearnBackend.rpc('resolve_answer_review', {'review_id': reviewId, 'accept': accept});
    } on PostgrestException catch (e) {
      throw AiFailure(['22023', '42501'].contains(e.code) ? e.message : 'Could not save your decision.');
    }
  }
}

const reviewStatusLabels = {
  'queued': 'Waiting for AI check',
  'needs_review': 'Needs your review',
  'auto_accepted': 'Accepted automatically',
  'auto_rejected': 'Marked wrong automatically',
  'accepted': 'You accepted',
  'rejected': 'You marked wrong',
  'superseded': 'Replaced by a retake',
};

Future<bool?> showAnswerReviewDialog(
  BuildContext context, {
  required String classId,
  required Map<String, String> studentNames,
  AnswerReviewApi? api,
}) =>
    showDialog<bool>(
      context: context,
      builder: (_) => AnswerReviewDialog(classId: classId, studentNames: studentNames, api: api ?? const SupabaseAnswerReviewApi()),
    );

class AnswerReviewDialog extends StatefulWidget {
  const AnswerReviewDialog({super.key, required this.classId, required this.studentNames, required this.api});
  final String classId;
  final Map<String, String> studentNames;
  final AnswerReviewApi api;
  @override
  State<AnswerReviewDialog> createState() => _AnswerReviewDialogState();
}

class _AnswerReviewDialogState extends State<AnswerReviewDialog> {
  List<Map<String, dynamic>> rows = [];
  bool loading = true, busy = false, changed = false;
  String? error, notice;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final next = await widget.api.list(widget.classId);
      if (mounted) setState(() => rows = next);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load the review queue.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> act(Future<void> Function() op) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await op();
      await load();
    } on AiFailure catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final waiting = rows.where((r) => r['status'] == 'needs_review').toList();
    final queued = rows.where((r) => r['status'] == 'queued').length;
    final decided = rows.where((r) => !['needs_review', 'queued'].contains(r['status'])).toList();
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(horizontal: narrow ? 12 : 40, vertical: 24),
      title: const Text('AI-checked answers'),
      content: SizedBox(
        width: 820,
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (error != null) Text(error!, style: TextStyle(color: Colors.red.shade800)),
                    if (notice != null) Text(notice!),
                    Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Text(
                        'Identification answers that do not match the key are checked by AI. '
                        'Confident results are applied automatically; you decide the rest.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      FilledButton.tonalIcon(
                        onPressed: busy
                            ? null
                            : () => act(() async {
                                  final r = await widget.api.checkNow(widget.classId);
                                  changed = true;
                                  notice = 'Checked ${r['checked'] ?? 0} answer(s): ${r['autoAccepted'] ?? 0} accepted, '
                                      '${r['autoRejected'] ?? 0} marked wrong, ${r['needsReview'] ?? 0} need your review.';
                                }),
                        icon: const Icon(Icons.fact_check_outlined),
                        label: Text('Check answers now${queued > 0 ? ' ($queued waiting)' : ''}'),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    Text('Needs your review (${waiting.length})', style: Theme.of(context).textTheme.titleSmall),
                    if (waiting.isEmpty) const Padding(padding: EdgeInsets.all(12), child: Text('Nothing to review.')),
                    for (final r in waiting) reviewCard(r, decide: true),
                    if (decided.isNotEmpty) ...[
                      const Divider(height: 32),
                      Text('Recent decisions', style: Theme.of(context).textTheme.titleSmall),
                      for (final r in decided.take(30)) reviewCard(r, decide: false),
                    ],
                  ],
                ),
              ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context, changed), child: const Text('Close'))],
    );
  }

  Widget reviewCard(Map<String, dynamic> r, {required bool decide}) {
    final name = widget.studentNames['${r['student_id']}'] ?? 'Student';
    final confidence = r['confidence'] == null ? '' : ' · ${((r['confidence'] as num) * 100).round()}% sure';
    final accepted = ['auto_accepted', 'accepted'].contains(r['status']);
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$name · ${(r['classwork'] as Map?)?['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
          Text('${r['question']}'),
          const SizedBox(height: 4),
          Text('Answer key: ${r['expected']}   ·   Student wrote: ${r['response']}'),
          Text(
            '${reviewStatusLabels[r['status']] ?? r['status']}$confidence'
            '${'${r['rationale'] ?? ''}'.isEmpty ? '' : ' — ${r['rationale']}'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (decide || r['status'] != 'superseded')
            Wrap(spacing: 8, children: [
              if (decide || !accepted)
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => act(() async {
                            await widget.api.resolve('${r['id']}', accept: true);
                            changed = true;
                          }),
                  icon: const Icon(Icons.check),
                  label: Text('Accept (+${r['points']})'),
                ),
              if (decide || accepted)
                TextButton.icon(
                  onPressed: busy
                      ? null
                      : () => act(() async {
                            await widget.api.resolve('${r['id']}', accept: false);
                            changed = true;
                          }),
                  icon: const Icon(Icons.close),
                  label: const Text('Mark wrong'),
                ),
            ]),
        ]),
      ),
    );
  }
}
