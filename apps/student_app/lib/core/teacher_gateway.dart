import 'dart:typed_data';
import 'dart:convert';
import 'firebase_backend.dart';

/// Backend contract for the future teacher dashboard; no teacher UI in the student app.
class TeacherGateway {
  Future<Map<String, dynamic>> acceptCode(String code) =>
      FirebaseBackend.call('acceptTeacherCode', {'code': code});
  Future<Map<String, dynamic>> createClass(String name) =>
      FirebaseBackend.call('createLearningClass', {'name': name});
  Future<Map<String, dynamic>> issueStudentCode(
    String classId,
    String studentNumber,
  ) => FirebaseBackend.call('issueStudentCode', {
    'classId': classId,
    'studentNumber': studentNumber,
  });
  Future<Map<String, dynamic>> students(
    String classId, {
    String? afterStudentId,
  }) => FirebaseBackend.call('teacherStudentOverview', {
    'classId': classId,
    'afterStudentId': ?afterStudentId,
  });
  Future<void> uploadLesson({
    required String classId,
    required String title,
    required String contentType,
    required Uint8List bytes,
  }) async {
    if (!['application/pdf', 'text/plain'].contains(contentType) ||
        bytes.isEmpty ||
        bytes.length > 10 * 1024 * 1024) {
      throw ArgumentError(
        'Upload a PDF or plain text file no larger than 10 MB.',
      );
    }
    final draft = await FirebaseBackend.call('beginLessonUpload', {
      'classId': classId,
      'title': title,
      'contentType': contentType,
    });
    await FirebaseBackend.call('uploadLessonFile', {
      'classId': classId,
      'lessonId': draft['lessonId'],
      'base64': base64Encode(bytes),
    });
    await FirebaseBackend.call('publishLesson', {
      'classId': classId,
      'lessonId': draft['lessonId'],
    });
  }

  Future<Map<String, dynamic>> publishText(
    String classId,
    String title,
    String body,
  ) => FirebaseBackend.call('publishTextLesson', {
    'classId': classId,
    'title': title,
    'body': body,
  });
}
