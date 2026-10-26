import 'dart:convert';
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

String gameStageLabel(Object? value) {
  final school = RegExp(
    r'^(?:pcc|g)([456])\.q([1-4])\.c([1-9][0-9]*)\.d([1-5])$',
  ).firstMatch(value?.toString() ?? '');
  if (school != null) {
    return 'Grade ${school[1]} · Q${school[2]} · Chapter ${school[3]} · Day ${school[4]}';
  }
  final quarter = RegExp(
    r'^g([456])\.q([1-4])\.a\.d([1-5])$',
  ).firstMatch(value?.toString() ?? '');
  if (quarter != null) {
    return 'Grade ${quarter[1]} · Quarter ${quarter[2]} · Mission ${quarter[3]}';
  }
  final match = RegExp(
    r'\.([a-e])\.d([1-5])$',
  ).firstMatch(value?.toString() ?? '');
  if (match == null) return 'Not started';
  final level =
      (match[1]!.codeUnitAt(0) - 'a'.codeUnitAt(0)) * 5 + int.parse(match[2]!);
  return 'Level $level';
}

class StudentAppRepository {
  StudentAppRepository(this.db, this.functions, this.uid);
  final FirebaseFirestore db;
  final FirebaseFunctions functions;
  final String uid;
  Future<Map<String, dynamic>> call(
    String name,
    Map<String, dynamic> data,
  ) async => Map<String, dynamic>.from(
    (await functions.httpsCallable(name).call(data)).data as Map,
  );
  Stream<QuerySnapshot<Map<String, dynamic>>> classes() =>
      db.collection('classes').where('teacherId', isEqualTo: uid).snapshots();
  Stream<QuerySnapshot<Map<String, dynamic>>> students(String classId) =>
      db.collection('classes/$classId/students').snapshots();
  Stream<QuerySnapshot<Map<String, dynamic>>> lessons(String classId) =>
      db.collection('classes/$classId/lessons').snapshots();
  Stream<QuerySnapshot<Map<String, dynamic>>> chapterGates(String classId) =>
      db.collection('classes/$classId/chapterGates').snapshots();
  Stream<QuerySnapshot<Map<String, dynamic>>> guardianReports() => db
      .collection('guardianReports')
      .where('teacherId', isEqualTo: uid)
      .snapshots();
  Future<Map<String, dynamic>> issueCode(
    String classId,
    String number,
    String name,
  ) => call('issueStudentCode', {
    'classId': classId,
    'studentNumber': number,
    'name': name,
  });
  Future<void> upload(
    String classId,
    String title,
    String type,
    Uint8List bytes,
  ) async {
    if (bytes.isEmpty || bytes.length > 10 * 1024 * 1024) {
      throw ArgumentError('Choose a PDF or UTF-8 TXT file up to 10 MB.');
    }
    final draft = await call('beginLessonUpload', {
      'classId': classId,
      'title': title,
      'contentType': type,
    });
    await call('uploadLessonFile', {
      'classId': classId,
      'lessonId': draft['lessonId'],
      'base64': base64Encode(bytes),
    });
    await call('publishLesson', {
      'classId': classId,
      'lessonId': draft['lessonId'],
    });
  }

  Future<String> syncLessons(String classId) async {
    final source = await db
        .collection('classwork')
        .where('teacherId', isEqualTo: uid)
        .where('classId', isEqualTo: classId)
        .get();
    var published = 0;
    final skipped = <String>[];
    final previous = await db.collection('classes/$classId/lessons').get();
    final sourceIds = {
      for (final doc in source.docs.where(
        (d) => ['lesson', 'material'].contains(d.data()['type']),
      ))
        doc.id,
      for (final doc in previous.docs)
        if (doc.data()['sourceClassworkId'] is String)
          doc.data()['sourceClassworkId'] as String,
    };
    for (final sourceId in sourceIds) {
      final result = await call('syncTeacherLesson', {
        'classId': classId,
        'classworkId': sourceId,
      });
      published += (result['published'] as num).toInt();
      skipped.addAll(List<String>.from(result['skipped'] as List));
      if (result['restricted'] == true) {
        skipped.add(
          'An individually assigned lesson was not shared with the whole class',
        );
      }
    }
    return '$published manuscripts synced.${skipped.isEmpty ? '' : ' Not copied: ${skipped.join(', ')}. PDF and TXT up to 10 MB are supported.'}';
  }
}
