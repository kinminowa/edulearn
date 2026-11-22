import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:flutter/material.dart';

import 'ai_quiz_dialog.dart' show AiFailure;

/// Class insights from real records (no AI needed): who is inactive, which
/// topics are weak, which items most learners missed. The AI weekly summary is
/// a draft the teacher approves; the AI only ever sees anonymous labels.
abstract class ClassInsightsApi {
  Future<Map<String, dynamic>> stats(String classId);
  Future<Map<String, dynamic>?> latestSummary(String classId);
  Future<Map<String, dynamic>> generateSummary(String classId);
  Future<void> decide(String summaryId, {required bool approve});
}

class SupabaseClassInsightsApi implements ClassInsightsApi {
  const SupabaseClassInsightsApi();
  @override
  Future<Map<String, dynamic>> stats(String classId) =>
      EdulearnBackend.rpc('class_insights', {'class_id': classId, 'inactive_days': 7});
  @override
  Future<Map<String, dynamic>?> latestSummary(String classId) async {
    final rows = await EdulearnBackend.client
        .from('ai_class_summaries')
        .select('id,insight,status,generated_by,week_start,created_at')
        .eq('class_id', classId)
        .neq('status', 'dismissed')
        .order('created_at', ascending: false)
        .limit(1);
    return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
  }

  @override
  Future<Map<String, dynamic>> generateSummary(String classId) async {
    try {
      final r = await EdulearnBackend.client.functions.invoke('ai-api', body: {'action': 'classInsights', 'classId': classId});
      return Map<String, dynamic>.from((r.data as Map)['summary'] as Map);
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map ? details['message'] : null;
      throw AiFailure(message is String ? message : 'The summary could not be generated.');
    }
  }

  @override
  Future<void> decide(String summaryId, {required bool approve}) =>
      EdulearnBackend.rpc('decide_class_summary', {'summary_id': summaryId, 'approve': approve});
}

/// Lesson-like text for a remedial quiz: the weak topics plus every
/// most-missed item with its explanation.
String remedialSource(Map<String, dynamic> stats) {
  final topics = [for (final t in (stats['weakTopics'] as List? ?? const [])) '${(t as Map)['topic']}'];
  final missed = [for (final m in (stats['missedItems'] as List? ?? const [])) Map<String, dynamic>.from(m as Map)];
  return [
    if (topics.isNotEmpty) 'This review covers the topics learners found hardest: ${topics.join(', ')}.',
    for (final m in missed)
      '${m['question']} ${'${m['explanation'] ?? ''}'.trim().isEmpty ? '' : '${m['explanation']}'}'.trim(),
  ].join('\n');
}

class ClassInsightsPanel extends StatefulWidget {
  const ClassInsightsPanel({
    super.key,
    required this.classId,
    required this.onRemedialQuiz,
    this.api = const SupabaseClassInsightsApi(),
  });
  final String classId;
  final void Function(String sourceText, String title) onRemedialQuiz;
  final ClassInsightsApi api;
  @override
  State<ClassInsightsPanel> createState() => _ClassInsightsPanelState();
}

class _ClassInsightsPanelState extends State<ClassInsightsPanel> {
  Map<String, dynamic>? stats, summary;
  bool loading = true, busy = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final s = await widget.api.stats(widget.classId);
      final latest = await widget.api.latestSummary(widget.classId);
      if (mounted) {
        setState(() {
          stats = s;
          summary = latest;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load class insights.');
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
    } on AiFailure catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) setState(() => error = 'Something went wrong. Please try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget chip(String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(10)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          Text(label),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final weak = [for (final t in (s?['weakTopics'] as List? ?? const [])) Map<String, dynamic>.from(t as Map)];
    final missed = [for (final m in (s?['missedItems'] as List? ?? const [])) Map<String, dynamic>.from(m as Map)];
    final inactive = [for (final l in (s?['inactive'] as List? ?? const [])) Map<String, dynamic>.from(l as Map)];
    final insight = summary == null ? null : Map<String, dynamic>.from(summary!['insight'] as Map);
    final textTheme = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: loading
            ? const Center(child: CircularProgressIndicator())
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const Icon(Icons.insights_outlined),
                  Text('Class insights', style: textTheme.titleMedium),
                  TextButton.icon(onPressed: busy ? null : () => act(load), icon: const Icon(Icons.refresh), label: const Text('Refresh insights')),
                ]),
                if (error != null) Text(error!, style: TextStyle(color: Colors.red.shade800)),
                if (s != null) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 12, runSpacing: 8, children: [
                    chip('active in the last 7 days', '${s['activeLast7Days']} of ${s['students']}'),
                    chip('average game XP', '${s['averageXp']}'),
                    chip('inactive learners', '${inactive.length}'),
                  ]),
                  const SizedBox(height: 16),
                  Text('Topics learners are struggling with', style: textTheme.titleSmall),
                  if (weak.isEmpty) const Text('No weak topics yet — keep assigning quizzes to see patterns.'),
                  for (final t in weak)
                    Text('• ${t['topic']}: ${((t['accuracy'] as num) * 100).round()}% correct (${t['attempts']} answers)'),
                  const SizedBox(height: 12),
                  Text('Items most learners missed', style: textTheme.titleSmall),
                  if (missed.isEmpty) const Text('No item was missed by half the class.'),
                  for (final m in missed)
                    Text('• ${m['question']} — ${((m['missRate'] as num) * 100).round()}% missed (${m['title']})'),
                  const SizedBox(height: 12),
                  Text('Inactive learners (no play in ${s['inactiveDays']} days)', style: textTheme.titleSmall),
                  if (inactive.isEmpty) const Text('Everyone has been active this week.'),
                  for (final l in inactive)
                    Text('• ${l['name']} — ${l['daysIdle'] == null ? 'no activity yet' : '${l['daysIdle']} days idle'}'),
                  const SizedBox(height: 16),
                  Wrap(spacing: 12, runSpacing: 8, children: [
                    FilledButton.icon(
                      onPressed: busy || (weak.isEmpty && missed.isEmpty)
                          ? null
                          : () => widget.onRemedialQuiz(
                                remedialSource(s),
                                'Remedial: ${weak.isEmpty ? 'missed items' : weak.map((t) => t['topic']).take(3).join(', ')}',
                              ),
                      icon: const Icon(Icons.healing_outlined),
                      label: const Text('Generate remedial quiz on weak topics'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => act(() async {
                                final created = await widget.api.generateSummary(widget.classId);
                                if (mounted) setState(() => summary = created);
                              }),
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: const Text('Generate weekly summary'),
                    ),
                  ]),
                ],
                if (insight != null) ...[
                  const Divider(height: 32),
                  Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(
                      'Weekly summary · ${summary!['status'] == 'approved' ? 'approved' : 'draft for your review'}'
                      '${summary!['generated_by'] == 'schedule' ? ' (made automatically on Monday)' : ''}',
                      style: textTheme.titleSmall,
                    ),
                    if (summary!['status'] == 'draft') ...[
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => act(() async {
                                  await widget.api.decide('${summary!['id']}', approve: false);
                                  if (mounted) setState(() => summary = null);
                                }),
                        child: const Text('Dismiss'),
                      ),
                      FilledButton(
                        onPressed: busy
                            ? null
                            : () => act(() async {
                                  await widget.api.decide('${summary!['id']}', approve: true);
                                  if (mounted) setState(() => summary = {...summary!, 'status': 'approved'});
                                }),
                        child: const Text('Approve'),
                      ),
                    ],
                  ]),
                  Text('${insight['summary'] ?? ''}'),
                  for (final h in (insight['highlights'] as List? ?? const [])) Text('• $h'),
                  if ((insight['recommendations'] as List? ?? const []).isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('Suggested next steps', style: textTheme.labelLarge),
                    for (final r in insight['recommendations'] as List) Text('→ $r'),
                  ],
                ],
              ]),
      ),
    );
  }
}
