import 'dart:math';

import 'package:edulearn_backend/edulearn_backend.dart';
import 'package:edulearn_ui/edulearn_ui.dart';
import 'package:flutter/material.dart';

import 'portal_widgets.dart';

/// Server calls used by [ClassCommentsCard]; replaceable in tests.
class CommentsApi {
  const CommentsApi();
  Future<List<Map<String, dynamic>>> list(String classId) async {
    final raw = await EdulearnBackend.client.rpc('list_class_comments',
        params: {'target_class': classId, 'max_count': 100});
    return [for (final r in raw as List) Map<String, dynamic>.from(r as Map)];
  }

  Future<void> post(String classId, String body, String clientId) => EdulearnBackend.client.rpc(
      'post_class_comment', params: {'target_class': classId, 'body': body, 'client_id': clientId});
  Future<void> remove(String commentId) =>
      EdulearnBackend.client.rpc('delete_class_comment', params: {'comment_id': commentId});
}

String _clientId() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

String _problem(Object e) => e is PostgrestException && ['22023', '53400', '42501'].contains(e.code)
    ? e.message
    : 'Could not reach the server. Check your connection and try again.';

/// Comments students and the teacher post in a class (#6). Only this class's
/// students, its teacher and admins can read them; the server enforces it.
class ClassCommentsCard extends StatefulWidget {
  const ClassCommentsCard({super.key, required this.classId, this.revision, this.api = const CommentsApi()});
  final String classId;
  final Object? revision;
  final CommentsApi api;
  @override
  State<ClassCommentsCard> createState() => _ClassCommentsCardState();
}

class _ClassCommentsCardState extends State<ClassCommentsCard> {
  final controller = TextEditingController();
  List<Map<String, dynamic>> comments = const [];
  String clientId = _clientId();
  bool loading = true, sending = false;
  String? loadError, postError;
  int turn = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void didUpdateWidget(ClassCommentsCard old) {
    super.didUpdateWidget(old);
    if (old.classId != widget.classId) {
      controller.clear();
      clientId = _clientId();
      comments = const [];
      postError = null;
    }
    if (old.classId != widget.classId || !identical(old.revision, widget.revision)) load();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final mine = ++turn;
    setState(() {
      loading = comments.isEmpty;
      loadError = null;
    });
    try {
      final next = await widget.api.list(widget.classId);
      if (!mounted || mine != turn) return;
      setState(() {
        comments = next;
        loading = false;
      });
    } catch (e) {
      if (!mounted || mine != turn) return;
      setState(() {
        loading = false;
        loadError = 'Could not load class comments. Use Refresh to try again.';
      });
    }
  }

  Future<void> send() async {
    final text = controller.text.trim();
    if (text.isEmpty) {
      setState(() => postError = 'Write a comment first.');
      return;
    }
    setState(() {
      sending = true;
      postError = null;
    });
    try {
      await widget.api.post(widget.classId, text, clientId);
      controller.clear();
      clientId = _clientId();
      await load();
    } catch (e) {
      if (mounted) setState(() => postError = 'Not posted. ${_problem(e)}');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> remove(Map<String, dynamic> c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Remove comment?'),
        content: Text('“${c['body']}” by ${c['authorName']} will be removed for everyone in the class.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Remove')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await widget.api.remove('${c['id']}');
      await load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_problem(e))));
      }
    }
  }

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Class comments',
    icon: Icons.forum_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        TextField(
          key: const Key('teacher-comment-field'),
          controller: controller,
          enabled: !sending,
          minLines: 1,
          maxLines: 4,
          maxLength: 1000,
          decoration: InputDecoration(
            labelText: 'Reply to the class',
            helperText: 'Students in this class and you can see these comments.',
            errorText: postError,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) {
            if (postError != null) setState(() => postError = null);
          },
        ),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            key: const Key('teacher-comment-post'),
            onPressed: sending ? null : send,
            icon: const Icon(Icons.send_rounded, size: 18),
            label: Text(sending ? 'Posting…' : 'Post comment'),
          ),
        ),
        const SizedBox(height: 8),
        if (loading)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (loadError != null)
          QuietNote(loadError!)
        else if (comments.isEmpty)
          const QuietNote('No comments yet. Students can comment from the Stream tab in the app.')
        else
          DividedList([
            for (final c in comments)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ToneIcon(
                      c['authorRole'] == 'student' ? Icons.person_outline : Icons.school_outlined,
                      tone: c['authorRole'] == 'student' ? Tone.blue : Tone.green,
                      circle: true,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${c['authorName']}${c['authorRole'] == 'student' ? '' : c['authorRole'] == 'teacher' ? ' · Teacher' : ' · Admin'}',
                            style: AppText.itemTitle,
                          ),
                          if (c['postedAt'] is num)
                            Text(() {
                              final d = DateTime.fromMillisecondsSinceEpoch((c['postedAt'] as num).toInt());
                              return '${shortDate(d)} · ${timeOf(d)}';
                            }(), style: AppText.meta),
                          const SizedBox(height: 6),
                          SelectableText('${c['body']}', style: AppText.body.copyWith(height: 1.5)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove comment by ${c['authorName']}',
                      onPressed: () => remove(c),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    ),
                  ],
                ),
              ),
          ]),
      ],
    ),
  );
}
