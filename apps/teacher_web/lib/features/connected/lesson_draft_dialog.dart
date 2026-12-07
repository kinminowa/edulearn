import 'dart:async';
import 'dart:convert';

import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'ai_quiz_dialog.dart' show AiFailure;

/// Smart lesson upload: the AI drafts a title, summary, objectives, key terms
/// and sections from a PDF/DOCX/TXT or pasted text. The teacher edits and
/// publishes it as a normal lesson; the same text can then feed a quiz.
abstract class AiLessonApi {
  Future<Map<String, dynamic>> draft(String classId, Map<String, dynamic> source);
  Future<void> save(String draftId, Map<String, dynamic> lesson);
  Future<Map<String, dynamic>> publish(String draftId, Map<String, dynamic> lesson, {required bool toStudents});
  Future<void> discard(String draftId);
}

class SupabaseAiLessonApi implements AiLessonApi {
  const SupabaseAiLessonApi();
  @override
  Future<Map<String, dynamic>> draft(String classId, Map<String, dynamic> source) async {
    try {
      final r = await EdulearnBackend.client.functions.invoke(
        'ai-api',
        body: {'action': 'draftLesson', 'classId': classId, 'source': source},
      ).timeout(const Duration(seconds: 110));
      return Map<String, dynamic>.from(r.data as Map);
    } on TimeoutException {
      throw const AiFailure(
        'Drafting took too long. No lesson was published. Try a shorter PDF, DOCX or TXT file, or paste the lesson text.',
      );
    } on FunctionException catch (e) {
      final details = e.details;
      final message = details is Map ? details['message'] : null;
      throw AiFailure(message is String && message.isNotEmpty ? message : 'The lesson could not be drafted. Please try again.');
    }
  }

  Future<Map<String, dynamic>> _rpc(String name, Map<String, dynamic> params) async {
    try {
      return await EdulearnBackend.rpc(name, params);
    } on PostgrestException catch (e) {
      throw AiFailure(['22023', '42501'].contains(e.code) ? e.message : 'Could not save. Check your connection and try again.');
    }
  }

  @override
  Future<void> save(String draftId, Map<String, dynamic> lesson) =>
      _rpc('save_ai_lesson_draft', {'draft_id': draftId, 'lesson': lesson});
  @override
  Future<Map<String, dynamic>> publish(String draftId, Map<String, dynamic> lesson, {required bool toStudents}) =>
      _rpc('publish_ai_lesson', {'draft_id': draftId, 'lesson': lesson, 'status': toStudents ? 'published' : 'draft'});
  @override
  Future<void> discard(String draftId) => _rpc('discard_ai_lesson_draft', {'draft_id': draftId});
}

/// What the dialog returns: whether something was published, and the lesson
/// draft to build a quiz from when the teacher asked for one.
class LessonDialogResult {
  const LessonDialogResult({required this.changed, this.quizFromDraftId, this.lessonTitle});
  final bool changed;
  final String? quizFromDraftId, lessonTitle;
}

Future<LessonDialogResult?> showLessonDraftDialog(BuildContext context, {required String classId, AiLessonApi? api}) =>
    showDialog<LessonDialogResult>(
      context: context,
      barrierDismissible: false,
      builder: (_) => LessonDraftDialog(classId: classId, api: api ?? const SupabaseAiLessonApi()),
    );

class LessonDraftDialog extends StatefulWidget {
  const LessonDraftDialog({super.key, required this.classId, required this.api});
  final String classId;
  final AiLessonApi api;
  @override
  State<LessonDraftDialog> createState() => _LessonDraftDialogState();
}

class _Section {
  _Section(String heading, String body)
      : heading = TextEditingController(text: heading),
        body = TextEditingController(text: body);
  final TextEditingController heading, body;
  void dispose() {
    heading.dispose();
    body.dispose();
  }
}

class _LessonDraftDialogState extends State<LessonDraftDialog> {
  final pasted = TextEditingController(), title = TextEditingController(), summary = TextEditingController();
  final objectives = TextEditingController(), terms = TextEditingController();
  List<_Section> sections = [];
  bool usePaste = false, busy = false;
  PlatformFile? file;
  String? error, notice, draftId;

  @override
  void dispose() {
    for (final c in [pasted, title, summary, objectives, terms]) {
      c.dispose();
    }
    for (final s in sections) {
      s.dispose();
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

  Future<void> pick() async {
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

  Future<void> generate() async {
    if (!usePaste && file == null) {
      setState(() => error = 'Choose a lesson file first.');
      return;
    }
    if (usePaste && pasted.text.trim().length < 80) {
      setState(() => error = 'Paste at least a paragraph of lesson text.');
      return;
    }
    await run(() async {
      final r = await widget.api.draft(
        widget.classId,
        usePaste
            ? {'kind': 'text', 'text': pasted.text.trim()}
            : {
                'kind': 'file',
                'fileName': file!.name,
                'contentType': switch (file!.extension?.toLowerCase()) {
                  'pdf' => 'application/pdf',
                  'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                  _ => 'text/plain',
                },
                'base64': base64Encode(file!.bytes!),
              },
      );
      final d = Map<String, dynamic>.from(r['draft'] as Map);
      final lesson = Map<String, dynamic>.from(d['draft'] as Map);
      setState(() {
        draftId = '${d['id']}';
        notice = r['notice'] as String?;
        title.text = '${lesson['title'] ?? ''}';
        summary.text = '${lesson['summary'] ?? ''}';
        objectives.text = ((lesson['objectives'] as List?) ?? const []).join('\n');
        terms.text = [
          for (final k in (lesson['keyTerms'] as List?) ?? const [])
            '${(k as Map)['term']} — ${k['definition'] ?? ''}'.trim(),
        ].join('\n');
        sections = [
          for (final s in (lesson['sections'] as List?) ?? const [])
            _Section('${(s as Map)['heading'] ?? ''}', '${s['body'] ?? ''}'),
        ];
      });
    });
  }

  Map<String, dynamic> lesson() => {
        'title': title.text.trim(),
        'summary': summary.text.trim(),
        'objectives': [for (final o in objectives.text.split('\n')) if (o.trim().isNotEmpty) o.trim()],
        'keyTerms': [
          for (final line in terms.text.split('\n'))
            if (line.trim().isNotEmpty)
              {
                'term': line.split('—').first.trim(),
                'definition': line.contains('—') ? line.substring(line.indexOf('—') + 1).trim() : '',
              },
        ],
        'sections': [
          for (final s in sections)
            if (s.body.text.trim().isNotEmpty) {'heading': s.heading.text.trim(), 'body': s.body.text.trim()},
        ],
      };

  Future<void> publish({required bool thenQuiz}) async {
    if (title.text.trim().isEmpty) {
      setState(() => error = 'Give the lesson a title.');
      return;
    }
    await run(() async {
      await widget.api.publish(draftId!, lesson(), toStudents: true);
      if (mounted) {
        Navigator.pop(
          context,
          LessonDialogResult(changed: true, quizFromDraftId: thenQuiz ? draftId : null, lessonTitle: title.text.trim()),
        );
      }
    });
  }

  Widget field(TextEditingController c, String label, {int lines = 1}) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: TextField(
          controller: c,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 6,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final reviewing = draftId != null;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(horizontal: narrow ? 12 : 40, vertical: 24),
      title: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        const Icon(Icons.auto_awesome_outlined),
        Text(reviewing ? 'Review lesson draft' : 'Smart lesson upload'),
      ]),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 8),
                  color: Colors.red.shade50,
                  child: Text(error!, style: TextStyle(color: Colors.red.shade900)),
                ),
              if (notice != null)
                Container(
                  padding: const EdgeInsets.all(12),
                  color: Colors.amber.shade50,
                  child: Text(notice!),
                ),
              if (!reviewing) ...[
                const Text('Upload a lesson. The AI drafts a title, summary, objectives, key terms and sections for you to review.'),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final (paste, icon, label) in const [
                    (false, Icons.upload_file, 'Upload file'),
                    (true, Icons.notes, 'Paste text'),
                  ])
                    ChoiceChip(
                      avatar: Icon(icon, size: 18),
                      label: Text(label),
                      selected: usePaste == paste,
                      onSelected: busy ? null : (_) => setState(() => usePaste = paste),
                    ),
                ]),
                const SizedBox(height: 12),
                if (usePaste)
                  field(pasted, 'Lesson text', lines: 6)
                else
                  Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    OutlinedButton.icon(
                      onPressed: busy ? null : pick,
                      icon: const Icon(Icons.attach_file),
                      label: const Text('Choose PDF, DOCX or TXT'),
                    ),
                    Text(file?.name ?? 'No file chosen', overflow: TextOverflow.ellipsis),
                  ]),
                if (busy) ...[
                  const SizedBox(height: 16),
                  const LinearProgressIndicator(),
                  const SizedBox(height: 8),
                  const Text('Reading the file and preparing a draft. This can take up to two minutes.'),
                ],
              ] else ...[
                field(title, 'Lesson title'),
                field(summary, 'Summary', lines: 3),
                field(objectives, 'Learning objectives (one per line)', lines: 3),
                field(terms, 'Key terms (term — definition, one per line)', lines: 3),
                for (var i = 0; i < sections.length; i++)
                  Card(
                    key: ObjectKey(sections[i]),
                    margin: const EdgeInsets.only(top: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(children: [
                        Row(children: [
                          Expanded(
                            child: TextField(
                              controller: sections[i].heading,
                              decoration: InputDecoration(labelText: 'Section ${i + 1} heading'),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Remove section ${i + 1}',
                            onPressed: () => setState(() => sections.removeAt(i).dispose()),
                            icon: const Icon(Icons.delete_outline),
                          ),
                        ]),
                        TextField(
                          controller: sections[i].body,
                          minLines: 3,
                          maxLines: 12,
                          decoration: InputDecoration(labelText: 'Section ${i + 1} content'),
                        ),
                      ]),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: reviewing
          ? [
              TextButton(
                onPressed: busy
                    ? null
                    : () {
                        final navigator = Navigator.of(context);
                        run(() async {
                          await widget.api.discard(draftId!);
                          if (mounted) navigator.pop(const LessonDialogResult(changed: false));
                        });
                      },
                child: const Text('Discard'),
              ),
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () {
                        final navigator = Navigator.of(context);
                        run(() async {
                          await widget.api.save(draftId!, lesson());
                          if (mounted) navigator.pop(const LessonDialogResult(changed: false));
                        });
                      },
                child: const Text('Save draft'),
              ),
              OutlinedButton(
                onPressed: busy ? null : () => publish(thenQuiz: false),
                child: const Text('Publish lesson'),
              ),
              FilledButton.icon(
                onPressed: busy ? null : () => publish(thenQuiz: true),
                icon: const Icon(Icons.quiz_outlined),
                label: const Text('Publish and make a quiz'),
              ),
            ]
          : [
              TextButton(onPressed: busy ? null : () => Navigator.pop(context), child: const Text('Cancel')),
              FilledButton.icon(
                onPressed: busy ? null : generate,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Draft lesson'),
              ),
            ],
    );
  }
}
