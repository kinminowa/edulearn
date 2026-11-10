import 'dart:math';
import 'package:flutter/material.dart';
import '../../core/firebase_backend.dart';
import 'connected_classroom.dart' show classroomRows;

/// A random v4 UUID. One is kept per draft so a retried post is stored once.
String newClientId([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

String commentTime(Object? value) {
  if (value is! num) return '';
  // School time (UTC+8), like deadlines.
  final d = DateTime.fromMillisecondsSinceEpoch(value.toInt(), isUtc: true)
      .add(const Duration(hours: 8));
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '${months[d.month - 1]} ${d.day}, $hour:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

typedef PostComment = Future<Map<String, dynamic>> Function(String body, String clientId);

Future<Map<String, dynamic>> postClassComment(String body, String clientId) =>
    FirebaseBackend.call('postClassComment', {'body': body, 'clientId': clientId});

/// Class comments on the Stream tab: everyone in the class (students and the
/// teacher) can read and post. The list comes from the classroom refresh.
class ClassComments extends StatefulWidget {
  const ClassComments({
    super.key,
    required this.comments,
    required this.onPosted,
    this.post = postClassComment,
    this.enabled = true,
  });
  final Object? comments;
  final Future<void> Function() onPosted;
  final PostComment post;
  final bool enabled;
  @override
  State<ClassComments> createState() => _ClassCommentsState();
}

class _ClassCommentsState extends State<ClassComments> {
  final controller = TextEditingController();
  String clientId = newClientId();
  bool sending = false;
  String? problem;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> send() async {
    final text = controller.text.trim();
    if (text.isEmpty) {
      setState(() => problem = 'Write a comment first.');
      return;
    }
    setState(() {
      sending = true;
      problem = null;
    });
    try {
      await widget.post(text, clientId);
      controller.clear();
      clientId = newClientId();
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('Comment posted.')),
        );
      }
      await widget.onPosted();
    } catch (e) {
      // The draft and its id are kept, so "Post" again retries the same comment.
      if (mounted) {
        setState(() => problem =
            'Your comment was not posted. ${backendMessage(e)}');
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final comments = classroomRows(widget.comments);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Class comments', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text(
              'Your classmates and teacher can see what you post here.',
              style: TextStyle(color: Color(0xFF5B6575)),
            ),
            if (widget.enabled) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('comment-field'),
                controller: controller,
                enabled: !sending,
                minLines: 1,
                maxLines: 4,
                maxLength: 1000,
                textInputAction: TextInputAction.newline,
                decoration: InputDecoration(
                  labelText: 'Add a class comment',
                  border: const OutlineInputBorder(),
                  errorText: problem,
                  errorMaxLines: 3,
                ),
                onChanged: (_) {
                  if (problem != null) setState(() => problem = null);
                },
              ),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: const Key('comment-post'),
                  onPressed: sending ? null : send,
                  icon: sending
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send),
                  label: Text(sending ? 'Posting…' : 'Post'),
                ),
              ),
            ],
            if (comments.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('No comments yet. Ask a question or say hello.'),
              ),
            for (final c in comments)
              Semantics(
                container: true,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    child: Icon(c['authorRole'] == 'student'
                        ? Icons.person_outline
                        : Icons.school_outlined),
                  ),
                  title: Text(
                    '${c['authorName']}${c['authorRole'] == 'teacher' ? ' · Teacher' : c['authorRole'] == 'admin' ? ' · School admin' : ''}${c['mine'] == true ? ' (you)' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 2),
                      SelectableText('${c['body']}'),
                      const SizedBox(height: 2),
                      Text(commentTime(c['postedAt']),
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
