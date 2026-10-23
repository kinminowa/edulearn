import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import '../../core/firebase_backend.dart';

class ManuscriptScreen extends StatelessWidget {
  const ManuscriptScreen({super.key, required this.enrollment});
  final StudentEnrollment enrollment;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Manuscript')),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseBackend.db
          .collection('classes/${enrollment.classId}/lessons')
          .where('status', isEqualTo: 'published')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(backendMessage(snapshot.error!)),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final lessons = snapshot.data!.docs.toList()
          ..sort(
            (a, b) =>
                ((b.data()['publishedAt'] as Timestamp?)
                            ?.millisecondsSinceEpoch ??
                        0)
                    .compareTo(
                      (a.data()['publishedAt'] as Timestamp?)
                              ?.millisecondsSinceEpoch ??
                          0,
                    ),
          );
        if (lessons.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('Your teacher’s published lessons will appear here.'),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: lessons.length,
          separatorBuilder: (_, _) => const Divider(),
          itemBuilder: (context, index) {
            final lesson = lessons[index];
            return ListTile(
              leading: Icon(
                lesson.data()['contentType'] == 'application/pdf'
                    ? Icons.picture_as_pdf_outlined
                    : Icons.menu_book_outlined,
              ),
              title: Text(lesson.data()['title'] as String),
              subtitle: Text(enrollment.className),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) =>
                      LessonReader(lessonId: lesson.id, lesson: lesson.data()),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

class LessonReader extends StatefulWidget {
  const LessonReader({super.key, required this.lessonId, required this.lesson});
  final String lessonId;
  final Map<String, dynamic> lesson;
  @override
  State<LessonReader> createState() => _LessonReaderState();
}

class _LessonReaderState extends State<LessonReader> {
  late Future<Uint8List?> content = load();
  Future<Uint8List?> load() async {
    Uint8List? bytes;
    if (widget.lesson['storagePath'] is String) {
      final file = await FirebaseBackend.call('getLessonFile', {
        'lessonId': widget.lessonId,
      });
      bytes = base64Decode(file['base64'] as String);
    }
    await FirebaseBackend.call('recordLessonRead', {
      'lessonId': widget.lessonId,
    });
    return bytes;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.lesson['title'] as String)),
    body: FutureBuilder<Uint8List?>(
      future: content,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(backendMessage(snapshot.error!)),
                ),
                FilledButton(
                  onPressed: () => setState(() => content = load()),
                  child: const Text('Try again'),
                ),
              ],
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (widget.lesson['contentType'] == 'application/pdf' &&
            snapshot.data != null) {
          return PdfViewer.data(snapshot.data!, sourceName: widget.lessonId);
        }
        final text = snapshot.data == null
            ? widget.lesson['body'] as String? ?? ''
            : utf8.decode(snapshot.data!, allowMalformed: true);
        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: SelectableText(
            text,
            style: const TextStyle(fontSize: 17, height: 1.6),
          ),
        );
      },
    ),
  );
}
