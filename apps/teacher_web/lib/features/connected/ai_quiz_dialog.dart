import 'dart:convert';

import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

/// "AI drafts, teacher approves": the AI quiz generator. The AI writes a
/// draft; the teacher reviews, edits, regenerates or deletes items, then
/// publishes. Nothing reaches students until the teacher presses Publish.
class AiFailure implements Exception {
  const AiFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class AiQuizApi {
  Future<Map<String, dynamic>> config();
  Future<List<Map<String, dynamic>>> drafts(String classId);
  Future<Map<String, dynamic>> generate(Map<String, dynamic> body);
  Future<Map<String, dynamic>> regenerate(
    String draftId,
    int index,
    List<Map<String, dynamic>> items,
  );
  Future<void> save(String draftId, String title, List<Map<String, dynamic>> items);
  Future<Map<String, dynamic>> publish(
    String draftId,
    String title,
    List<Map<String, dynamic>> items, {
    required bool toStudents,
  });
  Future<void> discard(String draftId);
}

/// Real implementation: Edge Function for model calls, RPCs for draft changes.
class SupabaseAiQuizApi implements AiQuizApi {
  const SupabaseAiQuizApi();
  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    try {
      final r = await EdulearnBackend.client.functions.invoke('ai-api', body: body);
      return Map<String, dynamic>.from(r.data as Map);
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map ? details['message'] : null;
      throw AiFailure(
        message is String && message.isNotEmpty
            ? message
            : 'The AI service could not complete the request. Please try again.',
      );
    }
  }

  Future<Map<String, dynamic>> _rpc(String name, Map<String, dynamic> params) async {
    try {
      return await EdulearnBackend.rpc(name, params);
    } on PostgrestException catch (e) {
      throw AiFailure(
        ['22023', '42501'].contains(e.code) ? e.message : 'Could not save. Check your connection and try again.',
      );
    }
  }

  @override
  Future<Map<String, dynamic>> config() => _invoke({'action': 'config'});
  @override
  Future<List<Map<String, dynamic>>> drafts(String classId) async {
    final rows = await EdulearnBackend.client
        .from('ai_quiz_drafts')
        .select('id,title,items,source,settings,provider,status,created_at')
        .eq('class_id', classId)
        .eq('status', 'draft')
        .order('created_at', ascending: false)
        .limit(20);
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  @override
  Future<Map<String, dynamic>> generate(Map<String, dynamic> body) =>
      _invoke({'action': 'generateQuiz', ...body});
  @override
  Future<Map<String, dynamic>> regenerate(String draftId, int index, List<Map<String, dynamic>> items) =>
      _invoke({'action': 'regenerateItem', 'draftId': draftId, 'index': index, 'items': items});
  @override
  Future<void> save(String draftId, String title, List<Map<String, dynamic>> items) =>
      _rpc('save_ai_quiz_draft', {'draft_id': draftId, 'title': title, 'items': items});
  @override
  Future<Map<String, dynamic>> publish(String draftId, String title, List<Map<String, dynamic>> items,
          {required bool toStudents}) =>
      _rpc('publish_ai_quiz', {
        'draft_id': draftId,
        'title': title,
        'items': items,
        'status': toStudents ? 'published' : 'draft',
        'config': <String, dynamic>{},
      });
  @override
  Future<void> discard(String draftId) => _rpc('discard_ai_quiz_draft', {'draft_id': draftId});
}

const aiTypeLabels = {
  'multipleChoice': 'Multiple choice',
  'trueFalse': 'True / false',
  'identification': 'Identification',
};
const aiDifficulties = ['easy', 'medium', 'hard'];

/// One editable quiz item. Controllers live with the item so edits survive
/// regenerating or deleting other items.
class AiItem {
  AiItem(Map<String, dynamic> json)
      : type = '${json['type']}',
        question = TextEditingController(text: '${json['question'] ?? ''}'),
        choices = [
          for (final c in (json['choices'] as List? ?? const ['', '', '', '']))
            TextEditingController(text: '$c'),
        ],
        correctIndex = (json['correctIndex'] as num?)?.toInt() ?? 0,
        answer = TextEditingController(text: '${json['answer'] ?? ''}'),
        acceptable = TextEditingController(
          text: ((json['acceptable'] as List?) ?? const []).join(', '),
        ),
        explanation = TextEditingController(text: '${json['explanation'] ?? ''}'),
        topic = TextEditingController(text: '${json['topic'] ?? ''}'),
        difficulty = aiDifficulties.contains(json['difficulty']) ? '${json['difficulty']}' : 'medium',
        points = (json['points'] as num?)?.toInt() ?? 1;
  String type;
  final TextEditingController question, answer, acceptable, explanation, topic;
  final List<TextEditingController> choices;
  int correctIndex, points;
  String difficulty;

  Map<String, dynamic> toJson() => {
        'type': type,
        'question': question.text.trim(),
        if (type == 'identification') ...{
          'answer': answer.text.trim(),
          'acceptable': [
            for (final a in acceptable.text.split(',')) if (a.trim().isNotEmpty) a.trim(),
          ],
        } else ...{
          'choices': type == 'trueFalse'
              ? ['True', 'False']
              : [for (final c in choices) if (c.text.trim().isNotEmpty) c.text.trim()],
          'correctIndex': correctIndex,
        },
        'explanation': explanation.text.trim(),
        'topic': topic.text.trim(),
        'difficulty': difficulty,
        'points': points,
      };

  /// Why this item cannot be published yet, or null when it is complete.
  String? problem() {
    if (question.text.trim().length < 5) return 'Write the question.';
    if (type == 'identification') {
      return answer.text.trim().isEmpty ? 'Add the answer key.' : null;
    }
    if (type == 'multipleChoice') {
      final filled = [for (final c in choices) c.text.trim()];
      if (filled.where((c) => c.isNotEmpty).length < 2) return 'Add at least two choices.';
      if (correctIndex >= filled.length || filled[correctIndex].isEmpty) {
        return 'Mark a filled-in choice as correct.';
      }
    }
    return null;
  }

  void dispose() {
    for (final c in [question, answer, acceptable, explanation, topic, ...choices]) {
      c.dispose();
    }
  }
}

/// Opens the generator for [classId]. Returns true when a quiz was published
/// or saved as classwork, so the portal can refresh.
Future<bool?> showAiQuizDialog(
  BuildContext context, {
  required String classId,
  AiQuizApi? api,
  String? lessonDraftId,
  String? lessonTitle,
  String? presetText,
  String? presetTitle,
}) =>
    showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AiQuizDialog(
        classId: classId,
        api: api ?? const SupabaseAiQuizApi(),
        lessonDraftId: lessonDraftId,
        lessonTitle: lessonTitle,
        presetText: presetText,
        presetTitle: presetTitle,
      ),
    );

class AiQuizDialog extends StatefulWidget {
  const AiQuizDialog({
    super.key,
    required this.classId,
    required this.api,
    this.lessonDraftId,
    this.lessonTitle,
    this.presetText,
    this.presetTitle,
  });
  final String classId;
  final AiQuizApi api;

  /// When set, the quiz is drafted from this AI lesson draft's saved text (no re-upload).
  final String? lessonDraftId;
  final String? lessonTitle;

  /// Pre-filled lesson text and title, e.g. a remedial quiz built from class insights.
  final String? presetText, presetTitle;
  @override
  State<AiQuizDialog> createState() => _AiQuizDialogState();
}

enum _Source { file, text, topic }

class _AiQuizDialogState extends State<AiQuizDialog> {
  final title = TextEditingController(), pasted = TextEditingController(), topic = TextEditingController();
  _Source source = _Source.file;
  PlatformFile? file;
  int count = 10;
  final types = <String>{'multipleChoice', 'trueFalse', 'identification'};
  String difficulty = 'mixed';
  bool busy = false, mock = false;
  String? error, notice;
  int? regenerating;
  List<Map<String, dynamic>> saved = [];
  // Review step state.
  Map<String, dynamic>? draft;
  List<AiItem> items = [];

  @override
  void initState() {
    super.initState();
    if (widget.presetText != null) {
      source = _Source.text;
      pasted.text = widget.presetText!;
    }
    if (widget.presetTitle != null) title.text = widget.presetTitle!;
    widget.api.config().then((c) {
      if (mounted) setState(() => mock = c['mock'] == true);
    }, onError: (_) {});
    widget.api.drafts(widget.classId).then((d) {
      if (mounted) setState(() => saved = d);
    }, onError: (_) {});
  }

  @override
  void dispose() {
    for (final c in [title, pasted, topic]) {
      c.dispose();
    }
    for (final i in items) {
      i.dispose();
    }
    super.dispose();
  }

  Future<void> run(Future<void> Function() op) async {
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

  void openDraft(Map<String, dynamic> d, {String? note}) {
    for (final i in items) {
      i.dispose();
    }
    setState(() {
      draft = d;
      title.text = '${d['title'] ?? ''}';
      items = [for (final i in (d['items'] as List)) AiItem(Map<String, dynamic>.from(i as Map))];
      notice = note;
    });
  }

  Future<void> pickFile() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx', 'txt'],
      withData: true,
    );
    final f = picked?.files.single;
    if (f == null || f.bytes == null) return;
    if (f.size == 0 || f.size > 10 * 1024 * 1024) {
      setState(() => error = 'Choose a PDF, DOCX or TXT file up to 10 MB.');
      return;
    }
    setState(() {
      file = f;
      error = null;
    });
  }

  String? setupProblem() {
    if (types.isEmpty) return 'Choose at least one question type.';
    if (widget.lessonDraftId != null) return null;
    return switch (source) {
      _Source.file when file == null => 'Choose a lesson file first.',
      _Source.text when pasted.text.trim().length < 80 => 'Paste at least a paragraph of lesson text.',
      _Source.topic when topic.text.trim().length < 3 => 'Type a topic.',
      _ => null,
    };
  }

  Future<void> generate() async {
    final problem = setupProblem();
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    await run(() async {
      final result = await widget.api.generate({
        'classId': widget.classId,
        'title': title.text.trim(),
        'count': count,
        'types': types.toList(),
        'difficulty': difficulty,
        'source': widget.lessonDraftId != null
            ? {'kind': 'lessonDraft', 'draftId': widget.lessonDraftId}
            : switch (source) {
          _Source.file => {
              'kind': 'file',
              'fileName': file!.name,
              'contentType': switch (file!.extension?.toLowerCase()) {
                'pdf' => 'application/pdf',
                'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                _ => 'text/plain',
              },
              'base64': base64Encode(file!.bytes!),
            },
          _Source.text => {'kind': 'text', 'text': pasted.text.trim()},
          _Source.topic => {'kind': 'topic', 'topic': topic.text.trim()},
        },
      });
      openDraft(Map<String, dynamic>.from(result['draft'] as Map), note: result['notice'] as String?);
    });
  }

  Future<void> regenerate(int index) async {
    setState(() => regenerating = index);
    await run(() async {
      final r = await widget.api.regenerate(
        '${draft!['id']}',
        index,
        [for (final i in items) i.toJson()],
      );
      final fresh = AiItem(Map<String, dynamic>.from(r['item'] as Map));
      setState(() {
        items[index].dispose();
        items[index] = fresh;
      });
    });
    if (mounted) setState(() => regenerating = null);
  }

  String? reviewProblem() {
    if (title.text.trim().isEmpty) return 'Give the quiz a title.';
    if (items.isEmpty) return 'Keep at least one item.';
    for (var i = 0; i < items.length; i++) {
      final p = items[i].problem();
      if (p != null) return 'Item ${i + 1}: $p';
    }
    return null;
  }

  Future<void> publish({required bool toStudents}) async {
    final problem = reviewProblem();
    if (problem != null) {
      setState(() => error = problem);
      return;
    }
    await run(() async {
      await widget.api.publish(
        '${draft!['id']}',
        title.text.trim(),
        [for (final i in items) i.toJson()],
        toStudents: toStudents,
      );
      if (mounted) Navigator.pop(context, true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final reviewing = draft != null;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(horizontal: narrow ? 12 : 40, vertical: 24),
      // Wraps instead of overflowing on phones and with large text.
      title: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Icon(Icons.auto_awesome_outlined),
          Text(reviewing ? 'Review AI draft' : 'Generate quiz with AI'),
          if (mock)
            const Tooltip(
              message: 'No AI key is configured, so practice drafts are generated offline.',
              child: Chip(label: Text('Practice mode')),
            ),
        ],
      ),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(child: reviewing ? reviewStep() : setupStep()),
      ),
      actions: reviewing ? reviewActions() : setupActions(),
    );
  }

  Widget banner(String text, {required bool isError}) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isError ? Colors.red.shade50 : Colors.amber.shade50,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(text, style: TextStyle(color: isError ? Colors.red.shade900 : Colors.brown.shade800)),
      );

  Widget setupStep() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (error != null) banner(error!, isError: true),
          const Text('The AI writes a draft. You review and edit every item before anything reaches students.'),
          const SizedBox(height: 16),
          if (widget.lessonDraftId != null)
            ListTile(
              leading: const Icon(Icons.menu_book_outlined),
              title: Text('From lesson: ${widget.lessonTitle ?? 'uploaded lesson'}'),
              subtitle: const Text('Uses the text already extracted from your upload.'),
            )
          else ...[
          if (saved.isNotEmpty) ...[
            Text('Continue a saved draft', style: Theme.of(context).textTheme.titleSmall),
            for (final d in saved.take(5))
              ListTile(
                dense: true,
                leading: const Icon(Icons.edit_note),
                title: Text('${d['title']}'),
                subtitle: Text('${(d['items'] as List).length} items'),
                trailing: TextButton(onPressed: busy ? null : () => openDraft(d), child: const Text('Open')),
              ),
            const Divider(height: 24),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (value, icon, label) in const [
                (_Source.file, Icons.upload_file, 'Upload lesson'),
                (_Source.text, Icons.notes, 'Paste text'),
                (_Source.topic, Icons.lightbulb_outline, 'Topic'),
              ])
                ChoiceChip(
                  avatar: Icon(icon, size: 18),
                  label: Text(label),
                  selected: source == value,
                  onSelected: busy ? null : (_) => setState(() => source = value),
                ),
            ],
          ),
          const SizedBox(height: 12),
          switch (source) {
            _Source.file => Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: busy ? null : pickFile,
                    icon: const Icon(Icons.attach_file),
                    label: const Text('Choose PDF, DOCX or TXT'),
                  ),
                  Text(file?.name ?? 'No file chosen', overflow: TextOverflow.ellipsis),
                ],
              ),
            _Source.text => TextField(
                controller: pasted,
                minLines: 5,
                maxLines: 10,
                decoration: const InputDecoration(labelText: 'Lesson text', border: OutlineInputBorder()),
              ),
            _Source.topic => TextField(
                controller: topic,
                decoration: const InputDecoration(
                  labelText: 'Topic',
                  hintText: 'e.g. Mga anyong lupa sa Pilipinas',
                  border: OutlineInputBorder(),
                ),
              ),
          },
          ],
          const SizedBox(height: 12),
          TextField(
            controller: title,
            decoration: const InputDecoration(labelText: 'Quiz title (optional)', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: DropdownButton<int>(
                isExpanded: true,
                value: count,
                items: [for (final n in [5, 10, 15, 20, 25, 30]) DropdownMenuItem(value: n, child: Text('$n items'))],
                onChanged: busy ? null : (v) => setState(() => count = v!),
              )),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: DropdownButton<String>(
                isExpanded: true,
                value: difficulty,
                items: const [
                  DropdownMenuItem(value: 'mixed', child: Text('Mixed difficulty')),
                  DropdownMenuItem(value: 'easy', child: Text('Easy')),
                  DropdownMenuItem(value: 'medium', child: Text('Medium')),
                  DropdownMenuItem(value: 'hard', child: Text('Hard')),
                ],
                onChanged: busy ? null : (v) => setState(() => difficulty = v!),
              )),
              for (final t in aiTypeLabels.entries)
                FilterChip(
                  label: Text(t.value),
                  selected: types.contains(t.key),
                  onSelected: busy
                      ? null
                      : (on) => setState(() => on ? types.add(t.key) : types.remove(t.key)),
                ),
            ],
          ),
          if (busy) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text('Drafting questions… this can take up to a minute.'),
          ],
        ],
      );

  List<Widget> setupActions() => [
        TextButton(onPressed: busy ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton.icon(
          onPressed: busy ? null : generate,
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Generate draft'),
        ),
      ];

  Widget reviewStep() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (error != null) banner(error!, isError: true),
          if (notice != null) banner(notice!, isError: false),
          TextField(
            controller: title,
            decoration: const InputDecoration(labelText: 'Quiz title', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 8),
          Text(
            'Check every item. Edit the wording, fix the answer key, regenerate or delete items, then publish.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          for (var i = 0; i < items.length; i++) itemCard(i),
          if (items.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('All items were deleted.')),
        ],
      );

  Widget itemCard(int index) {
    final item = items[index];
    final border = const OutlineInputBorder();
    return Card(
      key: ObjectKey(item),
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Item ${index + 1}', style: const TextStyle(fontWeight: FontWeight.w700)),
                ConstrainedBox(constraints: const BoxConstraints(maxWidth: 190), child: DropdownButton<String>(
                  isExpanded: true,
                  value: item.type,
                  items: [for (final t in aiTypeLabels.entries) DropdownMenuItem(value: t.key, child: Text(t.value))],
                  onChanged: busy ? null : (v) => setState(() => item.type = v!),
                )),
                ConstrainedBox(constraints: const BoxConstraints(maxWidth: 120), child: DropdownButton<String>(
                  isExpanded: true,
                  value: item.difficulty,
                  items: [for (final d in aiDifficulties) DropdownMenuItem(value: d, child: Text(d))],
                  onChanged: busy ? null : (v) => setState(() => item.difficulty = v!),
                )),
                if (regenerating == index)
                  const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                TextButton.icon(
                  onPressed: busy ? null : () => regenerate(index),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text('Regenerate item ${index + 1}'),
                ),
                IconButton(
                  tooltip: 'Delete item ${index + 1}',
                  onPressed: busy
                      ? null
                      : () => setState(() {
                            items.removeAt(index).dispose();
                          }),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            TextField(
              controller: item.question,
              maxLines: null,
              decoration: InputDecoration(labelText: 'Question ${index + 1}', border: border),
            ),
            const SizedBox(height: 8),
            if (item.type == 'identification') ...[
              TextField(controller: item.answer, decoration: InputDecoration(labelText: 'Answer key', border: border)),
              const SizedBox(height: 8),
              TextField(
                controller: item.acceptable,
                decoration: InputDecoration(labelText: 'Also accept (comma-separated)', border: border),
              ),
            ] else if (item.type == 'trueFalse')
              RadioGroup<int>(
                groupValue: item.correctIndex.clamp(0, 1),
                onChanged: (v) => setState(() => item.correctIndex = v!),
                child: Wrap(spacing: 16, children: [
                  for (final (i, label) in [(0, 'True'), (1, 'False')])
                    Row(mainAxisSize: MainAxisSize.min, children: [Radio<int>(value: i), Text(label)]),
                ]),
              )
            else ...[
              RadioGroup<int>(
                groupValue: item.correctIndex,
                onChanged: (v) => setState(() => item.correctIndex = v!),
                child: Column(children: [
                  for (var c = 0; c < item.choices.length; c++)
                    Row(children: [
                      Radio<int>(value: c),
                      Expanded(
                        child: TextField(
                          controller: item.choices[c],
                          decoration: InputDecoration(isDense: true, labelText: 'Choice ${String.fromCharCode(65 + c)}'),
                        ),
                      ),
                    ]),
                ]),
              ),
              if (item.choices.length < 6)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => item.choices.add(TextEditingController())),
                    child: const Text('Add choice'),
                  ),
                ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: item.explanation,
              maxLines: null,
              decoration: InputDecoration(labelText: 'Explanation shown when a learner misses it', border: border),
            ),
            const SizedBox(height: 8),
            TextField(controller: item.topic, decoration: InputDecoration(labelText: 'Topic tag', border: border)),
          ],
        ),
      ),
    );
  }

  List<Widget> reviewActions() => [
        TextButton(
          onPressed: busy
              ? null
              : () => run(() async {
                    await widget.api.discard('${draft!['id']}');
                    if (mounted) Navigator.pop(context, false);
                  }),
          child: const Text('Discard draft'),
        ),
        OutlinedButton(
          onPressed: busy
              ? null
              : () => run(() async {
                    await widget.api.save('${draft!['id']}', title.text.trim(), [for (final i in items) i.toJson()]);
                    if (mounted) Navigator.pop(context, false);
                  }),
          child: const Text('Save draft and close'),
        ),
        OutlinedButton(
          onPressed: busy ? null : () => publish(toStudents: false),
          child: const Text('Save as unpublished classwork'),
        ),
        FilledButton.icon(
          onPressed: busy ? null : () => publish(toStudents: true),
          icon: const Icon(Icons.publish),
          label: const Text('Publish to students'),
        ),
      ];
}
